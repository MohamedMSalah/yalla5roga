// Run with node --import tsx scripts/audit-spatial-plan.mjs on a clean local seed.
import { isolatedDatabase } from "../tests/support/isolated-database.ts";
import { Prisma } from "@prisma/client";
import assert from "node:assert/strict";
import { prisma } from "../src/config/database.ts";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.ts";
import { MeetupSpatialRepository } from "../src/repositories/meetups/meetup-spatial.repository.ts";
import { createFixturePlaces } from "../tests/support/meetups-v2-fixtures.ts";

assert.ok(isolatedDatabase && process.env.NODE_ENV === "test");
const rollback = new Error("rollback synthetic venues");
const spatial = new MeetupSpatialRepository();
try {
  await prisma.$transaction(async tx => {
    const [target] = await tx.$queryRaw`SELECT current_database() AS name`;
    assert.equal(target.name, "yalla_test_sideanon");
    const origin = { latitude: 30.0459, longitude: 31.236 };
    const places = await createFixturePlaces(tx, Array.from({length: 400}, (_,i) => ({
      ...origin, name: "Test " + i, category_id: "cafes", price_level: i%4 ? "moderate" : "budget",
      opening_hours: i%4 ? null : "24/7",
    })));
    const area = { origins: [origin, { latitude: 29.9753, longitude: 31.1376 }], radiusMeters: 20000 };
    const day = new Date("2026-12-16T12:00:00Z");
    const adapter = {
      async $queryRaw(parts, ...params) {
        const result = await tx.$queryRaw(Prisma.sql`EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) ${Prisma.sql(parts, ...params)}`);
        const data = result[0]["QUERY PLAN"][0];
        const nodes = [];
        function walk(n) {
          nodes.push([n["Node Type"], n["Relation Name"] ?? n["CTE Name"] ?? "", n["Actual Rows"], n["Actual Loops"],
            Math.round(n["Actual Total Time"] * n["Actual Loops"])]);
          for (const child of n.Plans ?? []) walk(child);
        }
        walk(data.Plan);
        assert.ok(nodes.every(node => node[3] <= places.length * 2),
          "Candidate plan repeatedly scans the entire test population");
        console.log(JSON.stringify({plan:data["Planning Time"], execution:data["Execution Time"],
          hits:data.Plan["Shared Hit Blocks"], reads:data.Plan["Shared Read Blocks"],
          expensive:nodes.sort((a,b)=>b[4]-a[4]).slice(0,5), mostLoops:nodes.sort((a,b)=>b[3]-a[3]).slice(0,3)}));
        return [{}];
      },
    };
    for (const requireOpenAtMeetupTime of [false,true]) {
      const pref = { ...defaultMeetupPreferences(), budgetLevels:["AFFORDABLE"],
        requireOpenAtMeetupTime, plannedMeetupAt:day.toISOString() };
      const args = [pref,area,day,[],10];
      const result = await spatial.geographicCandidates(tx,...args);
      // Equal distances must be broken by stable ID after budget and hours checks.
      const expected = places.filter((_,i) => i%4 === 0).map(p => p.id).sort();
      assert.deepEqual(result.rows.map(r => r.id), expected.slice(0,10));
      assert.ok(result.rows.every(r => r.meters.length === 2 && r.meters[0] === 0 && r.meters[1] > 0));
      const next = await spatial.geographicCandidates(tx,pref,area,day,expected.slice(0,10),10);
      assert.deepEqual(next.rows.map(r=>r.id),expected.slice(10,20));
      for (let i=0;i<4;i++) await spatial.geographicCandidates(adapter,...args);
    }
    throw rollback;
  }, { timeout: 120000 });
} catch (error) {
  if (error !== rollback) throw error;
} finally {
  await prisma.$disconnect();
}
