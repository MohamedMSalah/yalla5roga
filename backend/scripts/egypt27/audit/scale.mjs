// SQL-only stress model. Dedicated ephemeral schema in a separate empty database, no app connections.
import pg from "pg";
import { writeFile } from "node:fs/promises";
import assert from "node:assert/strict";
const options={host:"127.0.0.1",port:15469,user:"fixture",database:"yalla_test_egypt_scale",ssl:false};
const db=new pg.Client(options);
const schema="audit_scale_"+process.pid;
const clients=[];
let created=false;
await db.connect();
const query = sql => db.query(sql);
try {
 assert((await query("SELECT current_database()='yalla_test_egypt_scale' AND inet_server_port()=15469 AND host(inet_server_addr())='127.0.0.1' AND current_user='fixture' ok")).rows[0].ok);
 await query("CREATE SCHEMA "+schema);
 created=true;
 await query("SET search_path="+schema+",public; SET jit=off");
 for(let i=0;i<8;i++){
   const worker=new pg.Client(options);
   await worker.connect();clients.push(worker);
   await worker.query("SET search_path="+schema+",public;SET jit=off");
 }
 const pt="ST_SetSRID(ST_Point(31.24,30.05),4326)";
 const radius="pt && ST_Expand("+pt+",0.063) AND ST_DWithin(pt::geography,"+pt+"::geography,5000)";
 const order="ST_Distance(pt::geography,"+pt+"::geography), id";
 const queries={
 nearby:"SELECT id,name FROM bench WHERE "+radius+" ORDER BY "+order+" LIMIT 5001",
 search:"SELECT id,name FROM bench WHERE name LIKE '%garden%' ORDER BY name,id LIMIT 101",
 bbox:"SELECT id,name FROM bench WHERE pt && ST_MakeEnvelope(31.22,30.03,31.26,30.07,4326) ORDER BY id LIMIT 301",
 sync:"SELECT id,md5(row(id,name,pt)::text) FROM bench WHERE "+radius+" ORDER BY "+order+" LIMIT 5001",
 meetup:"SELECT id FROM bench WHERE pt && ST_Expand("+pt+",0.20) AND category=3 ORDER BY pt <-> "+pt+",id LIMIT 100"
 };
 for(const n of [30000,50000,100000,300000,500000]){
  await query(`CREATE UNLOGGED TABLE bench AS SELECT i id,
  (CASE WHEN i%130=0 THEN 'garden ' WHEN i%3=0 THEN 'مقهى ' ELSE 'Cafe ' END)||md5(i::text) name,
  i%13 category,ST_SetSRID(ST_Point(31.24+(i%5)*0.6+(random()-0.5)*0.36,30.05-(i%7)*0.7+(random()-0.5)*0.36),4326) pt
  FROM (SELECT setseed(0.2712)) seed,generate_series(1,${n}) i`);
  const result={n};console.log("pid",db.processID);
  for(const phase of ["scan","indexed"]){
   if(phase==="indexed")await query("CREATE INDEX ON bench USING gist(pt); CREATE INDEX ON bench USING gin(name gin_trgm_ops); CREATE INDEX ON bench(category)");
   await query("ANALYZE bench");
   const data=result[phase]={bytes:(await query("SELECT pg_total_relation_size('bench') bytes")).rows[0].bytes};
   for(const [key,sql] of Object.entries(queries)){
    const explain=(await query("EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) "+sql)).rows[0]["QUERY PLAN"][0];
    const times=[];
    for(let i=0;i<20;i++){
     const t=performance.now();
     await query(sql);
     times.push(performance.now()-t);
    }
    times.sort((a,b)=>a-b);
    data[key]={p50:times[9],p95:times[18],p99:times[19],explain};
   }
  }
  result.concurrent=[];
  for(const level of [1,4,8]){
    const elapsed=[];
    const start=performance.now();
    for(let j=0;j<48;j+=level)await Promise.all(clients.slice(0,level).map(async client=>{
      const t=performance.now();
      await client.query(queries.search);
      elapsed.push(performance.now()-t);
    }));
    const rps=48000/(performance.now()-start);
    elapsed.sort((a,b)=>a-b);
    result.concurrent.push({level,n:elapsed.length,p50:elapsed[23],p95:elapsed[45],p99:elapsed[47],rps,errors:0});
  }
  await writeFile("../docs/audit/egypt27/reconciliation/scale-"+n+".json",JSON.stringify(result,null,2));
  console.log(n,result.indexed.nearby.p50);
  await query("DROP TABLE "+schema+".bench");
 }
}finally{
 await Promise.all(clients.map(c=>c.end()));
 if(created){
   await query("DROP TABLE IF EXISTS "+schema+".bench");
   await query("DROP SCHEMA "+schema);
 }
 await db.end();
}
