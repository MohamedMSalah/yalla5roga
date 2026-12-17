// Emit aggregate evidence only. Contacts, free-text names, venue coordinates and review IDs stay private.
import pg from 'pg';
import assert from 'node:assert/strict';
import {writeFile} from 'node:fs/promises';
const db=new pg.Client({host:"127.0.0.1",user:"fixture",port:15469,database:"yalla_test_egypt27_review",ssl:false});
const dir="../docs/audit/egypt27/review/";
await db.connect();
const rows=async q=>(await db.query(q)).rows;
const data={};
try {
 await db.query("BEGIN READ ONLY; SET LOCAL search_path=review27,egypt27,public");
 assert((await rows("SELECT current_database()='yalla_test_egypt27_review' AND host(inet_server_addr())='127.0.0.1' AND inet_server_port()=15469 AS ok"))[0].ok);
 const sums=async (table,fields)=>rows("SELECT "+fields+",count(*)::int AS n FROM "+table+" GROUP BY "+fields+" ORDER BY "+fields);
 data.totals=(await rows(`SELECT count(*) canonical,count(brand_id) branches,md5(string_agg(id::text,',' ORDER BY id)) identity_hash,
 (SELECT count(*) FROM discoverable_places) visible,(SELECT count(*) FROM discoverable_places WHERE brand_id IS NOT NULL) visible_branches,
 (SELECT count(*) FROM place_sources) source_links,(SELECT count(*) FROM areas) areas,(SELECT count(*) FROM used_areas) added_areas,
 (SELECT count(*) FROM city_links) areas_with_city_evidence,(SELECT count(*) FROM final_holds) held_after_review,
 (SELECT count(*) FROM released WHERE new_place IS NOT NULL) created,
 (SELECT count(*) FROM final_review WHERE final_disposition='created') added_visible,
 (SELECT count(*) FROM final_review WHERE final_disposition='matched') matched,
 (SELECT count(*) FROM final_review WHERE final_disposition='matched' AND target IN (SELECT id FROM baseline)) matched_old,
 (SELECT count(*) FROM final_review WHERE verdict='review' AND final_state='review') pending_classification,
 (SELECT count(*) FROM branch_findings WHERE original_basis='needs_branch_evidence' AND finding='domain_and_group') domain_supported
 FROM places`))[0];
 data.queues=await rows(`SELECT CASE WHEN verdict='review' THEN 'pending' ELSE outcome END queue,count(*)::int input,
 count(*) FILTER(WHERE final_disposition='created')::int added_visible,count(*) FILTER(WHERE final_disposition='matched')::int matched,
 count(*) FILTER(WHERE final_state='excluded')::int excluded,count(*) FILTER(WHERE final_state='review')::int pending
 FROM final_review GROUP BY 1 ORDER BY 1`);
 data.regions=await rows(`WITH queue AS (
 SELECT region,count(*) FILTER(WHERE verdict='review') initial_pending,
 count(*) FILTER(WHERE verdict='review' AND final_state='review') still_pending,
 count(*) FILTER(WHERE final_state='excluded') excluded,
 count(*) FILTER(WHERE outcome='geographic_uncertainty') geo_input,
 count(*) FILTER(WHERE outcome='geographic_uncertainty' AND geo='core') geo_supported,
 count(*) FILTER(WHERE outcome='potential_duplication') duplicate_input,
 count(*) FILTER(WHERE outcome='potential_duplication' AND final_state='eligible') duplicate_resolved,
 count(*) FILTER(WHERE final_disposition='matched') matched,
 count(*) FILTER(WHERE final_disposition='created') added_visible
 FROM final_review GROUP BY region), summaries AS (
 SELECT g.name_en governorate,g.administrative_code code,count(p.id) canonical,
 count(p.id) FILTER(WHERE b.visible) previous_visible,count(d.id) visible,
 count(d.brand_id) visible_branches,count(distinct d.category_id) categories
 FROM governorates g JOIN areas a ON g.id=a.governorate_id LEFT JOIN places p ON a.id=p.area_id
 LEFT JOIN baseline b ON b.id=p.id LEFT JOIN discoverable_places d ON d.id=p.id GROUP BY g.id)
 SELECT s.governorate,q.* ,s.previous_visible,s.visible,s.canonical,s.visible_branches,s.categories
 FROM queue q LEFT JOIN summaries s ON q.region=s.code ORDER BY 1`);
 data.byReason=await sums("final_review","verdict,outcome,final_disposition");
 data.pending=await sums("final_review WHERE verdict='review'","basis,assessment,final_state");
 data.spatial=await sums("final_review WHERE outcome='geographic_uncertainty'","geo,final_state");
 data.origins=await sums("final_review","provider,final_state,final_disposition");
 data.sources=await rows(`SELECT provider,coalesce(datasets,'OpenStreetMap') source,coalesce(licenses,'ODbL-1.0') licenses,release_id,
 count(r.new_place) added,count(v.id) added_visible,count(r.target) matched
 FROM released r LEFT JOIN discoverable_places v ON v.id=r.new_place GROUP BY 1,2,3,4 ORDER BY 1,2`);
 data.branchEvidence=await sums("branch_findings","original_basis,finding");
 data.newBranchEvidence=await sums("proposed_branches","evidence");
 data.brands=await rows(`SELECT b.name,b.verification_status,count(p.id) attached,count(p.id) FILTER(WHERE old.id IS NULL) new_links,
 count(d.id) visible,count(*) FILTER(WHERE f.finding IN ('insufficient_evidence','ambiguous_brand_id','nearby_peer_review')) review_existing
 FROM brands b LEFT JOIN places p ON p.brand_id=b.id LEFT JOIN baseline old ON old.id=p.id
 LEFT JOIN branch_findings f ON f.id=p.id LEFT JOIN discoverable_places d ON d.id=p.id GROUP BY b.id ORDER BY 1,2,b.id`);
 data.categories=await rows(`SELECT c.id,c.name_ar,c.name_en,count(p.id) total,count(d.id) visible,count(d.id) FILTER(WHERE r.new_place IS NOT NULL) added_visible
 FROM place_categories c LEFT JOIN places p ON c.id=p.category_id LEFT JOIN discoverable_places d ON d.id=p.id
 LEFT JOIN released r ON r.new_place=p.id GROUP BY c.id ORDER BY 1`);
 data.geometries=await sums("used_areas","provider,locality");
 data.control=(await rows(`SELECT
 (SELECT count(*) FROM baseline b LEFT JOIN places p ON b.id=p.id LEFT JOIN discoverable_places v ON v.id=p.id
   WHERE p.id IS NULL OR b.brand_id IS DISTINCT FROM p.brand_id OR b.visible<>(v.id IS NOT NULL) OR p.name<>b.name
   OR p.address IS DISTINCT FROM b.address OR NOT ST_Equals(p.location,b.location) OR p.area_id<>b.area_id OR p.category_id<>b.category_id) changed_originals,
 (SELECT count(*) FROM released r LEFT JOIN place_sources s ON s.source_id=r.sid AND s.object_type=split_part(r.id,':',1) AND s.external_id=split_part(r.id,':',2)
 WHERE s.place_id IS DISTINCT FROM coalesce(r.target,r.new_place)) bad_source_links,
 (SELECT count(*) FROM released r JOIN discoverable_places p ON p.id=r.new_place JOIN areas a ON p.area_id=a.id
 JOIN governorates g ON g.id=a.governorate_id JOIN comparison b ON b.iso=g.administrative_code
 WHERE NOT ST_Contains(a.boundary,p.location) OR NOT ST_Contains(g.boundary,p.location) OR NOT ST_Contains(b.geom,p.location)
 OR r.tags?'highway' OR r.tags->>'access' IN ('private','no') OR r.region<>g.administrative_code) invalid_new,
 (SELECT count(*) FROM final_holds h JOIN discoverable_places d ON h.new_place=d.id) leaked_holds,
 (SELECT count(*) FROM users) accounts`))[0];
 assert(Object.values(data.control).every(v=>Number(v)===0));
 assert.equal(data.queues.reduce((n,r)=>n+r.input,0),82073);
 for(const q of data.queues)assert.equal(q.added_visible+q.matched+q.excluded+q.pending,q.input);
 const regions=data.regions.filter(r=>r.region);
 assert.equal(regions.length,27);
 assert(regions.every(r=>Number(r.previous_visible)+Number(r.added_visible)===Number(r.visible)&&Number(r.added_visible)>0));
 assert.equal(data.brands.length,98);
 assert.equal(Number(data.totals.canonical),20180+Number(data.totals.created));
 assert.equal(Number(data.totals.source_links),20198+Number(data.totals.created)+Number(data.totals.matched));
 assert.equal(Number(data.totals.visible),19408+Number(data.totals.added_visible));
 await db.query("COMMIT");
}finally{await db.end()}
const table=arr=>[Object.keys(arr[0]),Object.keys(arr[0]).map(()=>"---"),...arr.map(row=>Object.values(row).map(v=>String(v??"Unassigned").replaceAll("|","/")))].map(row=>"| "+row.join(" | ")+" |").join("\n");
const sections=["# Isolated follow-up results","All numbers refer to the review clone. The geographic and duplicate queues concern records previously classified as eligible. The unassigned observation remains outside a verified parent.",
 "## Queues",table(data.queues),"## Governorates",table(data.regions),"## Geographic decisions",table(data.spatial),"## Publication sources",table(data.sources),
 "## Previous branch evidence",table(data.branchEvidence),"## Brands",table(data.brands),"## Categories",table(data.categories),"## Review outcomes",table(data.byReason)];
await writeFile(dir+"results.md",sections.join("\n\n")+"\n");
await writeFile(dir+"audit.json",JSON.stringify(data,null,2)+"\n");
console.log(data.totals,data.control);
