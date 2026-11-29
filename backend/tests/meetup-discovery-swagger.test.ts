import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import app from "../src/app.js";
import { prisma } from "../src/config/database.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import type { MeetupResult } from "../src/types/meetups/meetup-result.js";
import { isolatedDatabase } from "./support/isolated-database.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const startPath = "/api/smart-meetups/standalone";
const sessionPath = "/api/smart-meetups/{sessionId}";
const calculatePath = sessionPath + "/calculate";

test("served Swagger discovery enforces eligibility, diversity, continuation and the 50-place cap",
  { skip: !isolatedDatabase, timeout: 60_000 }, async t => {
  const uid = "discovery-" + randomUUID();
  const categories = Array.from({ length: 4 }, () => "discovery-" + randomUUID());
  const [common, small, rare, unknownHours] = categories;
  const firebase = initializeApp({ projectId: "demo-yalla-discovery" });
  t.mock.method(getAuth(firebase), "verifyIdToken", async () => ({
    uid, firebase: { sign_in_provider: "custom" },
  }));
  const cairo = { latitude: 30.0459, longitude: 31.236 };
  const giza = { latitude: 29.9753, longitude: 31.1376 };
  const place = {
    name: "Discovery fixture", price_level: "budget" as const, opening_hours: "24/7",
    category_id: common, ...cairo,
  };
  const fixtures = [
    ...Array.from({ length: 54 }, (_, index) => ({ ...place, ...(index % 2 ? giza : cairo) })),
    ...Array.from({ length: 4 }, () => ({ ...place, category_id: small, ...giza })),
    ...Array.from({ length: 6 }, () => ({ ...place, category_id: rare })),
    ...Array.from({ length: 320 }, () => ({
      ...place, category_id: unknownHours, opening_hours: null, price_level: "moderate" as const,
    })),
    { ...place, price_level: "expensive" as const },
    { ...place, opening_hours: null },
    { ...place, status: "temporarily_closed" },
    { ...place, is_active: false },
    { ...place, city: "Cairo", latitude: 31.2001, longitude: 29.9187 },
    { ...place, name: "Low rating" },
    { ...place, name: "Unrated" },
  ].map(row => ({ id: randomUUID(), ...row }));
  const commonIds = new Set(fixtures.slice(0, 54).map(row => row.id));
  try {
    await prisma.users.create({ data: { id: uid, name: "Discovery fixture", phone: "+2012" + randomInt(10000000, 99999999) } });
    await prisma.place_categories.createMany({ data: categories.map(id => ({
      id, name_en: "Discovery fixture", name_ar: "اختبار", group_id: "test", icon: "test", legacy_vibe: "activity",
    })) });
    await prisma.places.createMany({ data: fixtures });
    await prisma.place_rating_statistics.createMany({
      data: fixtures.filter(row => row.name !== "Unrated").map(({ id, name }) => ({
        place_id: id, rating_count: 1, rating_sum: name === "Low rating" ? 3 : 5,
        three_star_count: name === "Low rating" ? 1 : 0, five_star_count: name === "Low rating" ? 0 : 1,
      })),
    });

    await withApi(app, async base => {
      const spec: OpenApi = await (await fetch(base + "/api-docs/openapi.json")).json();
      let sessionId = "";
      async function call<T>(method: string, path: string, body?: unknown, status = 200, calculationId = ""): Promise<T> {
        const res = await fetch(base + path.replace("{sessionId}", sessionId).replace("{calculationId}", calculationId), {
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
      const calculate = (after?: string) => call<MeetupResult>("POST", calculatePath, after && { after_batch_id: after });
      const preferences = { ...defaultMeetupPreferences(), cityIds: ["EG-C", "EG-GZ"], budgetLevels: ["AFFORDABLE"],
        minimumRating: 4.5, requireOpenAtMeetupTime: true, plannedMeetupAt: "2026-12-03T18:00:00Z" };
      const setCategories = (categoryIds: string[]) => call("PUT", sessionPath + "/preferences", { ...preferences, categoryIds });

      await setCategories([]);
      const diverse = await calculate();
      assert.equal(diverse.recommendations.length, 10);
      assert.deepEqual(new Set(diverse.recommendations.map(row => row.place.category_id)), new Set([common, small, rare]));

      await setCategories([common]);
      let batch = await calculate();
      const initialId = batch.calculation!.id;
      const version = batch.inputVersion;
      const seen = new Set<string>();
      assert.equal((await calculate()).calculation!.id, initialId);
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
      assert.equal(await prisma.meetup_discovered_places.count({ where: { meetup_session_id: sessionId, input_version: version } }), 50);
      await assert.rejects(prisma.meetup_discovered_places.create({ data: {
        meetup_session_id: sessionId, input_version: version, place_id: [...seen][0]!,
      } }), { code: "P2002" });
      const capped = await call<{ code: string }>("POST", calculatePath, { after_batch_id: batch.calculation!.id }, 409);
      assert.equal(capped.code, "meetup_discovery_complete");
      const repeatedContinuation = await calculate(initialId);
      assert.equal(repeatedContinuation.calculation!.attempt, 2);
      await prisma.meetup_calculations.update({ where: { id: initialId }, data: {
        calculated_at: new Date(1), expires_at: new Date(2),
      } });
      const expired = await call<{ code: string }>("POST", calculatePath, { after_batch_id: initialId }, 409);
      assert.equal(expired.code, "stale_meetup_result");

      await setCategories([small]);
      const short = await calculate();
      assert.equal(short.recommendations.length, 4);
      assert.ok(short.recommendations.every(row => row.place.city.id === "EG-GZ" && row.place.category_id === small));
      assert.deepEqual(short.discovery, { discoveredPlaceCount: 4, status: "EXHAUSTED" });
      const stale = await call<{ code: string }>("POST", calculatePath, { after_batch_id: batch.calculation!.id }, 409);
      assert.equal(stale.code, "stale_meetup_result");

      await call("PUT", sessionPath + "/preferences", {
        ...preferences, categoryIds: [unknownHours], budgetLevels: ["MODERATE"],
      });
      const bounded = await calculate();
      assert.deepEqual(bounded.recommendations, []);
      assert.deepEqual(bounded.discovery, { discoveredPlaceCount: 0, status: "MORE_POSSIBLE" });
      assert.notEqual((await calculate(bounded.calculation!.id)).calculation!.id, bounded.calculation!.id);
    });
  } finally {
    await prisma.users.deleteMany({ where: { id: uid } });
    await prisma.places.deleteMany({ where: { id: { in: fixtures.map(row => row.id) } } });
    await prisma.place_categories.deleteMany({ where: { id: { in: categories } } });
    await prisma.$disconnect();
    await deleteApp(firebase);
  }
});
