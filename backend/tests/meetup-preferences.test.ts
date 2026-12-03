import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "../src/config/database.js";
import {
  MeetupCandidateFilterService, type MeetupCandidate,
} from "../src/services/meetups/meetup-candidate-filter.service.js";
import { MeetupCandidateRankingService } from "../src/services/meetups/meetup-candidate-ranking.service.js";
import { isOpenAt } from "../src/services/meetups/meetup-opening-hours.js";
import {
  defaultMeetupPreferences, minimumRatings, OptimizationPriority, selectableBudgetLevels,
} from "../src/types/meetups/meetup-preferences.js";
import { meetupPreferencesBody } from "../src/validators/meetups/meetup-preferences.validator.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { createFixturePlaces } from "./support/meetups-v2-fixtures.js";

function subsets<T>(values: readonly T[]) {
  return values.reduce<T[][]>((result, value) => [...result, ...result.map(items => [...items, value])], [[]]);
}

function candidate(placeId: string, bayesianRating: number | null = null, amount?: number): MeetupCandidate {
  return { placeId, bayesianRating, categoryId: "test", budgetLevel: "UNKNOWN", averageRating: null,
    point: { latitude: 30, longitude: 31 },
    comparablePrice: amount === undefined ? null : { categoryId: "test", amount, currency: "EGP", basis: "ADMISSION" } };
}

test("city, budget, rating and place-priority selections validate without travel inputs", () => {
  for (const cityIds of [["EG-C"], ["EG-GZ"], ["EG-C", "EG-GZ"]]) {
    for (const budgetLevels of subsets(selectableBudgetLevels)) {
      for (const minimumRating of [null, ...minimumRatings]) {
        for (const additionalPriorities of subsets(Object.values(OptimizationPriority))) {
          const parsed = meetupPreferencesBody.parse({
            ...defaultMeetupPreferences(), cityIds, budgetLevels, minimumRating, additionalPriorities,
          });
          assert.deepEqual(parsed.cityIds, cityIds);
          assert.deepEqual(parsed.additionalPriorities, additionalPriorities);
        }
      }
    }
  }
  for (const cityIds of [["EG-C", "EG-C"], ["giza"], ["Cairo Governorate"]]) {
    assert.equal(meetupPreferencesBody.safeParse({ ...defaultMeetupPreferences(), cityIds }).success, false);
  }
});

test("catalog ranking uses Bayesian ratings, comparable prices and stable sample order", () => {
  const ranker = new MeetupCandidateRankingService();
  const candidates = [candidate("b", 4.8, 100), candidate("c", 4.2), candidate("a", 4.2, 200)];
  const defaults = defaultMeetupPreferences();
  const rank = (...additionalPriorities: OptimizationPriority[]) =>
    ranker.rank(candidates, { ...defaults, additionalPriorities }).map(place => place.placeId);
  assert.deepEqual(rank(), ["b", "c", "a"]);
  assert.deepEqual(rank("TOP_RATED"), ["b", "c", "a"]);
  assert.deepEqual(rank("BUDGET_FRIENDLY"), ["b", "c", "a"]);
  const nonComparable = { ...candidates[0]!, comparablePrice: {
    ...candidates[0]!.comparablePrice!, basis: "PER_PERSON" as const,
  } };
  assert.deepEqual(ranker.rank([nonComparable, candidates[2]!], {
    ...defaults, additionalPriorities: ["BUDGET_FRIENDLY"],
  }).map(place => place.placeId), ["b", "a"]);
});

test("opening-hours checks use Cairo time, overnight carryover and strict proof", () => {
  const open = (expression: string | null, instant: string) =>
    isOpenAt({ opening_hours: expression, place_hours: [] }, new Date(instant));
  assert.equal(open("Fr 22:00-02:00", "2026-11-27T23:30:00Z"), true);
  assert.equal(open("Fr 22:00-02:00", "2026-11-28T00:00:00Z"), false);
  assert.equal(open("Fr 22:00-24:00", "2026-11-27T21:59:00Z"), true);
  assert.equal(open("Fr 22:00-24:00", "2026-11-27T22:00:00Z"), false);
  assert.equal(open("Fr 22:00-02:00; PH off", "2026-11-27T23:30:00Z"), false);
  assert.equal(open(null, "2026-11-27T23:30:00Z"), false);
  assert.equal(open("24/7", "2026-11-27T23:30:00Z"), true);
  assert.equal(open("Fr 20:00-22:00", "2026-07-03T17:00:00Z"), true);
  assert.equal(open("Fr 20:00-22:00", "2026-11-27T17:00:00Z"), false);
  const hours = [{ day: "friday" as const, is_closed: false, source: "manual",
    opens_at: new Date("1970-01-01T22:00:00Z"), closes_at: new Date("1970-01-01T02:00:00Z") }];
  assert.equal(isOpenAt({ opening_hours: null, place_hours: hours }, new Date("2026-11-27T23:30:00Z")), true);
  assert.equal(isOpenAt({ opening_hours: "24/7", place_hours: [{ ...hours[0]!, is_closed: true }] },
    new Date("2026-11-27T21:30:00Z")), false);
});

test("real catalog filtering uses actual ratings, relative levels, hours and evidenced prices",
  { skip: !isolatedDatabase }, async () => {
  const rollback = new Error("rollback isolated fixtures");
  const budget = randomUUID(), unknown = randomUUID(), unrated = randomUUID(), unknownHours = randomUUID(), other = randomUUID();
  const moderate = randomUUID(), expensive = randomUUID(), inactive = randomUUID();
  const catalog = new MeetupCandidateFilterService();
  const now = new Date("2026-11-27T23:30:00Z");
  const defaults = { ...defaultMeetupPreferences(), cityIds: ["EG-C"] };
  await assert.rejects(prisma.$transaction(async tx => {
    const categoryIds = ["cafes", "restaurants"];
    await createFixturePlaces(tx, [
      { id: budget, price_level: "budget" }, { id: unknown, price_level: null },
      { id: unrated, price_level: "free" }, { id: unknownHours, price_level: "budget", opening_hours: null },
      { id: other, price_level: "budget", category_id: categoryIds[1] },
      { id: moderate, price_level: "moderate" }, { id: expensive, price_level: "luxury" },
      { id: inactive, price_level: "budget", is_active: false },
    ].map(row => ({ name: "Fixture", latitude: 30.0459, longitude: 31.236, opening_hours: "Fr 22:00-02:00", category_id: categoryIds[0], ...row })));
    await tx.place_prices.create({ data: {
      place_id: unknown, label: "Admission", amount: 0, currency: "EGP", pricing_unit: "admission", source: "osm", evidence: { fee: "no" },
    } });
    await tx.place_rating_statistics.createMany({ data: [
      { place_id: budget, rating_sum: 470, rating_count: 100, four_star_count: 30, five_star_count: 70 },
      { place_id: unknown, rating_sum: 5, rating_count: 1, five_star_count: 1 },
      { place_id: unknownHours, rating_sum: 4, rating_count: 1, four_star_count: 1 },
      { place_id: other, rating_sum: 5, rating_count: 1, five_star_count: 1 },
      { place_id: moderate, rating_sum: 300, rating_count: 100, three_star_count: 100 },
    ] });
    const ids = [budget, unknown, unrated, unknownHours, other, moderate, expensive, inactive];
    const lookup = (preferences = defaults) => catalog.findCatalogCandidates(tx, ids, preferences, now);
    const all = await lookup();
    assert.equal(all.length, 7);
    assert.deepEqual(all.find(place => place.placeId === unknown)?.comparablePrice,
      { categoryId: categoryIds[0], amount: 0, basis: "ADMISSION", currency: "EGP" });
    assert.equal(all.find(place => place.placeId === unknown)?.budgetLevel, "UNKNOWN");

    for (const budgetLevels of subsets(selectableBudgetLevels)) {
      const result = await lookup({ ...defaults, budgetLevels });
      const expected = budgetLevels.length ? all.filter(place =>
        budgetLevels.some(level => level === place.budgetLevel)) : all;
      assert.deepEqual(result.map(place => place.placeId).sort(), expected.map(place => place.placeId).sort());
    }

    const filtered = await lookup({ ...defaults, categoryIds: [categoryIds[0]!],
      budgetLevels: ["AFFORDABLE"], minimumRating: 4, requireOpenAtMeetupTime: true,
      plannedMeetupAt: now, additionalPriorities: ["TOP_RATED"] });
    assert.deepEqual(filtered.map(place => place.placeId), [budget]);
    assert.equal(filtered[0]?.averageRating, 4.7);
    const rated = await lookup({ ...defaults, minimumRating: 4.5, additionalPriorities: ["TOP_RATED"] });
    assert.deepEqual(rated.map(place => place.placeId).sort(), [budget, unknown, other].sort());
    assert.ok((rated.find(place => place.placeId === budget)?.bayesianRating ?? 0) >
      (rated.find(place => place.placeId === unknown)?.bayesianRating ?? 0));
    throw rollback;
  }), rollback);
});

test("PostGIS candidate queries honor venue timezones and normalized overnight exception precedence",
  { skip: !isolatedDatabase }, async () => {
  const rollback = new Error("rollback normalized opening-hours fixtures");
  const catalog = new MeetupCandidateFilterService();
  const regular = randomUUID(), todayClosed = randomUUID(), todayLimited = randomUUID(), yesterdayClosed = randomUUID();
  const yesterdayOpen = randomUUID(), otherTimezone = randomUUID(), invalidTimezone = randomUUID();
  const ids = [regular, todayClosed, todayLimited, yesterdayClosed, yesterdayOpen, otherTimezone, invalidTimezone];
  const prefs = { ...defaultMeetupPreferences(), cityIds: ["EG-C"], requireOpenAtMeetupTime: true };
  await assert.rejects(prisma.$transaction(async tx => {
    await createFixturePlaces(tx, ids.map(id => ({
      id, name: `Hours ${id}`, latitude: 30.0459, longitude: 31.236,
      opening_hours: id === otherTimezone ? "Fr 18:00-19:00" : id === yesterdayOpen ? null : "Fr 22:00-02:00",
    })));
    await tx.places.update({ where: { id: otherTimezone }, data: { timezone: "America/New_York" } });
    await tx.places.update({ where: { id: invalidTimezone }, data: { timezone: "Not/AZone" } });
    const friday = new Date("2026-11-27T00:00:00Z");
    const saturday = new Date("2026-11-28T00:00:00Z");
    await tx.place_opening_exceptions.createMany({ data: [
      { place_id: todayClosed, local_date: saturday, day_status: "closed", source: "manual" },
      { place_id: yesterdayClosed, local_date: friday, day_status: "closed", source: "manual" },
    ] });
    const fridayOverride = await tx.place_opening_exceptions.create({ data: {
      place_id: yesterdayOpen, local_date: friday, day_status: "open", source: "manual",
    } });
    const saturdayOverride = await tx.place_opening_exceptions.create({ data: {
      place_id: todayLimited, local_date: saturday, day_status: "open", source: "manual",
    } });
    const clock = (value: string) => new Date(`1970-01-01T${value}:00Z`);
    await tx.place_exception_intervals.createMany({ data: [
      { exception_id: fridayOverride.id, opens_at: clock("22:00"), closes_at: clock("02:00"), closes_next_day: true },
      { exception_id: saturdayOverride.id, opens_at: clock("13:00"), closes_at: clock("14:00") },
    ] });
    const lookup = async (instant: string, preferences = prefs) => (await catalog.findCatalogCandidates(tx, ids, preferences,
      new Date(instant))).map(place => place.placeId).sort();
    assert.deepEqual(await lookup("2026-11-27T23:30:00Z"), [regular, yesterdayOpen, otherTimezone].sort());
    assert.deepEqual(await lookup("2026-11-28T00:00:00Z"), []);
    assert.deepEqual(await lookup("2026-11-27T22:30:00Z", { ...prefs, plannedMeetupAt: new Date("2026-11-28T11:00:00Z") }),
      [todayLimited]);
    throw rollback;
  }), rollback);
});
