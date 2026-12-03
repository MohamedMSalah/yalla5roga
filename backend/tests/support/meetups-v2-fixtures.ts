import { randomUUID } from "node:crypto";
import type { place_budgets_budget_level, Prisma, weekday } from "@prisma/client";
import { prisma } from "../../src/config/database.js";
import { parseHours } from "../../src/services/places/import-ancillary.js";

export function createFixtureGroups(groups: ReadonlyArray<{ id: string; name: string; owner: string; members?: readonly string[] }>) {
  return prisma.$transaction(async tx => {
    await tx.groups.createMany({ data: groups.map(group => ({ id: group.id, name: group.name, owner_id: group.owner })) });
    await tx.group_members.createMany({ data: groups.flatMap(group => [group.owner, ...(group.members ?? [])]
      .map(user_id => ({ group_id: group.id, user_id }))) });
  });
}

type FixtureOuting = Omit<Prisma.outingsUncheckedCreateInput, "outing_type" | "occasion" | "status"> & {
  outing_type?: Prisma.outingsUncheckedCreateInput["outing_type"];
  occasion?: Prisma.outingsUncheckedCreateInput["occasion"];
  status?: Prisma.outingsUncheckedCreateInput["status"];
  members?: readonly string[];
  guests?: readonly { id: string; status: "accepted" | "pending" }[];
};

export function createFixtureOutings(rows: readonly FixtureOuting[]) {
  return prisma.$transaction(async tx => {
    const results = [];
    for (const { members = [], guests = [], ...row } of rows) {
      const outing = await tx.outings.create({ data: {
        outing_type: row.group_id ? "group" : "special_event", occasion: "none", status: "draft", ...row,
      } });
      const now = new Date();
      await tx.outing_participants.createMany({ data: [
        { outing_id: outing.id, user_id: outing.created_by, participation_source: "creator", status: "accepted", accepted_at: now },
        ...members.map(user_id => ({
          outing_id: outing.id, user_id, participation_source: "group_membership" as const, status: "accepted" as const, accepted_at: now,
        })),
        ...guests.map(({ id, status }) => ({
          outing_id: outing.id, user_id: id, participation_source: "explicit_invitation" as const, status,
          invited_at: now, invited_by_user_id: outing.created_by, accepted_at: status === "accepted" ? now : null,
          expires_at: new Date(now.getTime() + 72 * 60 * 60_000),
        })),
      ] });
      results.push(outing);
    }
    return results;
  });
}

export async function fixtureRegion(tx: Pick<Prisma.TransactionClient, "governorates" | "countries" | "$executeRaw">, code: string,
  status: "verified" | "inactive" = "verified") {
  const country = await tx.countries.findUniqueOrThrow({ where: { iso2: "EG" }, select: { id: true } });
  const region = await tx.governorates.upsert({
    where: { country_id_administrative_code: { country_id: country.id, administrative_code: code } },
    update: {}, create: { country_id: country.id, administrative_code: code,
      name_en: code === "EG-C" ? "Cairo" : code === "EG-GZ" ? "Giza" : code === "EG-ALX" ? "Alexandria" : "Fixture region",
      name_ar: "منطقة اختبار", normalized_name: "test-" + code.toLowerCase(), status },
  });
  if (status === "verified" && region.normalized_name === "test-" + code.toLowerCase()) await tx.$executeRaw`
    UPDATE governorates SET boundary=ST_Multi(ST_MakeEnvelope(28,27,34,33,4326))
    WHERE id=${region.id}::uuid AND boundary IS NULL
  `;
  return region;
}

type FixturePlace = {
  id?: string; name: string; district?: string; area?: string; city?: string;
  latitude?: number; longitude?: number; category_id?: string | null; search_region_id?: string;
  is_active?: boolean; status?: string; price_level?: place_budgets_budget_level | null;
  opening_hours?: string | null;
};
const weekdays: weekday[] = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"];
const midnight = new Date("1970-01-01T00:00:00Z");

export async function createFixturePlaces(tx: Prisma.TransactionClient, input: readonly FixturePlace[]) {
  const areas = new Map<string, string>();
  const budgets: Prisma.place_budgetsCreateManyInput[] = [];
  const days: Prisma.place_opening_daysCreateManyInput[] = [];
  const intervals: Prisma.place_opening_intervalsCreateManyInput[] = [];
  const venues: Prisma.placesCreateManyInput[] = [];
  for (const row of input) {
    const id = row.id ?? randomUUID();
    const code = row.search_region_id ?? ((row.latitude ?? 30) >= 31 ? "EG-ALX" : (row.longitude ?? 31.25) < 31.2 ? "EG-GZ" : "EG-C");
    const name = row.district ?? row.area ?? "Test District";
    const key = code + ":" + name;
    let areaId = areas.get(key);
    if (!areaId) {
      const region = await fixtureRegion(tx, code);
      const area = await tx.areas.upsert({
        where: { governorate_id_normalized_name: { governorate_id: region.id, normalized_name: name.toLowerCase() } },
        update: {}, create: { governorate_id: region.id, name_en: name, name_ar: "منطقة اختبار",
          normalized_name: name.toLowerCase(), area_type: "district", status: "verified" },
      });
      areaId = area.id;
      areas.set(key, areaId);
    }
    venues.push({ id, name: row.name, normalized_name: row.name.toLowerCase(), latitude: row.latitude ?? 30.0459,
      longitude: row.longitude ?? 31.236, category_id: row.category_id ?? "cafes", area_id: areaId,
      publication_status: row.is_active === false || row.latitude === undefined ? "archived" : "published",
      eligibility_status: "eligible", operational_status: row.status === "temporarily_closed" ? "temporarily_closed" : "open" });
    if (row.price_level) budgets.push({ place_id: id, budget_level: row.price_level, currency: "EGP", source: "manual" });
    if (row.opening_hours === "24/7") {
      for (const weekday of weekdays) {
        days.push({ place_id: id, weekday, day_status: "open", source: "manual" });
        intervals.push({ place_id: id, weekday, opens_at: midnight, closes_at: midnight, closes_next_day: true });
      }
    } else if (row.opening_hours) {
      const hours = parseHours(row.opening_hours, true);
      for (const day of new Set(hours.rows.map(period => period.day))) {
        const periods = hours.rows.filter(period => period.day === day);
        days.push({ place_id: id, weekday: day, day_status: periods.every(period => period.is_closed) ? "closed" : "open", source: "manual" });
        for (const period of periods) if (!period.is_closed && period.opens_at && period.closes_at) intervals.push({
          place_id: id, weekday: day, opens_at: period.opens_at,
          closes_at: period.closes_at.getUTCDate() === 2 ? midnight : period.closes_at,
          closes_next_day: period.closes_at <= period.opens_at || period.closes_at.getUTCDate() === 2,
        });
      }
    }
  }
  await tx.places.createMany({ data: venues });
  if (budgets.length) await tx.place_budgets.createMany({ data: budgets });
  if (days.length) await tx.place_opening_days.createMany({ data: days });
  if (intervals.length) await tx.place_opening_intervals.createMany({ data: intervals });
  return venues.map(row => ({ id: row.id! }));
}

export async function clearFixtureAccounts(ids: readonly string[]) {
  await prisma.meetup_sessions.deleteMany({ where: { created_by_user_id: { in: [...ids] } } });
  await prisma.users.deleteMany({ where: { id: { in: [...ids] } } });
}
