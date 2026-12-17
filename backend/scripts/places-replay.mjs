// Offline replay of the pinned December cohort. No database credentials.
import { createInterface } from "node:readline";
import { createReadStream } from "node:fs";
import { mkdir, readFile, writeFile, open } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { sha256 } from "../src/services/places/source-artifact.ts";
import { normalizeSource, RecordRejected } from "../src/services/places/import-normalization.ts";
import { validatedObservation, providerPolicyIssue } from "../src/services/places/import-store.ts";
import { classifyOverture } from "../src/services/places/overture-taxonomy.ts";
import { classify } from "../src/services/places/taxonomy.ts";

const root=".places-data", pilot=root+"/national-pilot", audit=root+"/audit-eg-7oYzFz", out=pilot+"/compact";
await mkdir(out,{recursive:true});
const lines=file=>createInterface({input:createReadStream(file),crlfDelay:Infinity});
const json=async file=>JSON.parse(await readFile(file,"utf8"));
const save=(file,data)=>writeFile(file,JSON.stringify(data,null,2));
const reconciled=new Map();
for await(const line of lines(audit+"/reconciliation.ndjson")){
 const r=JSON.parse(line);
 reconciled.set(r.source+":"+r.type+":"+r.id,r.reason);
}
const reports=await json(audit+"/report.json");
const rules=await Promise.all(["scripts/places-replay.mjs",audit+"/reconciliation.ndjson",
 ...["import-store","taxonomy","overture-taxonomy","import-normalization","osm","data-licenses"].map(x=>"src/services/places/"+x+".ts")].map(p=>sha256(p)));
for (const [label,path] of Object.entries({
 osm:pilot+"/sources/osm-v3-ba2599db0964.manifest.json",
 overture:root+"/overture-v3-ba2599db0964.manifest.json",
 supplement:pilot+"/supplement/osm-v3-ba2599db0964-3f1f286f51f7c48ecb980077.review.json",
 historical:root+"/osm-v3-ba2599db0964.manifest.json"
})){
 const m=await json(path),source=m.source,osm=source==="osm";
 const raw=resolve(dirname(path),m.path),geo=resolve(dirname(path),m.boundary_path);
 if(await sha256(raw)!==m.sha256 || await sha256(geo)!==m.boundary_sha256 ||
  (["osm","overture"].includes(label)&&reports.find(r=>r.source===source)?.sha256!==m.sha256)) throw Error("Changed cohort");
 const boundary=await json(geo);
 const key=[...rules,await sha256(path)], file=out+"/"+label+".ndjson",checkpoint=file+".json";
 const prior=await json(checkpoint).catch(()=>null);
 if(prior && JSON.stringify(prior.key)===JSON.stringify(key) && prior.hash===await sha256(file)
    && prior.selection===await sha256(file+".selection.json")){console.log(label,"verified",prior.count);continue;}
 const ids=[],counts={},stream=await open(file,"w"); let batch="",count=0;
 try{
 for await(const line of lines(raw)){
  const e=JSON.parse(line),r=e.record,id=(r.type??"place")+":"+r.id;
  const previous=reconciled.get(source+":"+id);
  const category=osm?classify(r.tags??{}):classifyOverture(r.basic_category,r.taxonomy??{}).primary;
  const token=osm?["amenity","shop","leisure","tourism","sport","historic","natural","highway","building","place"].map(k=>r.tags?.[k]?k+"="+r.tags[k]:null).find(Boolean):r.taxonomy?.primary??r.basic_category;
  let reason=providerPolicyIssue(source,r,[]),decision="review";
  if(!reason && !category){
    const name=osm?r.tags?.name:r.names?.primary;
    reason=(!token || /^(shopping|arts_and_entertainment|food_and_drink|sports_and_recreation)$/.test(token) ||
      (!token.startsWith("highway=") && /مطعم|متحف|نادي|كافيه|restaurant|café|museum|cinema/i.test(name??"")))?"activity_unknown":"outside_taxonomy";
  }
  if(!reason)try{
    const p=validatedObservation(normalizeSource(source,e,boundary,0.7,true)).place;
    if(p.status!=="active")reason=p.status;
    else if(!osm && r.sources.some(s=>/openstreetmap|^osm$/i.test(s.dataset)))reason="upstream_identity";
    else {
      reason=!osm && (r.confidence??0)<0.7?"supported_contact_address":"mapped";
      decision="eligible";
      if(previous==="new_candidate" && label===source)ids.push(id);
    }
  }catch(err){if(!(err instanceof RecordRejected))throw err;reason=err.code;}
  if(["outside_taxonomy","irrelevant_activity","private_access","prohibited_primary_source","permanently_closed"].includes(reason))decision="excluded";
  counts[reason]=(counts[reason]??0)+1;
  batch+=JSON.stringify({line:++count,id,region:e.region,token,category,decision,reason,previous:label==="historical"?undefined:previous})+"\n";
  if(count%2000===0){await stream.writeFile(batch);batch="";}
 }
 await stream.writeFile(batch);
 }finally{await stream.close();}
 if(count!==Object.values(m.records).reduce((a,b)=>a+b,0))throw Error("incomplete");
 await save(file+".selection.json",{source,sha256:m.sha256,boundary:m.boundary_sha256,ids});
 const selection=await sha256(file+".selection.json");
 await save(checkpoint,{key,hash:await sha256(file),selection,count,counts,release:m.release,sha256:m.sha256});
 console.log(label,count,counts,ids.length,selection);
}
