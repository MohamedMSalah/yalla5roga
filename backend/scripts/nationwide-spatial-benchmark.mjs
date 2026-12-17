// Host-only timing of real rows in the isolated catalogue rehearsal.
import assert from "node:assert/strict";
import { isolatedDatabase } from "../tests/support/isolated-database.ts";
import { prisma } from "../src/config/database.ts";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.ts";
import { MeetupSpatialRepository } from "../src/repositories/meetups/meetup-spatial.repository.ts";

assert.ok(isolatedDatabase && process.env.NODE_ENV === "test");
const spatial = new MeetupSpatialRepository();
try {
  await prisma.$transaction(async tx => {
    await tx.$executeRaw`SET TRANSACTION READ ONLY`;
    const [target] = await tx.$queryRaw`SELECT current_database() AS name`;
    assert.equal(target.name, "yalla_test_nationwide");
    const origins = [{ latitude: 30.0459, longitude: 31.236 }, { latitude: 29.9753, longitude: 31.1376 }];
    const area = { origins, radiusMeters: 20000 };
    for (const [name, query] of [
      ["viewport", async () => tx.$queryRaw`SELECT id FROM discoverable_places
        WHERE location && ST_MakeEnvelope(31.2,30.02,31.27,30.09,4326)
        AND operational_status IN ('open','unknown') ORDER BY id LIMIT 50`],
      ["meetup", async () => (await spatial.geographicCandidates(tx,defaultMeetupPreferences(),area,new Date(),[],50)).rows],
    ]) {
      const timings = [];
      let count;
      for (let i = 0; i <= 20; i++) {
        const start = performance.now();
        const rows = await query();
        if (i) timings.push(performance.now() - start);
        count = rows.length;
        assert.ok(count > 0 && count <= 50);
      }
      timings.sort((a,b) => a-b);
      console.log(JSON.stringify({ name, count, samples:timings.length, p50_ms:timings[9], p95_ms:timings[18] }));
    }
  }, { timeout: 120000 });
} finally { await prisma.$disconnect(); }
