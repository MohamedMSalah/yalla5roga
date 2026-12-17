import assert from "node:assert/strict";
import { writeFile } from "node:fs/promises";
const target="postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_cities?sslmode=disable";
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
 const {compactMetrics}=await import("../../../src/services/places/compact-discovery.ts");
 const data=[];
 const visible=new Set((await prisma.$queryRaw`SELECT id FROM discoverable_places`).map(x=>x.id));
 const sites=await prisma.$queryRaw`SELECT DISTINCT ON(d.region) d.region,p.latitude::float8 lat,p.longitude::float8 lng FROM cities.accepted d JOIN discoverable_places p ON d.pid=p.id ORDER BY d.region,p.id`;
 for(const s of sites){
  for(let i=0;i<10;i++){
    const q={mode:"nearby",center:[s.lat,s.lng],radius:5000,limit:5000};
    const first=await post(q);
    const delta=await post({...q,cursor:first.page.cursor});
    assert(!delta.page.reset && !delta.page.rows.length && !delta.page.removed.length);
    const cell=await post({mode:"cells",cells:[[0,Math.floor(s.lng*100),Math.floor(s.lat*100)]]});
    data.push({region:s.region,n:first.page.rows.length,limited:first.page.limited,ms:first.ms,bytes:first.bytes,deltaMs:delta.ms,deltaBytes:delta.bytes,cellMs:cell.ms});
  }
 }
 assert.equal(compactMetrics.hits,27); const search=[];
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
await writeFile("../docs/audit/egypt27/cities/repeated.json",JSON.stringify({data,compactMetrics,search,batches,rss:process.memoryUsage().rss},null,2)+"\n");
 console.log(data.length,"venue probes passed",search);
} finally {server.close();await prisma.$disconnect();}
