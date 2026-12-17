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
      assert.deepEqual(db,{name:"yalla_test_pilot",host:"127.0.0.1"});
      const start = performance.now();
      if (scale) {
        await tx.$executeRaw`CREATE TEMP TABLE discoverable_places ON COMMIT DROP AS
          WITH sample AS (SELECT area_id,category_id,operational_status,timezone FROM public.discoverable_places
            WHERE operational_status IN ('open','unknown') ORDER BY id LIMIT 1)
          SELECT gen_random_uuid() id,sample.*,
            ST_SetSRID(ST_MakePoint(31.2 + ((i*1777)%10007-5003)/1000.0,30.05 + ((i*1721)%10009-5004)/1000.0),4326) location
          FROM generate_series(1,${scale}::integer) i CROSS JOIN sample`;
        await tx.$executeRaw`CREATE INDEX pilot_gist ON pg_temp.discoverable_places USING gist(location)`;
        await tx.$executeRaw`ANALYZE pg_temp.discoverable_places`;
      }
      const import_ms = performance.now()-start;
      const [stats] = await tx.$queryRaw`SELECT count(*)::int n,pg_total_relation_size('discoverable_places')::float8 bytes FROM discoverable_places`;
      assert.ok(scale ? stats.n===scale : stats.n>0);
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
