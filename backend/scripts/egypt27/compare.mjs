import pg from "pg";
import assert from "node:assert/strict";
import {writeFile} from "node:fs/promises";
const db=new pg.Client({host:"127.0.0.1",user:"fixture",database:"yalla_test_egypt27_final",port:15469,ssl:false});
await db.connect();
try {
 await db.query("BEGIN READ ONLY");
 const center="ST_SetSRID(ST_Point(31.236,30.044),4326)";
 const distance="ST_Distance(p.location::geography,"+center+"::geography)";
 const query=predicate=>"SELECT p.id FROM discoverable_places p WHERE p.operational_status IN ('open','unknown') AND p.location && ST_Expand("+center+",0.0625) AND "+predicate+" ORDER BY "+distance+",p.id LIMIT 5001";
 const sql=[query("ST_DWithin(p.location::geography,"+center+"::geography,5000)"),query(distance+"<=5000")];
 const times=[[],[]], plans=[];
 let ids;
 for(const q of sql)plans.push((await db.query("EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) "+q)).rows[0]["QUERY PLAN"][0]);
 for(let i=0;i<20;i++)for(const j of [i%2,1-i%2]){
   const t=performance.now();
   const {rows}=await db.query(sql[j]);
   times[j].push(performance.now()-t);
   if(ids)assert.deepEqual(rows,ids);
   else ids=rows;
 }
 const results=times.map(x=>{x.sort((a,b)=>a-b);return {p50:x[9],p95:x[18],p99:x[19]}});
 console.log(ids.length,results);
 await writeFile("../docs/audit/egypt27/nearby.json",JSON.stringify({count:ids.length,results,sql,plans},null,2)+"\n");
}finally{await db.end()}
