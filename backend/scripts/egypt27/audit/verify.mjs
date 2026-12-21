import assert from "node:assert/strict";
import { writeFile } from "node:fs/promises";
const target="postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_audit?sslmode=disable";
assert(process.env.DATABASE_URL===target && process.env.DIRECT_URL===target && process.env.NODE_ENV==="test");
const {prisma}=await import("../../../src/config/database.ts");
const {default:app,routeInventory}=await import("../../../src/app.ts");
const {swaggerSpec}=await import("../../../src/config/swagger.ts");
const {MeetupSpatialRepository}=await import("../../../src/repositories/meetups/meetup-spatial.repository.ts");
const path="/api/places/compact";
const server=app.listen(0,"127.0.0.1");
await new Promise(resolve=>server.once("listening",resolve));
const endpoint="http://127.0.0.1:"+server.address().port+path;
async function post(q,expected=200,suffix=""){
 const start=performance.now();
 const res=await fetch(endpoint+suffix,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(q)});
 assert.equal(res.status,expected);
 const raw=await res.text();
 if(expected!==200)return;
 return {page:JSON.parse(raw).data,ms:Math.round((performance.now()-start)*100)/100,bytes:Buffer.byteLength(raw)};
}
try {
 for(const route of [path,path+"/history"]){
  assert(routeInventory.some(r=>r.method==="POST"&&r.path===route));
  assert(swaggerSpec.paths[route].post);
 }
 await post({},401,"/history");
 await post({mode:"nearby",center:[30,31],limit:5001},400);
 const samples=await prisma.$queryRaw`SELECT DISTINCT ON (r.region) r.region,p.id,p.latitude::float8 lat,p.longitude::float8 lng,
 g.id governorate,p.category_id category FROM (SELECT region,new_place,1 priority FROM review27.released UNION ALL SELECT region,pid,0 FROM metro.destinations) r JOIN discoverable_places p ON r.new_place=p.id
 JOIN areas a ON p.area_id=a.id JOIN governorates g ON g.id=a.governorate_id
 ORDER BY r.region,r.priority,p.id`;
 assert.equal(samples.length,27);
 const visible=new Set((await prisma.$queryRaw`SELECT id FROM discoverable_places`).map(x=>x.id));
 const additions=await prisma.$queryRaw`SELECT d.region,p.id,p.latitude::float8 lat,p.longitude::float8 lng,
 g.id governorate,p.category_id category FROM audit27.recovered d JOIN discoverable_places p ON p.id=d.pid JOIN areas a ON p.area_id=a.id JOIN governorates g ON g.id=a.governorate_id WHERE g.administrative_code=d.region`;
 assert.equal(additions.length,12);
 assert(swaggerSpec.components.schemas.Place.properties.description_ar);
 for(const s of additions){
   const response=await fetch(endpoint.replace(/compact$/,s.id));
   assert.equal(response.status,200);
   const {data}=await response.json();
   assert(data.description_ar && data.description_en,Object.keys(data).join(","));
 }
 const fixture=await post({mode:'nearby',center:[30.0444,31.2357],radius:5000,limit:5000});
 await writeFile('.places-data/egypt27/audit/nearby.json',JSON.stringify(fixture.page));
 await writeFile('.places-data/egypt27/audit/centers.json',JSON.stringify(samples.map(({lat,lng})=>({latitude:lat,longitude:lng}))));
 const data=[];
 const meetup=new MeetupSpatialRepository();
 for(const s of [...samples,...additions]){
   if(data.length && data.length%90===0) await new Promise(resolve=>setTimeout(resolve,61000));
   const q={mode:"nearby",radius:500,limit:300,center:[s.lat,s.lng]};
   const near=await post(q);
   const delta=await post({...q,cursor:near.page.cursor});
   const map=await post({mode:"cells",categories:[s.category],governorate:s.governorate,cells:[[0,Math.floor(s.lng*100),Math.floor(s.lat*100)]]});
   assert(near.page.reset && near.page.rows.length<=300);
   assert(!delta.page.reset && !delta.page.rows.length && !delta.page.removed.length);
   for(const rows of [near.page.rows,map.page.pages[0].rows]){
     assert(rows.some(r=>r.id===s.id),s.region);
     assert(rows.every(r=>visible.has(r.id)));
     assert.equal(rows.length,new Set(rows.map(r=>r.id)).size);
   }
   const pref={governorateIds:[s.governorate],cityIds:[],areaIds:[],categoryIds:[s.category],budgetLevels:[],minimumRating:null,requireOpenAtMeetupTime:false};
   const started=performance.now(); const result=await meetup.geographicCandidates(prisma,pref,{origins:[{latitude:s.lat,longitude:s.lng}],radiusMeters:500},new Date(),[],50);
   assert(result.rows.length<=50 && result.rows.some(r=>r.id===s.id) && result.rows.every(r=>visible.has(r.id)));
   data.push({code:s.region,nearby:near.page.rows.length,cell:map.page.pages[0].rows.length,meetup:result.rows.length,nearbyMs:near.ms,nearbyBytes:near.bytes,deltaBytes:delta.bytes,mapMs:map.ms,mapBytes:map.bytes,deltaMs:delta.ms,meetupMs:Math.round((performance.now()-started)*100)/100});
 }
 const search=[];
 for(const text of ["مطعم","coffee"]){
  const response=await post({mode:"search",text,bounds:[24,21,24.001,21.001]});
  const rows=response.page.rows;
  assert(rows.length<=160 && rows.every(r=>visible.has(r.id)));
  const regions=new Set(rows.map(r=>r.governorate_id)).size;
  assert(regions>1);
  search.push({text,ms:response.ms,bytes:response.bytes,regions,count:rows.length,limited:response.page.limited});
 }
 const batches=[];
for(let i=0;i<5;i++){
 const responses=await Promise.all(["مطعم","coffee","مقهى","pizza"].map(text=>post({mode:"search",text})));
 batches.push(responses.map(({page,ms,bytes})=>({ms,bytes,rows:page.rows.length})));
}
await writeFile("../docs/audit/egypt27/reconciliation/probes.json",JSON.stringify({fixtureBytes:fixture.bytes,data,search,batches,rss:process.memoryUsage().rss},null,2)+"\n");
 console.log(data.length,"venue probes passed",search);
} finally {server.close();await prisma.$disconnect();}
