import assert from "node:assert/strict";
const egypt=process.argv.includes("--egypt27");
const target="postgresql://fixture@127.0.0.1:15469/"+(egypt?"yalla_test_egypt27_final":"yalla_test_compact")+"?sslmode=disable";
if(process.env.DATABASE_URL!==target || process.env.DIRECT_URL!==target || process.env.NODE_ENV!=="test")throw Error("isolated compact fixture only");
const {prisma}=await import("../src/config/database.ts");
const {compactMetrics,personalDiscovery,compactRequest}=await import("../src/services/places/compact-discovery.ts");
const {default:app,routeInventory}=await import("../src/app.ts");
const {swaggerSpec:spec}=await import("../src/config/swagger.ts");
const server=app.listen(0,"127.0.0.1");
await new Promise(resolve=>server.once("listening",resolve));
const base="http://127.0.0.1:"+server.address().port;
async function post(body,history=false){
 const res=await fetch(base+"/api/places/compact"+(history?"/history":""),{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)});
 if(history){assert.equal(res.status,401);return;}
 const text=await res.text();
 assert.equal(res.status,200,text.slice(0,180));
 return [JSON.parse(text).data,Buffer.byteLength(text)];
}
try{
 assert(!compactRequest.safeParse({mode:"nearby",center:[30,31],limit:5001}).success);
 assert(!compactRequest.safeParse({mode:"cells",cells:Array(13).fill([0,1,2])}).success);
 assert(!compactRequest.safeParse({mode:"search",text:"test",uid:"other"}).success);
 const paths=spec.paths;
 for(const path of ["/api/places/compact","/api/places/compact/history"])
   assert(routeInventory.some(r=>r.method==="POST"&&r.path===path));
 for(const path of ["/api/places/compact","/api/places/compact/history"])assert(paths[path].post);
 await post({},true);
 const first=await personalDiscovery("compact-fictional-user");
 assert(first.reset);
 assert(!(await personalDiscovery("compact-fictional-user",first.cursor)).reset);
 assert((await personalDiscovery("compact-other-user",first.cursor)).reset);
 const near={mode:"nearby",center:[30.044,31.236]};
 const cells={mode:"cells",cells:[[1,1561,1502],[1,1562,1502]]};
 const [initial,size]=await post(near);
 assert(initial.reset&&initial.rows.length);
 const {writeFile}=await import("node:fs/promises");
 await writeFile(egypt?".places-data/egypt27/real.json":".places-data/national-pilot/compact/real.json",JSON.stringify(initial));
 console.log("snapshot",size,initial.rows.length);
 const delta={...near,cursor:initial.cursor};
 const [dense]=await post({...near,limit:1});
 assert(dense.limited && dense.rows.length===1);
 const [national]=await post({mode:"search",text:"coffee",bounds:[24,21,24.01,21.01]});
 assert(national.rows.length && new Set(national.rows.map(r=>r.governorate_id)).size>1);
 const [same]=await post(delta);
 assert(!same.reset&&!same.rows.length);
 const [expired]=await post({...near,cursor:crypto.randomUUID()});
 assert(expired.reset);
 await Promise.all([post(cells),post(cells)]);
 const test=initial.rows[0];
 const [country]=await prisma.$queryRaw`select country_id,version from place_eligibility_policies where is_active limit 1`;
 const hold=await prisma.place_suppressions.create({data:{country_id:country.country_id,policy_version:country.version,
   place_id:test.id,reason:"compact_fixture",evidence:{scope:"transient_fixture"}}});
 let withdrawn;
 try{
  const [change,changeBytes]=await post(delta);
  console.log("suppression delta bytes",changeBytes);
  withdrawn=change.cursor;
  assert(change.removed.includes(test.id));
  const [page]=await post(cells);
  assert(!page.pages.flatMap(p=>p.rows).some(r=>r.id===test.id));
 }finally{await prisma.place_suppressions.delete({where:{id:hold.id}});}
 const [restored,restoreBytes]=await post({...near,cursor:withdrawn});
 console.log("restoration delta bytes",restoreBytes);
 assert(!restored.reset&&restored.rows.some(r=>r.id===test.id));
 const [fresh]=await post(delta);assert(!fresh.removed.includes(test.id));delta.cursor=fresh.cursor;
 for(const input of [cells,delta,{mode:"search",text:"متحف"},{mode:"search",text:"coffee"},near]){
   const before={...compactMetrics},samples=[];
   let bytes,count,regions;
   for(let i=0;i<20;i++){
    const start=performance.now();
    const [data,n]=await post(input);
    samples.push(performance.now()-start);bytes=n;
    const rows=data.rows??data.pages.flatMap(p=>p.rows);count=rows.length;
    regions=new Set(rows.map(r=>r.governorate_id)).size;
    if(input.mode==="search")assert(count);
   }
   samples.sort((a,b)=>a-b);
   console.log(input.mode,input.text??(input.cursor?"delta":"full"),count,regions,bytes,samples[9],samples[18],samples[19],Object.fromEntries(Object.entries(compactMetrics).map(([k,v])=>[k,v-before[k]])),process.memoryUsage().rss);
 }
 const start=performance.now();
 await Promise.all(Array.from({length:8},()=>post(cells)));
 console.log("eight parallel warm cell requests ms",performance.now()-start);
 console.log(compactMetrics);
}finally{server.close();await prisma.$disconnect();}
