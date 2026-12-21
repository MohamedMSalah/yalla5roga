import assert from "node:assert/strict";
import { writeFile } from "node:fs/promises";
const target="postgresql://fixture@127.0.0.1:15469/yalla_test_egypt27_audit?sslmode=disable";
assert(process.env.DATABASE_URL===target && process.env.DIRECT_URL===target && process.env.NODE_ENV==="test");
const {prisma}=await import("../../../src/config/database.ts");
const {Prisma}=await import("@prisma/client");
const {compactDiscovery}=await import("../../../src/services/places/compact-discovery.ts");
const plans=[];
try{
 for(const text of ["مطعم","coffee","Starbucks"]){
   await compactDiscovery({mode:"search",text},{
    catalog_state:prisma.catalog_state,
    async $queryRaw(query){
      const data=await prisma.$queryRaw(Prisma.sql`EXPLAIN(ANALYZE,BUFFERS,FORMAT JSON) ${query}`);
      plans.push({text,plan:data[0]["QUERY PLAN"][0]});
      return [];
    }
   });
 }
 await writeFile("../docs/audit/egypt27/reconciliation/search-plans.json",JSON.stringify(plans,null,2));
}finally{await prisma.$disconnect()}
