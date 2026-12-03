import type { opening_day_status, weekday } from "@prisma/client";
import { parseHours } from "../places/import-ancillary.js";

type Hours = { day: weekday; opens_at: Date | null; closes_at: Date | null; is_closed: boolean };
export type CatalogOpeningHours = { opening_hours: string | null; place_hours: (Hours & { source: string })[] };

const cairoClock = new Intl.DateTimeFormat("en-GB", {
  timeZone: "Africa/Cairo", weekday: "long", hour: "2-digit", minute: "2-digit",
  second: "2-digit", hourCycle: "h23",
});
const weekdays: weekday[] = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"];

function wallSeconds(time: Date) {
  return time.getUTCDate() === 2 && time.getUTCFullYear() === 1970 && time.getUTCMonth() === 0
    ? 86400 : time.getUTCHours() * 3600 + time.getUTCMinutes() * 60 + time.getUTCSeconds() + time.getUTCMilliseconds() / 1000;
}

type Interval = { opens_at: Date; closes_at: Date; closes_next_day: boolean };
export function isNormalizedOpenAt(place: {
  timezone: string | null;
  place_opening_days_via_place_id: {
    weekday: weekday; day_status: opening_day_status; place_opening_intervals_via_place_id_weekday: Interval[];
  }[];
  place_opening_exceptions_via_place_id: {
    local_date: Date; day_status: opening_day_status; place_exception_intervals_via_exception_id: Interval[];
  }[];
}, instant: Date): boolean {
  let clock: Intl.DateTimeFormat;
  try {
    clock = new Intl.DateTimeFormat("en-GB", { timeZone: place.timezone ?? "Africa/Cairo",
      year: "numeric", month: "2-digit", day: "2-digit", weekday: "long",
      hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23" });
  } catch { return false; }
  const parts = clock.formatToParts(instant);
  const value = (type: string) => parts.find(part => part.type === type)?.value ?? "";
  const day = weekdays.findIndex(weekday => weekday === value("weekday").toLowerCase());
  if (day < 0) return false;
  const date = new Date(`${value("year")}-${value("month")}-${value("day")}T00:00:00Z`);
  const seconds = Number(value("hour")) * 3600 + Number(value("minute")) * 60 + Number(value("second"));
  function hours(daysAgo: number) {
    const key = date.getTime() - daysAgo * 86_400_000;
    const exception = place.place_opening_exceptions_via_place_id.find(row => row.local_date.getTime() === key);
    if (exception) return { status: exception.day_status, intervals: exception.place_exception_intervals_via_exception_id, exception: true };
    const regular = place.place_opening_days_via_place_id.find(row => row.weekday === weekdays[(day + 7 - daysAgo) % 7]);
    return { status: regular?.day_status, intervals: regular?.place_opening_intervals_via_place_id_weekday ?? [], exception: false };
  }
  const today = hours(0);
  if (today.exception && today.status !== "open") return false;
  if (today.status === "open" && today.intervals.some(interval => seconds >= wallSeconds(interval.opens_at) &&
    (interval.closes_next_day || seconds < wallSeconds(interval.closes_at)))) return true;
  if (today.exception) return false;
  const previous = hours(1);
  return previous.status === "open" && previous.intervals.some(interval =>
    interval.closes_next_day && seconds < wallSeconds(interval.closes_at));
}

export function isOpenAt(place: CatalogOpeningHours, instant: Date): boolean {
  const curated = place.place_hours.filter(row => row.source === "manual");
  const expression = place.opening_hours?.trim() ?? null;
  if (!curated.length && expression === "24/7") return true;

  // Unsupported raw clauses can include holiday exceptions. Do not use partial imports for them.
  const raw = parseHours(expression, true);
  const rows = curated.length ? curated : raw.rows.length ? raw.rows : raw.supported ? place.place_hours : [];
  const parts = cairoClock.formatToParts(instant);
  const get = (type: string) => parts.find(part => part.type === type)?.value;
  const day = weekdays.indexOf(get("weekday")?.toLowerCase() as weekday);
  const previous = weekdays[(day + 6) % 7];
  const now = Number(get("hour")) * 3600 + Number(get("minute")) * 60 + Number(get("second"));
  return rows.some(row => {
    if (row.is_closed || !row.opens_at || !row.closes_at) return false;
    const open = wallSeconds(row.opens_at);
    const close = wallSeconds(row.closes_at);
    if (open === close) return false;
    if (row.day === weekdays[day]) {
      return now >= open && (close < open || now < close);
    }
    return row.day === previous && close < open && now < close;
  });
}
