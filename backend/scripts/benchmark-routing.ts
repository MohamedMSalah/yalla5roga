// Run with tests/support/isolated-database.ts preloaded. No production providers.
import assert from "node:assert/strict";
import { monitorEventLoopDelay } from "node:perf_hooks";
import { setTimeout as sleep } from "node:timers/promises";
import { createHash } from "node:crypto";
import { isolatedDatabase } from "../tests/support/isolated-database.js";
import { prisma } from "../src/config/database.js";
import { createFixturePlaces } from "../tests/support/meetups-v2-fixtures.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { MeetupSpatialRepository } from "../src/repositories/meetups/meetup-spatial.repository.js";
import { MeetupCandidateFilterService } from "../src/services/meetups/meetup-candidate-filter.service.js";
import { MeetupGeographicSearchService } from "../src/services/meetups/meetup-geographic-search.service.js";
import { getValhallaConfig } from "../src/config/valhalla.js";
import { ValhallaClient } from "../src/services/routing/valhalla-client.js";
import { ValhallaRoutingProvider } from "../src/services/routing/valhalla-routing.provider.js";
import { RoutingHealthService } from "../src/services/routing/routing-health.service.js";
import { TravelMatrixService } from "../src/services/routing/travel-matrix.service.js";
import { RouteService } from "../src/services/routing/route.service.js";
import { ReachableRegionService } from "../src/services/routing/reachable-region.service.js";

const counts = new Map<string, number>();
const hash = (value: unknown) => createHash("sha256").update(JSON.stringify(value)).digest("hex").slice(0,16);
async function measure(name: string, repeat: number, fn: () => Promise<unknown>) {
  counts.clear();
  const times = [], results = new Set<string>();
  const start = performance.now();
  for (let i=0; i<repeat; i++) {
    const before = performance.now();
    const value = await fn();
    times.push(performance.now()-before);
    results.add(hash(value));
  }
  const first = times[0];
  const sorted = times.slice().sort((a,b)=>a-b);
  const quantile = (p: number) => sorted[Math.ceil(repeat*p)-1];
  console.log(JSON.stringify({name, repeat, first, median: quantile(.5), p95: quantile(.95), p99: quantile(.99),
    rps: 1000*repeat/(performance.now()-start), calls: Object.fromEntries(counts), hashes:[...results]}));
  assert.equal(results.size,1);
}

const point = (i: number) => ({latitude:30.0444-i*.00015, longitude:31.2357+i*.00015});
const people = (n: number) => Array.from({length:n}, (_,i)=>({id:String(i),scope:"fixture-"+i,
  origin:point(i),profile:{mode:"CAR" as const},routingAuthorized:true,locationAuthorized:true}));
const target = {latitude:30.0259,longitude:31.2156};
const url = process.env.YALLA_TEST_VALHALLA_URL;
async function graph() {
  assert.ok(url && /^http:\/\/127\.0\.0\.1:\d+$/.test(url));
  const config = getValhallaConfig({VALHALLA_ENABLED:"true",VALHALLA_BASE_URL:url})!;
  const client = new ValhallaClient(config, (input, init) => {
    const action=String(input).split("/").pop()!;
    counts.set(action,(counts.get(action)??0)+1);
    return fetch(input,init);
  });
  const provider = new ValhallaRoutingProvider(client,100);
  const health = new RoutingHealthService(provider);
  const regions = new ReachableRegionService(provider,health);
  const routes = new RouteService(provider,health,60);
  const matrices = new TravelMatrixService(provider,health,60);
  await measure("preview",7,async()=>{
    const r=await routes.preview({ownerId:"fixture",expiresAt:new Date(Date.now()+60_000),
      context:{kind:"outing",id:"fixture"},input_version:1,
      origin:{...point(0),name:"fixture",name_ar:null},destination:{...target,name:"fixture",name_ar:null},mode:"CAR"});
    assert.equal(r.status,"AVAILABLE");
    return [r.distance_meters,r.duration_seconds,r.geometry];
  });
  for (const n of [2,4,8,10,20]) {
    const participants=people(n);
    const destinations=[{id:"giza"+n,point:{...target,latitude:target.latitude+n*.0001}}];
    await measure("matrix-"+n+"x1",7,async()=>{
      const rows=await matrices.estimate(participants,destinations);
      assert.equal(rows.length,n);
      assert.ok(rows.every(row=>row.status==="REACHABLE"));
      return rows.map(r=>[r.distance_meters,r.duration_seconds]);
    });
  }
  await measure("exact10",5,async()=>{
    const [r]=await regions.calculate(people(1),10,AbortSignal.timeout(15000));
    assert.equal(r.status,"REACHABLE");
    return r;
  });
}
async function discovery() {
  assert.ok(isolatedDatabase && process.env.NODE_ENV==="test");
  const rollback = new Error("discard fixtures");
  const repo=new MeetupSpatialRepository();
  const filter=new MeetupCandidateFilterService();
  const service=new MeetupGeographicSearchService(undefined,undefined,false);
  try {
    await prisma.$transaction(async tx=>{
      assert.equal(await tx.places.count(),0,"Use an empty seeded fixture");
      const base=Array.from({length:180},(_,i)=>({id:"081522ba-0329-4122-a0ea-"+String(i+1).padStart(12,"0"),
        name:"Synthetic cafe "+i, latitude:30.0444-(i%14)*.0003,longitude:31.2357+Math.floor(i/14)*.0003}));
      const preferences=defaultMeetupPreferences();
      for (const count of [10,50,180]) {
        await createFixturePlaces(tx,base.slice(count===10?0:count===50?10:50,count));
        for (const n of [2,4,8,10,20]) {
          const participants=people(n);
          await measure("discovery-"+n+"x"+count,11,async()=>{
            const result=await service.search({participants,preferences,limit:10,signal:AbortSignal.timeout(5000),
              io:{coveringRadius:points=>repo.coveringRadius(tx,points),
                candidates:(area,limit)=>filter.withinSharedArea(tx,preferences,area,[],limit,new Date())}});
            const ids=result.ranked.map(row=>row.candidate.placeId);
            assert.equal(result.candidateCount,count);
            assert.equal(new Set(ids).size,10);
            return ids;
          });
        }
      }
      throw rollback;
    },{timeout:120000});
  } catch(error) { if(error!==rollback) throw error; }
  assert.equal(await prisma.places.count(),0);
}
// Fixed arrival times include scheduling delay. Do not let a slow response
// postpone the next arrival and make a saturated server appear healthy.
async function sustainedDiscovery() {
  assert.ok(isolatedDatabase && process.env.NODE_ENV === "test");
  assert.equal(await prisma.places.count(), 50, "Use a dedicated 50-place synthetic Cairo fixture");
  const spatial = new MeetupSpatialRepository();
  const filter = new MeetupCandidateFilterService();
  const service = new MeetupGeographicSearchService(undefined, undefined, false);
  const preferences = defaultMeetupPreferences();
  const delay = monitorEventLoopDelay({resolution: 10});
  let sequence = 0;
  for (const rate of [5, 10, 20, 30, 40]) {
    const times: number[] = [];
    let pending = 0, peak = 0, failures = 0, rss = 0;
    const jobs: Promise<void>[] = [];
    const cpu = process.cpuUsage();
    delay.reset();
    delay.enable();
    const start = performance.now();
    for (let i = 0; i < rate * 30; i++) {
      const at = start + i * 1000 / rate;
      await sleep(Math.max(0, at - performance.now()));
      if (pending >= 20) { failures++; continue; }
      const offset = ++sequence * 0.00000001;
      const participants = people(10).map(p => ({ ...p,
        origin: {...p.origin, longitude: p.origin.longitude + offset} }));
      peak = Math.max(peak, ++pending);
      jobs.push(prisma.$transaction(async tx => {
        const result = await service.search({participants, preferences, limit:10, signal:AbortSignal.timeout(5000),
          io:{coveringRadius: points => spatial.coveringRadius(tx,points),
            candidates:(area,limit) => filter.withinSharedArea(tx,preferences,area,[],limit,new Date())}});
        assert.equal(result.candidateCount, 50);
        assert.equal(new Set(result.ranked.map(r => r.candidate.placeId)).size, 10);
      }).then(() => { times.push(performance.now() - at); }, error => {
        if (!failures) console.error(error.name, error.code);
        failures++;
      }).finally(() => { pending--; }));
      rss = Math.max(rss, process.memoryUsage.rss());
      if (failures > rate) break;
    }
    await Promise.all(jobs);
    delay.disable();
    const used = process.cpuUsage(cpu);
    const duration = Math.max(30000, performance.now() - start);
    times.sort((a,b) => a-b);
    const pct = (q:number) => times[Math.ceil(times.length*q)-1];
    const cpuPct = (used.user + used.system) / (10 * duration);
    console.log(JSON.stringify({rate, duration, success:times.length, failures, peak, rss, cpuPct,
      rps:times.length * 1000 / duration, p50:pct(.5), p95:pct(.95), p99:pct(.99), loopP99:delay.percentile(99)/1e6}));
    if (failures || pct(.5) >= 500 || pct(.95) >= 2000 || cpuPct > 80) break;
  }
}
const run = process.argv.includes("--graph") ? graph :
  process.argv.includes("--sustained") ? sustainedDiscovery : discovery;
run().catch(err=>{console.error(err);process.exitCode=1;}).finally(()=>prisma.$disconnect());
