// Run from backend on the validated cities fixture. Public output contains aggregates only.
import pg from "pg";
import { readFile,writeFile } from "node:fs/promises";
import assert from "node:assert/strict";
const database="yalla_test_egypt27_cities";
const db=new pg.Client({database,user:"fixture",host:"127.0.0.1",port:15469,ssl:false});
const dir="../docs/audit/egypt27/cities/";
const rows=async text=>(await db.query(text)).rows;
const one=async text=>(await rows(text))[0];
const json=async file=>JSON.parse(await readFile(file,"utf8"));
const save=(file,value)=>writeFile(dir+file+".json",JSON.stringify(value,null,2)+"\n");
await db.connect();
try {
 await db.query("BEGIN READ ONLY");
 assert((await one("SELECT current_database()='"+database+"' AND host(inet_server_addr())='127.0.0.1' AND inet_server_port()=15469 AND NOT EXISTS(SELECT FROM users) ok")).ok);
 const summary=await one(`SELECT count(*)::int canonical,count(brand_id)::int branch_links,
 (SELECT count(*)::int FROM brands) brands,(SELECT count(*)::int FROM areas) areas,
 (SELECT count(*)::int FROM discoverable_places) discoverable,
 (SELECT count(brand_id)::int FROM discoverable_places) public_branch_links,
 (SELECT count(*)::int FROM place_sources) source_links,
 (SELECT count(*)::int FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL) applied,
 md5(string_agg(id::text,',' ORDER BY id)) id_digest FROM places`);
 const target=await rows(`WITH goals(region,goal) AS (VALUES ('EG-C',40000),('EG-GZ',25000),('EG-ALX',20000)),
 totals AS (SELECT c.region,goal,count(*)::int canonical,count(f.id)::int visible,
 count(*) FILTER (WHERE b.visible)::int metro_visible,count(*) FILTER (WHERE old.visible AND p.id NOT IN (SELECT id FROM metro.correction))::int original_visible,
 count(*) FILTER (WHERE b.id IS NULL)::int added,count(*) FILTER (WHERE b.visible AND f.id IS NULL)::int hidden,
 count(*) FILTER (WHERE NOT b.visible AND f.id IS NOT NULL)::int restored,
 count(distinct f.category_id)::int categories,count(distinct f.brand_id)::int brands,count(f.brand_id)::int branches,
 count(*) FILTER (WHERE f.geography='both_layers')::int dual_boundary,
 count(f.name_ar)::int named_ar,count(f.name_en)::int named_en,count(f.address)::int addressed,
 count(f.description_en)::int paired_drafts,count(p.description) FILTER(WHERE f.id IS NOT NULL)::int public_descriptions,
 count(*) FILTER(WHERE f.operational_status='open' AND f.geography='both_layers')::int explicit_open_dual,
 count(f.last_verified_at)::int verified_timestamp,count(*) FILTER(WHERE f.operational_status='unknown')::int unknown_operation
 FROM cities.coverage c JOIN goals USING(region) JOIN places p ON c.aid=p.area_id LEFT JOIN cities.profiles f ON p.id=f.id
 LEFT JOIN cities.baseline b ON b.id=p.id LEFT JOIN metro.prior old ON old.id=p.id
 GROUP BY 1,2)
 SELECT *,goal*7/10 minimum,goal*7/10-visible minimum_gap,round(100.0*visible/goal,2)::float8 visible_pct,
 round(100.0*dual_boundary/goal,2)::float8 dual_boundary_pct FROM totals ORDER BY goal DESC`);
 const areas=await rows(`WITH source AS (SELECT aid,jsonb_object_agg(provider,n) input FROM
 (SELECT aid,provider,count(*) n FROM cities.area_decisions GROUP BY 1,2) t GROUP BY 1),
 cats AS (SELECT area_id,jsonb_object_agg(category_id,n) categories FROM
 (SELECT area_id,category_id,count(*) n FROM cities.profiles GROUP BY 1,2) t GROUP BY 1),
 tally AS (SELECT p.area_id,count(*)::int canonical,count(f.id)::int visible,count(f.added_by)::int added,
 count(*) FILTER (WHERE b.visible)::int before,count(f.brand_id)::int branches,count(f.parent)::int tenants
 FROM places p LEFT JOIN cities.profiles f ON f.id=p.id LEFT JOIN cities.baseline b ON b.id=p.id GROUP BY p.area_id)
 SELECT c.region,c.aid,c.name_ar,c.name_en,a.area_type,e.city_ref,e.name_en city_en,e.name_ar city_ar,
 coalesce(s.input,'{}') observations,coalesce(t.canonical,0) canonical,coalesce(t.visible,0) visible,
 coalesce(t.before,0) metro_visible,coalesce(t.added,0) added,coalesce(t.branches,0) branches,coalesce(t.tenants,0) tenants,
 coalesce(k.categories,'{}') categories,
 CASE WHEN coalesce(t.visible,0)=0 THEN 'empty' WHEN t.visible<5 THEN 'under_five' ELSE 'not_exhaustive' END gap
 FROM cities.coverage c JOIN areas a ON a.id=c.aid LEFT JOIN egypt27.city_evidence e ON e.area_id=c.aid
 LEFT JOIN source s USING(aid) LEFT JOIN cats k ON k.area_id=c.aid LEFT JOIN tally t ON t.area_id=c.aid ORDER BY c.region,c.name_en,c.aid`);
 assert.equal(areas.length,417);
 assert.equal(areas.reduce((n,a)=>n+a.visible,0),15636);
 await save("areas",areas);
 const metrics={date:"2026-12-18",original:{canonical:26853,visible:25769,areas:1691,brands:98,branches:933},
 metro:{canonical:26861,visible:25813,brands:99,branches:974},summary,target,
 coverage:{empty:areas.filter(a=>!a.visible).length,underFiveNonzero:areas.filter(a=>a.visible&&a.visible<5).length,unknownCity:areas.filter(a=>!a.city_ref).length},
 governorates:await rows(`SELECT g.administrative_code code,count(*)::int canonical,count(v.id)::int visible,count(v.brand_id)::int branches,count(distinct v.category_id)::int categories FROM places p JOIN areas a ON p.area_id=a.id JOIN governorates g ON a.governorate_id=g.id LEFT JOIN discoverable_places v ON v.id=p.id GROUP BY 1 ORDER BY 1`),
 cities:await rows(`SELECT c.region,e.city_ref,e.name_en,e.name_ar,count(f.id)::int visible FROM cities.coverage c LEFT JOIN egypt27.city_evidence e ON e.area_id=c.aid LEFT JOIN cities.profiles f ON f.area_id=c.aid GROUP BY 1,2,3,4 ORDER BY 1,2`),
 categories:await rows(`SELECT f.region,t.id,t.name_ar,t.name_en,count(*)::int visible,count(f.added_by)::int added FROM cities.profiles f JOIN place_categories t ON t.id=f.category_id GROUP BY 1,2 ORDER BY 1,2`),
 brands:await rows(`SELECT f.region,b.id,b.name,count(*)::int visible_branches,count(f.added_by)::int added,count(*) FILTER(WHERE f.brand_evidence='locator_checked')::int locator_checked FROM cities.profiles f JOIN brands b ON b.id=f.brand_id GROUP BY 1,2 ORDER BY 1,3`),
 malls:await rows(`SELECT p.name,count(*)::int tenants FROM cities.complex_members c JOIN places p ON p.id=c.parent GROUP BY 1`),
 observations:await rows(`SELECT region,provider,status,count(*)::int n FROM cities.decisions GROUP BY 1,2,3 ORDER BY 1,2,3`),
 contributions:await rows(`SELECT region,provider,count(*)::int new_ids FROM cities.accepted GROUP BY 1,2 ORDER BY 1,2`),
 corroboration:await rows(`SELECT basis,count(*)::int n FROM cities.corroboration GROUP BY 1`),
 unassigned:await rows(`SELECT region,provider,count(*)::int n FROM cities.area_decisions WHERE aid IS NULL GROUP BY 1,2 ORDER BY 1,2`),
 decisions:await rows(`SELECT provider,status,CASE WHEN reason='pass' AND status='requires_verification' THEN 'secondary_screen_hold' ELSE reason END reason,count(*)::int n FROM cities.decisions GROUP BY 1,2,3 ORDER BY 1,2,3`),
 licenses:await rows(`SELECT license,count(*)::int n FROM cities.facts GROUP BY license ORDER BY 1`),
  prior_review:await rows(`SELECT coalesce(d.status,'not_reobserved') outcome,count(*)::int n FROM metro.decisions m LEFT JOIN cities.decisions d ON d.source_key=m.id WHERE m.decision='review' GROUP BY 1 ORDER BY 1`),
 unresolved_prior:await one(`SELECT count(*)::int n FROM metro.decisions m WHERE m.decision='review' AND NOT EXISTS(SELECT FROM cities.decisions d WHERE d.source_key=m.id AND d.status NOT IN ('insufficient_evidence','requires_verification'))`),
 confidence:await rows(`SELECT geography,identity_evidence,brand_evidence,operational_status,count(*)::int n FROM cities.profiles GROUP BY 1,2,3,4 ORDER BY 1,2,3,4`)};
 await save("catalogue",metrics);
 await save("subcategories",await rows(`SELECT f.region,f.category_id,coalesce(o.token,s.token) source_type,count(distinct f.id)::int n FROM cities.profiles f JOIN cities.decisions d ON d.canonical=f.id LEFT JOIN cities.facts o ON d.provider='overture' AND d.source_key=o.source_key LEFT JOIN cities.osm s ON d.provider='osm' AND d.source_key=s.source_key WHERE d.status IN ('eligible_verified','duplicate_observation') GROUP BY 1,2,3 ORDER BY 1,2,3`));
 console.log(JSON.stringify({summary,target,gaps:metrics.coverage,prior:metrics.unresolved_prior}));
} finally {await db.end();}
const probes=await json(dir+"probes.json");
const distribution=a=>{a.sort((x,y)=>x-y);return {n:a.length,p50:a[Math.ceil(a.length*.50)-1],p95:a[Math.ceil(a.length*.95)-1],p99:a[Math.ceil(a.length*.99)-1]}};
const results={rss:probes.rss,concurrentSearchMs:distribution(probes.batches.flat().map(x=>x.ms)),sql:[]};
for(const k of ["nearbyMs","nearbyBytes","deltaMs","deltaBytes","mapMs","mapBytes","meetupMs"])results[k]=distribution(probes.data.map(x=>x[k]));
for(const n of [50000,85000,100000,300000,500000]){
 const scale=await json(dir+"scale-"+n+".json");
 for(const phase of ["scan","indexed"]){
  const {bytes,...queries}=scale[phase];
  results.sql.push({n,phase,bytes:Number(bytes),...Object.fromEntries(Object.entries(queries).map(([k,{p50,p95,p99}])=>[k,[p50,p95,p99].map(x=>Math.round(x*100)/100)]))});
 }
}
await save("measurements",results);
console.log(JSON.stringify({...results,sql:results.sql.slice(-2)}));
