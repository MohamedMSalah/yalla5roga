import { test } from "node:test";
import assert from "node:assert/strict";
import { MeetupGeographicSearchService } from "../src/services/meetups/meetup-geographic-search.service.js";
import { defaultMeetupPreferences } from "../src/types/meetups/meetup-preferences.js";
import { getValhallaConfig } from "../src/config/valhalla.js";
import { ValhallaClient } from "../src/services/routing/valhalla-client.js";
import { ValhallaRoutingProvider } from "../src/services/routing/valhalla-routing.provider.js";
import { RoutingHealthService } from "../src/services/routing/routing-health.service.js";
import { RoutingCacheService } from "../src/services/routing/routing-cache.service.js";
import { TravelMatrixService } from "../src/services/routing/travel-matrix.service.js";
import { ReachableRegionService } from "../src/services/routing/reachable-region.service.js";

const config=getValhallaConfig({VALHALLA_ENABLED:"true",VALHALLA_BASE_URL:"http://valhalla:8002"})!;
const origin={latitude:30.0444,longitude:31.2357};
const person={scope:"alpha",id:"a",origin,profile:{mode:"CAR" as const},routingAuthorized:true};
const status=(epoch=1)=>Response.json({version:"3.9.3",tileset_last_modified:epoch,
  available_actions:["route","sources_to_targets","isochrone"]});

test("routing eviction is LRU, touches retain original expiry",async t=>{
  t.mock.timers.enable({apis:["Date","setTimeout"],now:1});
  const store=new RoutingCacheService<number>(100,2,()=>true);
  const inserted:string[]=[];
  const get=(key:string)=>store.resolve([key],async()=>{
    inserted.push(key);
    return new Map([[key,1]]);
  });
  await get("a"); await get("b");
  t.mock.timers.tick(50);
  await get("a"); await get("c"); await get("a"); await get("b");
  assert.deepEqual(inserted,["a","b","c","b"]);
  t.mock.timers.tick(51);
  await get("a");
  assert.equal(inserted.length,5);
});

test("contours coalesce only within authorized scope, graph, time and costing and isolate mutations",async()=>{
  let epoch=1, loads=0;
  const provider=new ValhallaRoutingProvider(new ValhallaClient(config,async(url,options)=>{
    if(String(url).endsWith("/status")) return status(epoch);
    loads++;
    const minutes=JSON.parse(String(options?.body)).contours[0].time;
    return Response.json({type:"FeatureCollection",features:[{type:"Feature",properties:{metric:"time",contour:minutes},
      geometry:{type:"Polygon",coordinates:[[[31,30],[32,30],[32,31],[31,30]]]}}]});
  }),100);
  const service=new ReachableRegionService(provider,new RoutingHealthService(provider));
  const run=(p=person,minutes=10)=>service.calculate([p],minutes,new AbortController().signal);
  const [[first]]=await Promise.all(Array.from({length:20},()=>run()));
  assert.equal(first.status,"REACHABLE");
  first.value.geometries.splice(0);
  const [again]=await run();
  assert.equal(again.status,"REACHABLE");
  assert.equal(again.value.geometries.length,1);
  assert.equal((await run({...person,routingAuthorized:false}))[0].status,"ROUTING_CONSENT_REQUIRED");
  assert.equal(loads,1);
  await run({...person,scope:"beta"});
  await run(person,11);
  await service.calculate([{...person,profile:{mode:"CAR",costingOptions:{use_tolls:0}}}],10,new AbortController().signal);
  epoch++;
  await run();
  assert.equal(loads,5);
});

test("twenty unique origins, a repeated origin and two destination IDs use one 20x1 matrix",async()=>{
  let loads=0;
  const provider=new ValhallaRoutingProvider(new ValhallaClient(config,async(url,options)=>{
    if(String(url).endsWith("/status")) return status();
    loads++;
    const {sources,targets}=JSON.parse(String(options?.body));
    assert.equal(sources.length,20);
    assert.equal(targets.length,1);
    const grid=sources.map((_:unknown,i:number)=>[i+1]);
    return Response.json({units:"kilometers",sources_to_targets:{distances:grid,durations:grid}});
  }),100);
  const service=new TravelMatrixService(provider,new RoutingHealthService(provider),60);
  const people=Array.from({length:20},(_,i)=>({...person,id:String(i),origin:{...origin,latitude:origin.latitude+i/1000}}));
  const more={...person,id:"duplicate",scope:"beta",origin:{longitude:origin.longitude,latitude:origin.latitude}};
  const destinations=["one","two"].map(id=>({id,point:{latitude:30.1,longitude:31.25}}));
  const rows=await service.estimate([...people,more],destinations);
  assert.equal(rows.length,42);
  assert.equal(rows[40].participant_id,"duplicate");
  assert.equal(rows[40].duration_seconds,1);
  assert.equal(rows[41].place_id,"two");
  assert.deepEqual(await service.estimate([...people,more],destinations),rows);
  assert.equal(loads,1);
});

test("shared radius reuses identical consented inputs while querying the catalog every time", async () => {
  const service = new MeetupGeographicSearchService();
  let calculations = 0, queries = 0;
  const run = (latitude: number, authorized = true) => service.search({
    participants: [{id:"a", origin:{...origin,latitude}, locationAuthorized:authorized}],
    preferences: defaultMeetupPreferences(), limit:10, signal:new AbortController().signal,
    io: {
      coveringRadius: async () => { calculations++; return 0; },
      candidates: async () => { queries++; return {candidates:[],limited:false,geometry:null}; },
    },
  });
  await run(30);
  const first = queries;
  assert.ok(first > 0);
  await run(30);
  assert.equal(calculations,1);
  assert.equal(queries,2*first);
  await run(30,false);
  assert.equal(queries,2*first);
  await run(31);
  assert.equal(calculations,2);
});

test("intercity requests finish the driving matrix before broad searches without discarding modes", async () => {
  const calls:string[]=[];
  const provider=new ValhallaRoutingProvider(new ValhallaClient(config,async(url,options)=>{
    if(String(url).endsWith("/status")) return status();
    calls.push(JSON.parse(String(options?.body)).costing);
    return Response.json({units:"kilometers",sources_to_targets:{distances:[[220]],durations:[[7000]]}});
  }),100);
  const service=new TravelMatrixService(provider,new RoutingHealthService(provider),60);
  const rows=await service.estimate((["WALKING","BICYCLE","CAR"] as const).map(mode=>({
    ...person,id:mode,profile:{mode},
  })),[{id:"alex",point:{latitude:31.2,longitude:29.92}}]);
  assert.deepEqual(calls,["auto","pedestrian","bicycle"]);
  assert.deepEqual(rows.map(r=>r.participant_id),["WALKING","BICYCLE","CAR"]);
  assert.ok(rows.every(r=>r.status==="REACHABLE"));
});
