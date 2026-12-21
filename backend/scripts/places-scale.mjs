// Synthetic points stay in connection-local temporary tables. Only run against the pilot.
import { isolatedDatabase } from "../tests/support/isolated-database.ts";
import assert from "node:assert/strict";
import { Prisma } from "@prisma/client";
import { prisma } from "../src/config/database.ts";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.ts";
import { MeetupSpatialRepository } from "../src/repositories/meetups/meetup-spatial.repository.ts";
import { parseArgs } from "node:util";

const { values } = parseArgs({ options: {
  scales: { type:"string", default:"0,10000,50000,100000,300000,500000" },
  samples: { type:"string", default:"100" },
} });
const samples = Number(values.samples);
assert.ok(isolatedDatabase && process.env.NODE_ENV === "test" && Number.isInteger(samples) && samples >= 1 && samples <= 500);
const spatial = new MeetupSpatialRepository();
const area = { origins:[{ latitude:30.0459, longitude:31.236 },{ latitude:29.9753, longitude:31.1376 }], radiusMeters:20000 };
try {
  for (const scale of values.scales.split(",").map(Number)) {
    assert.ok(Number.isSafeInteger(scale) && scale >= 0 && scale <= 500000);
    await prisma.$transaction(async tx => {
      const [db] = await tx.$queryRaw`SELECT current_database() name,host(inet_server_addr()) host`;
      assert.ok(db.name === "yalla_test_pilot" && db.host === "127.0.0.1" ||
        db.name === "yalla_test_rehearsal" && process.env.YALLA_TEST_DATABASE_URL?.includes("@127.0.0.1:15489/"));
      const start = performance.now();
      if (scale) {
        await tx.$executeRaw`CREATE TEMP TABLE discoverable_places ON COMMIT DROP AS
          WITH sample AS (SELECT area_id,category_id,operational_status,timezone FROM public.discoverable_places
            WHERE operational_status IN ('open','unknown') ORDER BY id LIMIT 1)
          SELECT gen_random_uuid() id,sample.*,true AS eligible,
            ST_SetSRID(ST_MakePoint(31.2 + ((i*1777)%10007-5003)/1000.0,30.05 + ((i*1721)%10009-5004)/1000.0),4326) location
          FROM generate_series(1,${scale}::integer) i CROSS JOIN sample`;
        await tx.$executeRaw`CREATE INDEX pilot_gist ON pg_temp.discoverable_places USING gist(location)`;
        await tx.$executeRaw`ANALYZE pg_temp.discoverable_places`;
      }
      const import_ms = performance.now()-start;
      const [stats] = await tx.$queryRaw`SELECT count(*)::int n,pg_total_relation_size('discoverable_places')::float8 bytes FROM discoverable_places`;
      assert.ok(scale ? stats.n===scale : stats.n>0);
      if (scale) {
        // Simulate both the fully eligible inventory and a mostly ineligible import staging mix.
        for (const ratio of [100, 20]) {
          if (ratio === 20) {
            await tx.$executeRaw`UPDATE pg_temp.discoverable_places SET eligible=false WHERE abs(hashtext(id::text)::bigint)%5 <> 0`;
            await tx.$executeRaw`REINDEX INDEX pg_temp.pilot_gist`;
            await tx.$executeRaw`ANALYZE pg_temp.discoverable_places`;
          }
          for (const partial of [false,true]) {
            if (partial) await tx.$executeRaw`CREATE INDEX pilot_partial ON pg_temp.discoverable_places USING gist(location) WHERE eligible`;
            const [sizes] = await tx.$queryRaw`SELECT pg_relation_size('pilot_gist')::int full_bytes,
              pg_relation_size(to_regclass('pilot_partial'))::int added_bytes`;
            const times = [];
            let index;
            for (let i=0;i<=samples;i++) {
              const [result] = await tx.$queryRaw`EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON)
                SELECT id FROM pg_temp.discoverable_places WHERE eligible AND
                location && ST_MakeEnvelope(31.1,29.95,31.35,30.16,4326) ORDER BY id LIMIT 50`;
              const plan = result["QUERY PLAN"][0];
              index = JSON.stringify(plan).match(/pilot_(gist|partial)/)?.[0];
              if (i) times.push(plan["Execution Time"]);
            }
            console.log(JSON.stringify({scale,ratio,partial,index,...sizes,median:times.sort((a,b)=>a-b)[Math.floor(samples/2)]}));
            if (partial) await tx.$executeRaw`DROP INDEX pg_temp.pilot_partial`;
          }
        }
      }
      for(const [name,query] of [
        ["viewport", client=>client.$queryRaw`SELECT id FROM discoverable_places WHERE
          location && ST_MakeEnvelope(31.1,29.95,31.35,30.16,4326) AND operational_status IN ('open','unknown')
          ORDER BY id LIMIT 50`],
        ["meetup", async client=>(await spatial.geographicCandidates(client,defaultMeetupPreferences(),area,new Date(),[],50)).rows],
      ]) {
        const indexes = [];
        let plan_ms;
        await query({async $queryRaw(parts,...params){
          const result=await tx.$queryRaw(Prisma.sql`EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) ${Prisma.sql(parts,...params)}`);
          const plan=result[0]["QUERY PLAN"][0];
          plan_ms=plan["Execution Time"];
          function walk(node){
            if(node["Index Name"]) indexes.push(node["Index Name"]);
            for(const child of node.Plans??[]) walk(child);
          }
          walk(plan.Plan);
          return [{}];
        }});
        const times=[];
        let count;
        for(let i=0;i<=samples;i++){
          const then=performance.now();
          const rows=await query(tx);
          if(i) times.push(performance.now()-then);
          count=rows.length;
          assert.ok(count>0 && count<=50);
        }
        times.sort((a,b)=>a-b);
        const p=q=>times[Math.ceil(samples*q)-1];
        console.log(JSON.stringify({name,synthetic:Boolean(scale),...stats,import_ms,plan_ms,indexes,count,samples,
          p50:p(.5),p95:p(.95),p99:p(.99),qps:samples*1000/times.reduce((a,b)=>a+b),rss:process.memoryUsage().rss}));
      }
    },{timeout:600000});
  }
} finally {await prisma.$disconnect();}
