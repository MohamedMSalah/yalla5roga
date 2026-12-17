import pg from "pg";
import {writeFile,readFile} from "node:fs/promises";
import assert from "node:assert/strict";
const dir="../docs/audit/egypt27/";
const db=new pg.Client({host:"127.0.0.1",port:15469,database:"yalla_test_egypt27_final",user:"fixture",ssl:false});
const rows=async sql=>(await db.query(sql)).rows;
const counts=async (table,fields)=>rows("SELECT "+fields+",count(*)::int n FROM "+table+" GROUP BY "+fields+" ORDER BY "+fields);
const result={};
await db.connect();
try {
 await db.query("BEGIN READ ONLY; SET LOCAL search_path=egypt27,public");
 assert((await rows("SELECT current_database()='yalla_test_egypt27_final' AND inet_server_port()=15469 AND host(inet_server_addr())='127.0.0.1' AS ok"))[0].ok);
 result.coverage=await rows(`WITH observations AS (
 SELECT region,count(*) imported,count(*) filter(where verdict='eligible') eligible,count(*) filter(where verdict='review') pending,
 count(*) filter(where verdict='excluded') excluded,count(added_id) added FROM decisions GROUP BY region
 ), canonical AS (
 SELECT a.governorate_id,count(p.id) total,count(dp.id) visible,count(distinct p.brand_id) brands,count(p.brand_id) branches,
 count(distinct dp.category_id) categories,count(distinct a.id) areas
 FROM areas a LEFT JOIN places p ON p.area_id=a.id LEFT JOIN discoverable_places dp ON dp.id=p.id GROUP BY a.governorate_id)
 SELECT g.name_en governorate,g.administrative_code code,o.imported,o.eligible,o.excluded,o.pending,o.added,c.total,c.visible,c.brands,c.branches,c.categories,c.areas,
 CASE WHEN c.visible>0 THEN 'Partial' ELSE 'Held' END coverage
 FROM governorates g JOIN observations o ON o.region=g.administrative_code JOIN canonical c ON c.governorate_id=g.id ORDER BY g.name_en`);
 assert.equal(result.coverage.length,27);
 result.unassigned=await counts("decisions WHERE region IS NULL","provider,verdict");
 result.sources=await rows(`SELECT d.provider,coalesce(d.datasets,'OSM') datasets,coalesce(d.licenses,'ODbL-1.0') licenses,d.release_id,
 count(*) imported,count(*) filter(where d.verdict='eligible') eligible,count(*) filter(where d.verdict='review') pending,
 count(*) filter(where d.verdict='excluded') excluded,count(d.existing_id) existing,count(d.added_id) added,count(*) filter(where outcome='matched') matched
 FROM decisions d GROUP BY 1,2,3,4 ORDER BY 1,2`);
 result.replay=await counts("decisions","original,verdict,outcome");
 result.exclusions=await counts("decisions WHERE original IN ('review','excluded')","original,reason,verdict");
 result.samples=await counts("samples","region,reason,token");
 result.categories=await rows(`SELECT k.id,k.name_en,k.name_ar,count(p.id) canonical,count(d.id) discoverable,count(s.added_id) added FROM place_categories k LEFT JOIN places p ON p.category_id=k.id LEFT JOIN discoverable_places d ON p.id=d.id LEFT JOIN published s ON s.added_id=p.id GROUP BY 1,2,3 ORDER BY 1`);
 result.brands=await rows(`SELECT b.name,b.verification_status,count(p.id) branches,count(nb.added_id) added,count(dp.id) visible,
 count(*) filter(where r.assessment='needs_branch_evidence') unresolved FROM brands b LEFT JOIN places p ON p.brand_id=b.id LEFT JOIN brand_review r ON r.place_id=p.id LEFT JOIN new_branches nb ON nb.added_id=p.id LEFT JOIN discoverable_places dp ON dp.id=p.id GROUP BY b.id ORDER BY b.name,b.id`);
 result.branchAudit=await counts("brand_review","verification_status,basis,assessment");
 result.confidence=await counts("decisions","verdict,case when confidence is null then 'no source score' when confidence<0.5 then 'below .5' when confidence<0.75 then '.5 to .75' else '.75+' end");
 result.totals=(await rows(`SELECT (SELECT count(*) FROM places) canonical,(SELECT count(*) FROM discoverable_places) visible,
 (SELECT count(*) FROM decisions) observations,(SELECT count(*) FROM decisions WHERE verdict='eligible') eligible,
 (SELECT count(*) FROM decisions WHERE verdict='review') pending,(SELECT count(*) FROM decisions WHERE verdict='excluded') excluded,
 (SELECT count(*) FROM decisions WHERE original IN ('excluded','review') AND verdict='eligible') recovered,
 (SELECT count(*) FROM published WHERE original IN ('excluded','review')) recovered_places,
 (SELECT count(*) FROM published WHERE original='new') new_source,
 (SELECT count(*) FROM safety_holds) safety_holds,(SELECT count(*) FROM links) matched,
 (SELECT count(*) FROM pairs WHERE old_a IS NOT NULL AND old_b IS NOT NULL) existing_pairs,
 (SELECT count(*) FROM corroboration) low_confidence_pairs,(SELECT count(*) FROM city_evidence) areas_with_city,
 (SELECT count(*) FROM places WHERE brand_id IS NOT NULL) branches,(SELECT count(*) FROM new_branches n JOIN places p ON p.id=n.added_id AND p.brand_id=n.brand_id) added_branches,(SELECT count(distinct added_id) FROM branch_conflicts) branch_holds,
 (SELECT count(*) FROM areas) areas,(SELECT count(*) FROM decisions WHERE token='highway=residential' AND verdict<>'excluded') road_leaks,
 (SELECT count(*) FROM decisions WHERE outcome='potential_duplication') duplicate_review,
 (SELECT count(*) FROM decisions WHERE outcome='geographic_uncertainty') geographic_holds,
 (SELECT count(*) FROM published WHERE brand IS NOT NULL AND added_id NOT IN (SELECT added_id FROM new_branches)) unlinked_source_brand,
 (SELECT count(*) FROM place_sources) source_links,
 (SELECT md5(string_agg(id::text,',' ORDER BY id)) FROM places) identity_hash`))[0];
 assert.equal(+result.totals.road_leaks,0);
 assert.equal(+result.totals.observations,625581);
 assert.equal(+result.totals.source_links,+result.totals.canonical + +result.totals.matched);
 result.plans={};
 const from=" FROM discoverable_places p WHERE p.operational_status IN ('open','unknown') AND ";
 const pt="ST_SetSRID(ST_Point(31.236,30.044),4326)";
 for (const [k,sql] of Object.entries({
  nearby:"SELECT p.id"+from+"p.location && ST_Expand("+pt+",.0625) AND ST_Distance(p.location::geography,"+pt+"::geography)<=5000 ORDER BY ST_Distance(p.location::geography,"+pt+"::geography),p.id LIMIT 5001",
  map:"SELECT p.id"+from+"p.location && ST_MakeEnvelope(31.22,30.04,31.24,30.06,4326) ORDER BY p.id LIMIT 161",
  search:"SELECT p.id"+from+"catalog_search_key(p.name||' '||coalesce(p.name_ar,'')||' '||coalesce(p.name_en,'')) LIKE '%'||catalog_search_key('coffee')||'%' ORDER BY p.id LIMIT 161"
 })) result.plans[k]=(await rows("EXPLAIN (ANALYZE,BUFFERS,FORMAT JSON) "+sql))[0]["QUERY PLAN"][0];
 await db.query("COMMIT");
}finally{await db.end()}
const md=data=>[Object.keys(data[0]),Object.keys(data[0]).map(()=> "---"),...data.map(Object.values)].map(a=>"| "+a.join(" | ")+" |").join("\n");
const scale=[];
for(const n of [10000,50000,100000,300000,500000,1000000]){
 const run=JSON.parse(await readFile(dir+"scale-"+n+".json","utf8"));
 for(const k of ['nearby','search','bbox','sync','meetup']){
  const t=run.indexed[k];
  scale.push({n,query:k,scanMedian:run.scan[k].p50.toFixed(2),p50:t.p50.toFixed(2),p95:t.p95.toFixed(2),p99:t.p99.toFixed(2),sqlMs:t.explain["Execution Time"],indexedBytes:run.indexed.bytes});
 }
}
await writeFile(dir+"audit.json",JSON.stringify(result,null,2)+"\n");
await writeFile(dir+"results.md",["# Isolated Egypt replay","## Governorates","The observation columns use source scope. Canonical counts use verified area parents. Partial means there are discoverable records, with no claim of completeness. Unassigned observations are in audit.json.",md(result.coverage),"## Totals",md(Object.entries(result.totals).map(([metric,value])=>({metric,value}))),"## Provider contribution",md(result.sources),"## Decisions",md(result.replay),"## Categories",md(result.categories),"## Branch evidence",md(result.branchAudit),"## Brands",md(result.brands),"## Synthetic SQL benchmarks","Milliseconds on loopback. Twenty samples per phase following EXPLAIN ANALYZE. p99 is the sample maximum. Indexed bytes include the temporary table and all three indexes.",md(scale)].join("\n\n")+"\n");
console.log(result.totals);
