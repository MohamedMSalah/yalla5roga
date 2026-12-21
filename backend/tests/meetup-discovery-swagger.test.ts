import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { MeetupResult } from "../src/types/meetups/meetup-result.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { clearFixtureAccounts, createFixtureGroups, createFixturePlaces } from "./support/meetups-v2-fixtures.js";
import { allowMeetupFixtureCategories, removeMeetupFixtureCategories } from "./support/meetup-routing-fixture.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const startPath = "/api/groups/{groupId}/smart-meetup";
const sessionPath = "/api/smart-meetups/{sessionId}";
const calculatePath = sessionPath + "/calculate";

test("served Swagger discovery enforces shared coverage, geographic filters, continuation and the 50-place cap",
  { skip: !isolatedDatabase, timeout: 120_000 }, async t => {
    // This contract fixture runs many independent searches under one synthetic identity.
    process.env.RATE_MEETUP_BURST = "100";
    process.env.RATE_SESSION_BURST = "100";
  const uid = "discovery-" + randomUUID();
  const categories = Array.from({ length: 4 }, () => "discovery-" + randomUUID());
  const [common, small, rare, unknownHours] = categories;
  const firebase = initializeApp({ projectId: "demo-yalla-discovery" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async () => ({
    uid, firebase: { sign_in_provider: "custom" },
  }));
  const groupId = randomUUID();
  // Keep the no-category search independent of other fixtures in the catalog.
  const regionSuffix = randomUUID().slice(0, 8).toUpperCase();
  const cairoCode = `EG-TC${regionSuffix}`;
  const gizaCode = `EG-TG${regionSuffix}`;
  const outsideCode = `EG-TA${regionSuffix}`;
  const cairo = { latitude: 30.0459, longitude: 31.236 };
  const giza = { latitude: 29.9753, longitude: 31.1376 };
  const place = {
    name: "Discovery fixture", price_level: "budget" as const, opening_hours: "24/7",
    category_id: common, search_region_id: cairoCode, ...cairo,
  };
  const gizaPlace = { ...giza, search_region_id: gizaCode };
  const fixtures = [
    ...Array.from({ length: 54 }, (_, index) => index % 2 ? { ...place, ...gizaPlace } : place),
    ...Array.from({ length: 4 }, () => ({ ...place, category_id: small, ...gizaPlace })),
    ...Array.from({ length: 6 }, () => ({ ...place, category_id: rare })),
    ...Array.from({ length: 320 }, () => ({
      ...place, category_id: unknownHours, opening_hours: null, price_level: "moderate" as const,
    })),
    { ...place, price_level: "expensive" as const },
    { ...place, opening_hours: null },
    { ...place, status: "temporarily_closed" },
    { ...place, is_active: false },
    { ...place, search_region_id: outsideCode, latitude: 31.2001, longitude: 29.9187 },
    { ...place, name: "Outside first radius in selected district", latitude: 30.18 },
    { ...place, name: "Low rating" },
    { ...place, name: "Unrated" },
  ].map(row => ({ id: randomUUID(), ...row }));
  const commonIds = new Set(fixtures.slice(0, 54).map(row => row.id));
  try {
    await prisma.users.create({ data: { id: uid, name: "Discovery fixture", phone: "+2012" + randomInt(10000000, 99999999) } });
    await createFixtureGroups([{ id: groupId, owner: uid, name: "Discovery fixture" }]);
    await prisma.place_categories.createMany({ data: categories.map(id => ({
      id, name_en: "Discovery fixture", name_ar: "اختبار", category_group_id: "activities", icon_key: "test", map_pin_asset_key: "test",
    })) });
    await allowMeetupFixtureCategories(categories);
    await prisma.$transaction(tx => createFixturePlaces(tx, fixtures));
    await prisma.place_rating_statistics.createMany({
      data: fixtures.filter(row => row.name !== "Unrated").map(({ id, name }) => ({
        place_id: id, rating_count: 1, rating_sum: name === "Low rating" ? 3 : 5,
        three_star_count: name === "Low rating" ? 1 : 0, five_star_count: name === "Low rating" ? 0 : 1,
      })),
    });

    await withApi(app, async base => {
      const spec: OpenApi = await (await fetch(base + "/api-docs/openapi.json")).json();
      let sessionId = "";
      let searchId = "";
      async function call<T>(method: string, path: string, body?: unknown, status = 200, calculationId = ""): Promise<T> {
        const res = await fetch(base + path.replace("{groupId}", groupId).replace("{sessionId}", sessionId).replace("{calculationId}", calculationId)
          .replace("{searchId}", searchId), {
          method,
          headers: { authorization: "Bearer discovery", "content-type": "application/json" },
          ...(body !== undefined && { body: JSON.stringify(body) }),
        });
        const payload = await res.json();
        assert.equal(res.status, status, JSON.stringify(payload));
        responseAssertion(spec, spec.paths[path][method.toLowerCase()], status, "application/json", payload);
        if (res.ok) assert.equal(res.headers.get("cache-control"), "private, no-store");
        return res.ok ? payload.data : payload;
      }
      sessionId = (await call<{ id: string }>("POST", startPath)).id;
      const locationPath = sessionPath + "/my-starting-location";
      const consent = await call<{ consent_policy_version: string; routing_consent_policy_version: string }>("GET", locationPath);
      const location = await call<{ routing_consent_granted: boolean }>("PUT", locationPath, {
        location_source: "MANUAL_POINT", ...cairo,
        consent_policy_version: consent.consent_policy_version, routing_consent_policy_version: consent.routing_consent_policy_version,
      });
      assert.equal(location.routing_consent_granted, true);
      const calculate = (after?: string) => call<MeetupResult>("POST", calculatePath, after && { after_batch_id: after });
      const geography = await call<{ countries: { id: string; iso2: string }[];
        governorates: { id: string; administrative_code: string | null }[];
        areas: { id: string; governorate_id: string; name_en: string }[] }>("GET", "/api/smart-meetups/filter-options");
      const countryId = geography.countries.find(country => country.iso2 === "EG")!.id;
      const governorateIds = geography.governorates.filter(region => [cairoCode, gizaCode].includes(region.administrative_code ?? ""))
        .map(region => region.id);
      assert.equal(governorateIds.length, 2);
      const gizaId = geography.governorates.find(region => region.administrative_code === gizaCode)!.id;
      const gizaArea = geography.areas.find(area => area.governorate_id === gizaId && area.name_en === "Test District")!.id;
      const preferences = { ...defaultMeetupPreferences(), countryId, governorateIds, budgetLevels: ["AFFORDABLE"],
        minimumRating: 4.5, requireOpenAtMeetupTime: true, plannedMeetupAt: "2026-12-03T18:00:00Z" };
      const setCategories = (categoryIds: string[]) => call("PUT", sessionPath + "/preferences", { ...preferences, categoryIds });

      await setCategories([]);
      const unfilteredCategory = await calculate();
      assert.equal(unfilteredCategory.recommendations.length, 10, JSON.stringify(unfilteredCategory));
      assert.ok(unfilteredCategory.recommendations.every(row => row.place.name !== "Outside first radius in selected district"),
        "a batch that fills in the first shared area must exclude places outside that area");
      assert.ok(unfilteredCategory.recommendations.every(row => [common, small, rare].includes(row.place.category_id ?? "")),
        "no-category search should allow fixture venues that satisfy the other filters");
      assert.ok(unfilteredCategory.recommendations.every(row => row.geographicMetrics?.participantCount === 1),
        `single-origin geographic metrics must be present (shared geometry: ${unfilteredCategory.sharedGeometry?.type ?? "none"})`);

      await setCategories([common]);
      let batch = await calculate();
      const initialId = batch.calculation!.id;
      const version = batch.inputVersion;
      const seen = new Set<string>();
      await prisma.users.update({ where: { id: uid }, data: { default_transport_mode: "MOTORCYCLE" } });
      const afterTransportationPreferenceChange = await calculate();
      assert.equal(afterTransportationPreferenceChange.calculation!.id, initialId);
      assert.equal(afterTransportationPreferenceChange.inputVersion, version);
      assert.deepEqual(afterTransportationPreferenceChange.recommendations, batch.recommendations);
      for (let page = 0; page < 5; page++) {
        const batchId = batch.calculation!.id;
        assert.equal(batch.recommendations.length, 10);
        for (const [index, row] of batch.recommendations.entries()) {
          assert.ok(commonIds.has(row.placeId), "region, activity, category, hours, budget and rating constraints apply");
          assert.ok(!seen.has(row.placeId));
          seen.add(row.placeId);
          assert.equal(row.discoveryBatchId, batchId);
          assert.equal(row.rank, index + 1);
          assert.equal(row.place.category_id, common);
          assert.equal(row.budgetLevel, "AFFORDABLE");
          assert.equal(row.averageRating, 5);
        }
        assert.equal(batch.discovery.discoveredPlaceCount, (page + 1) * 10);
        if (page === 0) {
          const pair = await Promise.all([calculate(batchId), calculate(batchId)]);
          assert.deepEqual(pair[0], pair[1]);
          batch = pair[0];
          assert.notEqual(batch.calculation!.id, batchId);
        } else if (page < 4) {
          batch = await calculate(batchId);
        }
      }
      assert.equal(batch.discovery.status, "LIMIT_REACHED");
      assert.equal(seen.size, 50);
      const historical = await call<MeetupResult>("GET", sessionPath + "/calculations/{calculationId}", undefined, 200, initialId);
      assert.equal(historical.calculation!.id, initialId);
      assert.equal(historical.recommendations.length, 10);
      const persisted = await prisma.meetup_recommendations.findMany({
        where: { meetup_calculations_ref: { meetup_session_id: sessionId, input_version: version } },
        select: { place_id: true }, distinct: ["place_id"],
      });
      assert.equal(persisted.length, 50);
      const capped = await call<{ code: string }>("POST", calculatePath, { after_batch_id: batch.calculation!.id }, 409);
      assert.equal(capped.code, "meetup_discovery_complete");
      const repeatedContinuation = await calculate(initialId);
      assert.equal(repeatedContinuation.calculation!.attempt, 2);
      await prisma.meetup_calculations.update({ where: { id: initialId }, data: {
        expires_at: new Date(2),
      } });
      const expired = await call<{ code: string }>("POST", calculatePath, { after_batch_id: initialId }, 409);
      assert.equal(expired.code, "stale_meetup_result");

      await setCategories([small]);
      const short = await calculate();
      assert.equal(short.recommendations.length, 4);
      assert.ok(short.recommendations.every(row => row.place.city.id === gizaCode && row.place.category_id === small));
      assert.deepEqual(short.discovery, { discoveredPlaceCount: 4, status: "EXHAUSTED" });
      const stale = await call<{ code: string }>("POST", calculatePath, { after_batch_id: batch.calculation!.id }, 409);
      assert.equal(stale.code, "stale_meetup_result");

      await call("PUT", sessionPath + "/preferences", {
        ...preferences, categoryIds: [unknownHours], budgetLevels: ["MODERATE"],
      });
      const bounded = await calculate();
      assert.deepEqual(bounded.recommendations, []);
      assert.deepEqual(bounded.discovery, { discoveredPlaceCount: 0, status: "EXHAUSTED" });
      await call("POST", calculatePath, { after_batch_id: bounded.calculation!.id }, 409);

      const searches = sessionPath + "/searches";
      const exact = searches + "/{searchId}";
      for (const categoryIds of [[], [common]]) {
        const started = await call<{ searchId: string }>("POST", searches + "/restart", {
          idempotency_key: randomUUID(), preferences: { ...preferences, categoryIds }, area_ids: [gizaArea],
        }, 202);
        searchId = started.searchId;
        let status = "RUNNING";
        for (let attempt = 0; status === "RUNNING" && attempt < 100; attempt++) {
          await delay(100);
          status = (await call<{ status: string }>("GET", exact)).status;
        }
        assert.equal(status, "COMPLETED");
        const { recommendations, areaIds, sharedGeometry } =
          await call<Pick<MeetupResult, "recommendations"> & { areaIds: string[]; sharedGeometry: unknown }>("GET", exact + "/results");
        assert.equal(recommendations.length, 10);
        assert.deepEqual(areaIds, [gizaArea]);
        assert.ok(sharedGeometry);
        const foundCategories = new Set(recommendations.map(row => row.place.category_id));
        assert.ok([...foundCategories].every(category => (categoryIds.length ? categoryIds : [common, small]).includes(category ?? "")));
        assert.ok(recommendations.every(row => row.place.area_id === gizaArea && row.place.governorate_id === gizaId &&
          row.budgetLevel === "AFFORDABLE" && row.averageRating === 5 &&
          !["Low rating", "Unrated"].includes(row.place.name)));
      }
    });
  } finally {
    await prisma.groups.deleteMany({ where: { id: groupId } });
    await clearFixtureAccounts([uid]);
    await prisma.places.deleteMany({ where: { id: { in: fixtures.map(row => row.id) } } });
    const regions = { administrative_code: { in: [cairoCode, gizaCode, outsideCode] } };
    await prisma.areas.deleteMany({ where: { governorates_ref: regions } });
    await prisma.governorates.deleteMany({ where: regions });
    await removeMeetupFixtureCategories(categories);
    await prisma.place_categories.deleteMany({ where: { id: { in: categories } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});
