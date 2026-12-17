import assert from "node:assert/strict";
import {writeFile} from "node:fs/promises";
const target="postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_final?sslmode=disable";
assert(process.env.DATABASE_URL===target && process.env.DIRECT_URL===target && process.env.NODE_ENV==="test");
const {prisma}=await import("../../src/config/database.ts");
const {MeetupSpatialRepository}=await import("../../src/repositories/meetups/meetup-spatial.repository.ts");
const {compactDiscovery}=await import("../../src/services/places/compact-discovery.ts");
try {
 const centers=await prisma.$queryRaw`SELECT DISTINCT ON (g.administrative_code) g.administrative_code code,p.latitude::float8 latitude,p.longitude::float8 longitude
 FROM discoverable_places p JOIN areas a ON p.area_id=a.id JOIN governorates g ON g.id=a.governorate_id
 WHERE p.operational_status IN ('open','unknown') ORDER BY g.administrative_code,p.id`;
 assert.equal(centers.length,27);
 const map=[];
 for(const {code,latitude,longitude} of centers){
  const start=performance.now();
  const cells=[[0,Math.floor(longitude*100),Math.floor(latitude*100)]];
  const page=await compactDiscovery({mode:"cells",cells});
  assert(page.pages[0].rows.length,code);
  map.push({code,ms:performance.now()-start,rows:page.pages[0].rows.length,limited:page.pages[0].limited});
 }
 await writeFile(".places-data/egypt27/centers.json",JSON.stringify(centers));
 const repo=new MeetupSpatialRepository();
 const preferences={governorateIds:[],cityIds:[],areaIds:[],categoryIds:["cafes"],budgetLevels:[],minimumRating:null,requireOpenAtMeetupTime:false};
 const meetup=[];
 for(const [label,points,radiusMeters] of [
  ["Cairo-Giza",[[30.044,31.236],[30.022,31.21]],8000],
  ["Cairo-Alexandria",[[30.044,31.236],[31.2,29.91]],130000],
  ["no shared area",[[30.044,31.236],[31.2,29.91]],3000]]){
  const times=[];
  let ids;
  for(let i=0;i<20;i++){
   const t=performance.now();
   const result=await repo.geographicCandidates(prisma,preferences,{origins:points.map(([latitude,longitude])=>({latitude,longitude})),radiusMeters},new Date(),[],50);
   times.push(performance.now()-t);
   ids=result.rows.map(x=>x.id);
   assert.equal(new Set(ids).size,ids.length);
   assert(ids.length<=50);
  }
  const [valid]=await prisma.$queryRaw`SELECT count(*)::int n FROM discoverable_places WHERE category_id='cafes' AND id=ANY(${ids}::uuid[])`;
  assert.equal(valid.n,ids.length);
  if(label==="no shared area")assert.equal(ids.length,0);
  else assert(ids.length>0);
  times.sort((a,b)=>a-b);
  meetup.push({label,n:ids.length,p50:times[9],p95:times[18],p99:times[19]});
 }
 console.log(meetup);
 await writeFile("../docs/audit/egypt27/probes.json",JSON.stringify({map,meetup},null,2)+"\n");
}finally{await prisma.$disconnect()}
