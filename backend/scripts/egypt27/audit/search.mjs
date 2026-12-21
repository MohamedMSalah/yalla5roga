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
const {compactMetrics}=await import("../../../src/services/places/compact-discovery.ts");
import {execFileSync} from "node:child_process";
const results=[];
// Windows process totals on the dedicated fixture host. Samples outside timed loops.
const usage=()=>JSON.parse(execFileSync('powershell.exe',['-NoProfile','-Command',
 '$p=Get-Process postgres;@{cpuSeconds=($p|Measure-Object CPU -Sum).Sum;workingSet=($p|Measure-Object WorkingSet64 -Sum).Sum}|ConvertTo-Json -Compress'],{encoding:'utf8',windowsHide:true}));
const terms=["مطعم","coffee","مقهى","pizza","Starbucks","متحف","garden","حلوان"];
import {createHash} from 'node:crypto';
try {
 for(const concurrency of [1,4,8]){
   const before=usage();const lat=[], ids=[],sizes=[];
   const start=performance.now(), counters={...compactMetrics};
   for(let i=0;i<48;i+=concurrency){
     const pages=await Promise.all(Array.from({length:concurrency},(_,j)=>post({mode:"search",text:terms[(i+j)%terms.length]})));
     for(const {page,bytes,ms} of pages){
       lat.push(ms);sizes.push(bytes);ids.push(page.rows.map(r=>r.id));
     }
   }
   const t=performance.now()-start;
   lat.sort((a,b)=>a-b);
   const connections=await prisma.$queryRaw`select count(*)::int n from pg_stat_activity where datname=current_database()`;
   const after=usage();results.push({postgresCpuSeconds:after.cpuSeconds-before.cpuSeconds,postgresWorkingSet:after.workingSet,concurrency,n:lat.length,p50:lat[23],p95:lat[45],p99:lat[47],rps:48000/t,errors:0,bytes:sizes.reduce((a,b)=>a+b),connectionsAfter:connections[0].n,rss:process.memoryUsage().rss,
    counters:Object.fromEntries(Object.entries(compactMetrics).map(([k,n])=>[k,n-counters[k]])),ids:createHash("sha256").update(JSON.stringify(ids)).digest("hex")});
 }
 const phase=process.argv[2];assert(["before","after"].includes(phase));
 await writeFile("../docs/audit/egypt27/reconciliation/search-"+phase+".json",JSON.stringify(results,null,2));
 console.table(results.map(({concurrency,p50,p95,p99,rps})=>({concurrency,p50,p95,p99,rps})));
}finally{server.close();await prisma.$disconnect()}
