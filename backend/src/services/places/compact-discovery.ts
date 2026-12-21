import { createHash, randomUUID } from "node:crypto";
import { Prisma } from "@prisma/client";
import { z } from "zod";
import { prisma } from "../../config/database.js";
import { normalizedName } from "./import-normalization.js";

const lat=z.number().min(-90).max(90), lng=z.number().min(-180).max(180);
const point=z.tuple([lat,lng]);
const cell=z.tuple([z.number().int().min(0).max(11),z.number().int().min(-18000).max(18000),z.number().int().min(-9000).max(9000)]);
const filters={
 categories:z.array(z.string().regex(/^[a-z_]{1,64}$/)).max(60).optional(),
 governorate:z.uuid().optional(), area:z.guid().optional(),brand:z.guid().optional(),
 groups:z.array(z.string().max(64)).max(20).optional(), vibes:z.array(z.string().max(64)).max(32).optional(),
};
export const compactRequest=z.discriminatedUnion("mode",[
 z.strictObject({mode:z.literal("nearby"),center:point,radius:z.number().int().min(250).max(15000).default(5000),
   limit:z.number().int().min(1).max(5000).default(5000),cursor:z.uuid().optional()}),
 z.strictObject({mode:z.literal("cells"),cells:z.array(cell).min(1).max(12),...filters}),
 z.strictObject({mode:z.literal("search"),text:z.string().trim().max(100),center:point.optional(),
   bounds:z.tuple([lng,lat,lng,lat]).optional(),...filters})
]);
type Input=z.infer<typeof compactRequest>;
type Row={id:string;[key:string]:unknown};
type Page={rows:Row[],limited:boolean};
type Base={scope:string,revision:string,hashes:Map<string,string>,limited:boolean,expires:number};
const bases=new Map<string,Base>();
const cells=new Map<string,{page:Page,expires:number,size:number}>();
const flying=new Map<string,Promise<Page>>();
let bytes=0;
export const compactMetrics={headReads:0,queries:0,hits:0,joins:0};
const digest=(value:unknown)=>createHash("sha256").update(JSON.stringify(value)).digest("hex");
const sql=Prisma.sql;
const columns=sql`p.id,p.name,p.name_ar,p.name_en,p.category_id,p.area_id,br.brand_id,a.governorate_id,g.country_id,
 k.category_group_id,k.map_pin_asset_key,p.latitude::float8,p.longitude::float8,p.operational_status::text,
 ARRAY(SELECT vibe_id FROM place_vibes WHERE place_id=p.id ORDER BY vibe_id) vibes`;
const from=sql`FROM discoverable_places p JOIN areas a ON a.id=p.area_id JOIN governorates g ON g.id=a.governorate_id
 JOIN place_categories k ON k.id=p.category_id LEFT JOIN branches br ON br.place_id=p.id
 WHERE p.operational_status IN ('open','unknown')`;
type CatalogueRead = Pick<Prisma.TransactionClient,"$queryRaw"|"catalog_state">;
async function read(q:Input,box?:number[],db:CatalogueRead=prisma):Promise<Page>{
 const where=[sql`TRUE`];
 const order:Prisma.Sql[]=[];
 if(q.mode!=="nearby"){
   if(q.categories?.length)where.push(sql`p.category_id IN (${Prisma.join(q.categories)})`);
   if(q.groups?.length)where.push(sql`k.category_group_id IN (${Prisma.join(q.groups)})`);
   if(q.vibes?.length)where.push(sql`EXISTS(SELECT FROM place_vibes v WHERE v.place_id=p.id AND v.vibe_id IN (${Prisma.join(q.vibes)}))`);
   if(q.governorate)where.push(sql`a.governorate_id=${q.governorate}::uuid`);
   if(q.area)where.push(sql`p.area_id=${q.area}::uuid`);
   if(q.brand)where.push(sql`br.brand_id=${q.brand}::uuid`);
 }
 if(box)where.push(sql`p.location && ST_MakeEnvelope(${box[0]},${box[1]},${box[2]},${box[3]},4326)`);
 if(q.mode==="search" && q.text){
   const text=normalizedName(q.text);
   if(!text)return {rows:[],limited:false};
   const field=sql`catalog_fold(p.name || ' ' || coalesce(p.name_ar,'') || ' ' || coalesce(p.name_en,''))`;
   where.push(sql`catalog_search_key(p.name || ' ' || coalesce(p.name_ar,'') || ' ' || coalesce(p.name_en,'')) LIKE '%'||catalog_search_key(${text})||'%'`);
   where.push(sql`catalog_fold(${text})<>'' AND ${field} LIKE '%'||catalog_fold(${text})||'%'`);
   order.push(sql`(catalog_fold(p.name)=catalog_fold(${text})) DESC, strpos(${field},catalog_fold(${text}))`);
 }
 if(q.mode!=="cells" && q.center){
   const pt=sql`ST_SetSRID(ST_MakePoint(${q.center[1]},${q.center[0]}),4326)`;
   // The GiST box covers the full radius at Egyptian latitudes. A second spatial
   // selectivity estimate made the planner repeatedly scan every suppression.
   if(q.mode==="nearby")where.push(sql`p.location && ST_Expand(${pt},${q.radius/80000})
     AND ST_Distance(p.location::geography,${pt}::geography)<=${q.radius}`);
   order.push(sql`ST_Distance(p.location::geography,${pt}::geography)`);
 }
 order.push(sql`p.id`);
 const limit=q.mode==="nearby"?q.limit:160;
 compactMetrics.queries++;
 const rows=await db.$queryRaw<Row[]>(sql`SELECT ${columns} ${from} AND ${Prisma.join(where," AND ")}
 ORDER BY ${Prisma.join(order)} LIMIT ${limit+1}`);
 return {limited:rows.length>limit,rows:rows.slice(0,limit)};
}

async function cached(q:Extract<Input,{mode:"cells"}>,c:z.infer<typeof cell>,revision:string,db:CatalogueRead){
 const [level,x,y]=c, step=.01*2**level;
 if(x*step>37 || (x+1)*step<24 || y*step>33 || (y+1)*step<21)return {limited:false,rows:[]};
 const load=()=>read(q,[x*step,y*step,(x+1)*step,(y+1)*step],db);
 if(db!==prisma)return load();
 return sharedPage(revision+digest({...q,cells:c}),60000,load);
}

// Public results share one byte budget. Never cache a transaction's private view.
async function sharedPage(key:string,ttl:number,load:()=>Promise<Page>){
 const entry=cells.get(key);
 if(entry && entry.expires>Date.now()){compactMetrics.hits++;return entry.page;}
 if(entry){bytes-=entry.size;cells.delete(key);}
 const existing=flying.get(key);
 if(existing){compactMetrics.joins++;return existing;}
 const task=load().then(page=>{
   const size=2*Buffer.byteLength(JSON.stringify(page))+512;
   cells.set(key,{page,expires:Date.now()+ttl,size});bytes+=size;
   while(bytes>16000000 || cells.size>512){
     const [old,value]=cells.entries().next().value!;
     bytes-=value.size;cells.delete(old);
   }
   return page;
 }).finally(()=>flying.delete(key));
 flying.set(key,task);return task;
}

async function head(db:CatalogueRead=prisma){
 compactMetrics.headReads++;
 const state=await db.catalog_state.findUniqueOrThrow({where:{catalog_key:"places"}});
 return state.generation_id+":"+state.revision;
}
export async function compactDiscovery(q:Input, db:CatalogueRead=prisma){
 const revision=await head(db);
 if(q.mode==="cells"){
   const pages=[];
   for(const c of q.cells)pages.push(await cached(q,c,revision,db));
   return {revision,pages};
 }
 if(q.mode==="search"){
   const load=()=>read(q,q.text ? undefined : q.bounds,db);
   // The viewport is deliberately ignored for nonempty nationwide queries.
   const page=q.text && db===prisma
     ? await sharedPage(revision+digest({...q,bounds:undefined}),30000,load)
     : await load();
   return {revision,...page};
 }
 // Store only an opaque scope digest and ID fingerprints. Eviction forces a bounded reset.
 const scope=digest({...q,cursor:undefined});
 const prior=q.cursor && bases.get(q.cursor);
 const base=prior && prior.scope===scope && prior.expires>Date.now()?prior:null;
 if(base?.revision===revision)return {revision,cursor:q.cursor,reset:false,rows:[],removed:[],limited:base.limited};
 const page=await read(q,undefined,db);
 if(await head(db)!==revision)throw Error("Catalogue changed during snapshot");
 const hashes=new Map(page.rows.map(row=>[row.id,digest(row)]));
 const cursor=randomUUID();
 bases.set(cursor,{scope,revision,hashes,limited:page.limited,expires:Date.now()+86400000});
 while(bases.size>32)bases.delete(bases.keys().next().value!);
 return {revision,cursor,reset:!base,limited:page.limited,
   rows:page.rows.filter(row=>base?.hashes.get(row.id)!==hashes.get(row.id)),
   removed:base?[...base.hashes.keys()].filter(id=>!hashes.has(id)):[]};
}

const personalBases=new Map<string,Base>();
export async function personalDiscovery(uid:string,cursor?:string, db:Pick<Prisma.TransactionClient,"$queryRaw">=prisma){
 // Keep reasons independent. The bounded projection never deletes the owning records.
 const rows=await db.$queryRaw<Row[]>(sql`WITH reasons AS (
 SELECT o.selected_place_id id,o.scheduled_at stamp,o.status='past' outing,
 o.status='past' AND coalesce(r.verification_method IN ('gps','approved_manual'),false) visited,
 o.status='confirmed' upcoming,false saved,false referenced
 FROM outing_participants op JOIN outings o ON o.id=op.outing_id
 LEFT JOIN outing_arrivals r ON r.outing_id=o.id AND r.user_id=op.user_id
 WHERE op.user_id=${uid} AND op.status='accepted' AND o.status IN ('past','confirmed') AND o.selected_place_id IS NOT NULL
 UNION ALL SELECT place_id,saved_at,false,false,false,true,false FROM saved_places WHERE user_id=${uid}
 UNION ALL SELECT place_id,updated_at,false,false,false,false,true FROM saved_locations WHERE user_id=${uid} AND place_id IS NOT NULL
 UNION ALL SELECT place_id,updated_at,false,false,false,false,true FROM place_reviews WHERE user_id=${uid}
 ), history AS (
 SELECT id,max(stamp) latest,bool_or(outing) outing,bool_or(visited) visited,bool_or(upcoming) upcoming,
 bool_or(saved) saved,bool_or(referenced) referenced FROM reasons GROUP BY id
 ORDER BY upcoming DESC,saved DESC,latest DESC,id LIMIT 1001)
 SELECT h.id,h.outing,h.visited,h.upcoming,h.saved,h.referenced,p.name,p.name_ar,p.name_en,p.category_id,p.area_id,br.brand_id,a.governorate_id,g.country_id,
 p.latitude::float8,p.longitude::float8,p.id IS NOT NULL available,
 k.category_group_id,k.map_pin_asset_key,ARRAY(SELECT vibe_id FROM place_vibes WHERE place_id=p.id ORDER BY vibe_id) vibes
 FROM history h LEFT JOIN discoverable_places p ON p.id=h.id AND p.operational_status IN ('open','unknown')
 LEFT JOIN branches br ON br.place_id=p.id
 LEFT JOIN areas a ON a.id=p.area_id LEFT JOIN governorates g ON g.id=a.governorate_id LEFT JOIN place_categories k ON k.id=p.category_id ORDER BY h.upcoming DESC,h.saved DESC,h.latest DESC,h.id`);
 const scope=digest(uid);
 const previous=cursor&&personalBases.get(cursor);
 const base=previous && previous.scope===scope && previous.expires>Date.now()?previous:null;
 const next=randomUUID(),limited=rows.length>1000;
 const slice=rows.slice(0,1000),hashes=new Map(slice.map(r=>[r.id,digest(r)]));
 personalBases.set(next,{scope,hashes,revision:next,limited,expires:Date.now()+86400000});
 while(personalBases.size>64)personalBases.delete(personalBases.keys().next().value!);
 return {cursor:next,reset:!base,limited,rows:slice.filter(r=>base?.hashes.get(r.id)!==hashes.get(r.id)),
   removed:base?[...base.hashes.keys()].filter(id=>!hashes.has(id)):[]};
}
