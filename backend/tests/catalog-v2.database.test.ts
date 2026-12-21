import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { createHash, randomInt, randomUUID } from "node:crypto";
import { mkdtemp, rmdir, unlink, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import sharp from "sharp";
import { z } from "zod";
import { prisma } from "../src/config/database.js";
import { synchronizePlaces } from "../src/services/places/places-sync.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const record = z.record(z.string(), z.unknown());
const readRecords = z.array(record);
const uuid = z.uuid();
const makeUid = (prefix: string) => `v2-catalog-${prefix}-${randomUUID()}`;
const makePhone = (prefix: string) => `+201${prefix}${randomInt(10000000,99999999)}`;
const hash = (data: string) => createHash("sha256").update(data).digest("hex");

test("V2 catalog, reviews, curator media and import use the served API and isolated storage", {
  skip: !isolatedDatabase || URL.parse(process.env.YALLA_TEST_DATABASE_URL ?? "")?.pathname !== "/yalla_test_v2_catalog",
  timeout: 90_000,
}, async t => {
  // The fixture deliberately paginates one record at a time.
  process.env.RATE_DISCOVERY_BURST = "300";
  const [target] = await prisma.$queryRaw<{db:string}[]>`SELECT current_database() AS db`;
  assert.equal(target?.db,"yalla_test_v2_catalog");
  const country = await prisma.countries.findUniqueOrThrow({where:{iso2:"EG"}});
  const reviewer = makeUid("author"), moderator = makeUid("moderator"), viewer = makeUid("viewer");
  const firebase = initializeApp({projectId:"demo-yalla-catalog"});
  const auth = getAuth(firebase);
  const users = new Map([["reviewer", reviewer],["moderator",moderator],["viewer",viewer]]);
  t.mock.method(auth,"verifyIdToken",async (token:string) => {
    const uid = users.get(token);
    if (!uid) throw new Error("Unknown synthetic bearer token");
    return {uid,exp:Math.floor(Date.now()/1000)+120,firebase:{sign_in_provider:"custom"}};
  });
  process.env.PLACES_CURATOR_UIDS=moderator;
  process.env.PLACE_REVIEW_MODERATOR_UIDS=moderator;
  const {default: app} = await import("../src/app.js");

  const id = randomUUID();
  const gov = randomUUID();
  const area = randomUUID();
  const sourceIdentity = randomUUID();
  const providerId = randomUUID();
  const ambiguousId = randomUUID();
  const release = `2026-11-18.${randomInt(1000, 9999)}`;
  const name = `Fixture Cafe ${id.slice(0,8)}`;
  const areaName = `Catalog fixture district ${id.slice(0,8)}`;
  const areaNormal = areaName.toLowerCase();
  const brandName = `Fixture Brand ${id.slice(0,8)}`;
  const directory = await mkdtemp(join(tmpdir(),"yalla-v2-catalog-"));
  const artifactPath = join(directory,"fixture.ndjson"), boundaryPath = join(directory,"boundary.json"),
    manifestPath = join(directory,"manifest.json");
  try {
    await prisma.users.createMany({data:[
      {id:reviewer,name:"Synthetic reviewer",phone:makePhone("0")},
      {id:moderator,name:"Synthetic moderator",phone:makePhone("1")},
      {id:viewer,name:"Synthetic viewer",phone:makePhone("2")},
    ]});
    const existingCairo = await prisma.governorates.findFirst({where:{country_id:country.id,administrative_code:"EG-C"}});
    const governorateId = existingCairo?.id ?? gov;
    if (!existingCairo) await prisma.$executeRaw`
      INSERT INTO governorates (id,country_id,name_en,name_ar,normalized_name,administrative_code,timezone,status,boundary)
      VALUES (${governorateId}::uuid,${country.id}::uuid,'Fixture Cairo','Cairo',${`fixture cairo ${id.slice(0,8)}`},
        'EG-C','Africa/Cairo','verified',ST_Multi(ST_MakeEnvelope(31.28,30.00,31.32,30.04,4326)))`;
    await prisma.$executeRaw`INSERT INTO areas (id,governorate_id,name_en,name_ar,normalized_name,area_type,status,boundary)
      VALUES (${area}::uuid,${governorateId}::uuid,${areaName},${areaName},${areaNormal},'district','verified',
        ST_Multi(ST_MakeEnvelope(31.29,30.01,31.31,30.03,4326)))`;

    await withApi(app,async base => {
      const specResponse = await fetch(base+"/api-docs/openapi.json");
      assert.equal(specResponse.status,200);
      const spec: OpenApi = await specResponse.json();
      async function call(method: string, path: string, template: string, status: number,
        token?: string, data?: unknown) {
        const response=await fetch(base+path,{method,headers:{
          ...(token ? {Authorization:`Bearer ${token}`} : {}),
          ...(data !== undefined ? {"Content-Type":"application/json"} : {}),
        }, ...(data !== undefined ? {body:JSON.stringify(data)} : {})});
        const result: unknown=await response.json();
        assert.equal(response.status,status,`${method} ${path} ${JSON.stringify(result).slice(0,350)}`);
        const operation=spec.paths[template]?.[method.toLowerCase()];
        assert.ok(operation,`Swagger documents ${method} ${template}`);
        responseAssertion(spec,operation,status,response.headers.get("content-type")?.split(";")[0] ?? "",result);
        return record.parse(result).data;
      }
      const places="/api/places";
      const placeTemplate=places+"/{id}";
      const reviewTemplate=places+"/{placeId}";
      await call("POST",places,places,401,undefined,{name});
      await call("POST",places,places,403,"reviewer",{name});
      const brand = await prisma.brands.create({data:{
        name:brandName, normalized_name:brandName.toLowerCase(), identity_key:"fixture:"+id,
        verification_status:"verified", brand_markets_via_brand_id:{create:{country_id:country.id}},
        brand_aliases_via_brand_id:{create:{locale:"en",name:brandName,normalized_name:brandName.toLowerCase()}},
      }});
      const created=record.parse(await call("POST",places,places,201,"moderator",{
        name,latitude:30.02,longitude:31.3,area_id:area,category_id:"cafes",source_id:sourceIdentity,
        brand_id:brand.id,price_level:"budget",price_min:20,price_max:40,
      }));
      const placeId=uuid.parse(created.id);
      const place=places+"/"+placeId;
      assert.equal(created.area_id,area);
      assert.equal(created.price_min,"20.00");
      assert.equal((await prisma.place_sources.findUnique({where:{
        source_id_object_type_external_id:{source_id:"manual",object_type:"place",external_id:sourceIdentity},
      }}))?.place_id,placeId);
      const patched=record.parse(await call("PATCH",place,placeTemplate,200,"moderator",{description:"Fixture metadata"}));
      assert.equal(patched.description,"Fixture metadata");
      const listing=readRecords.parse(await call("GET",places+"?search="+encodeURIComponent(name),places,200));
      assert.equal(listing[0]?.id,placeId);
      await call("GET",places+"?sort=top_rated&limit=2",places,200);
      await call("GET",places+"/nearby?lat=30.02&lng=31.3&radiusKm=5",places+"/nearby",200);
      const detail=record.parse(await call("GET",place,placeTemplate,200));
      assert.equal(detail.id,placeId);
      await call("GET",places+"/categories",places+"/categories",200);
      await call("GET",places+"/vibes",places+"/vibes",200);
      await call("GET",places+"/recommendations?limit=2",places+"/recommendations",200);
      await call("GET",places+"/licenses",places+"/licenses",200);
      const brandId=uuid.parse(detail.brand_id);
      assert.equal(brandId,brand.id);
      await call("GET","/api/place-brands/"+brandId,"/api/place-brands/{id}",200);
      await call("GET","/api/place-brands/"+brandId+"/branches","/api/place-brands/{id}/branches",200);
      const markerResponse=await fetch(base+places+"/geojson?bbox=31.29,30.01,31.31,30.03");
      assert.equal(markerResponse.status,200);
      const markerBody=record.parse(await markerResponse.json());
      assert.equal(readRecords.parse(markerBody.features)[0]?.id,placeId);
      assert.ok(spec.paths[places+"/geojson"]?.get);
      responseAssertion(spec,spec.paths[places+"/geojson"].get,200,
        markerResponse.headers.get("content-type")?.split(";")[0] ?? "",markerBody);

      const saved = record.parse(await call("POST",place+"/save",placeTemplate+"/save",201,"reviewer"));
      assert.equal(saved.place_id,placeId);
      const transport=record.parse(await call("PATCH",place+"/save",placeTemplate+"/save",200,"reviewer",{
        preferred_transportation_mode:"WALKING",
      }));
      assert.equal(transport.preferred_transportation_mode,"WALKING");
      assert.equal(readRecords.parse(await call("GET",places+"/saved",places+"/saved",200,"reviewer")).length,1);
      await call("DELETE",place+"/save",placeTemplate+"/save",200,"reviewer");

      const hours=record.parse(await call("PUT",place+"/hours",placeTemplate+"/hours",200,"moderator",{
        day:"monday",opens_at:"20:00",closes_at:"01:00",closes_next_day:true,
      }));
      assert.equal(hours.closes_next_day,true);
      assert.equal(readRecords.parse(await call("GET",place+"/hours",placeTemplate+"/hours",200)).length,1);
      await call("DELETE",place+"/hours/"+uuid.parse(hours.id),placeTemplate+"/hours/{hourId}",200,"moderator");
      const price=record.parse(await call("POST",place+"/prices",placeTemplate+"/prices",201,"moderator",{label:"Entry",amount:25,pricing_unit:"admission"}));
      assert.equal(price.pricing_unit,"admission");
      await call("GET",place+"/prices",placeTemplate+"/prices",200);
      await call("DELETE",place+"/prices/"+uuid.parse(price.id),placeTemplate+"/prices/{priceId}",200,"moderator");

      await call("GET",place+"/my-rating",reviewTemplate+"/my-rating",200,"reviewer");
      const submitted=record.parse(await call("PUT",place+"/my-rating",reviewTemplate+"/my-rating",200,"reviewer",{
        rating:4,reviewText:"An isolated catalog review",
      }));
      const reviewId=uuid.parse(record.parse(submitted.review).id);
      assert.equal(record.parse(submitted.statistics).averageRating,4);
      const edited=record.parse(await call("PATCH",place+"/my-rating",reviewTemplate+"/my-rating",200,"reviewer",{
        rating:5,reviewText:"Updated fixture",
      }));
      assert.equal(record.parse(edited.statistics).averageRating,5);
      await call("GET",place+"/ratings",reviewTemplate+"/ratings",200);
      assert.equal(readRecords.parse(record.parse(await call("GET",place+"/reviews",reviewTemplate+"/reviews",200,"viewer")).items).length,1);
      const review=place+"/reviews/"+reviewId;
      const reviewPath=reviewTemplate+"/reviews/{reviewId}";
      const reported=record.parse(await call("POST",review+"/report",reviewPath+"/report",200,"viewer",{reason:"other"}));
      assert.equal(reported.status,"open");
      await call("GET",places+"/review-reports",places+"/review-reports",200,"moderator");
      await call("PATCH",places+"/review-reports/"+uuid.parse(reported.id)+"/dismiss",places+"/review-reports/{id}/dismiss",200,"moderator");
      const block=record.parse(await call("PUT",review+"/block",reviewPath+"/block",200,"viewer"));
      assert.equal(await prisma.place_review_blocks.count({where:{viewer_id:viewer,author_id:reviewer}}),1);
      assert.equal(readRecords.parse(record.parse(await call("GET",place+"/reviews",reviewTemplate+"/reviews",200,"viewer")).items).length,0);
      const blocks=record.parse(await call("GET",places+"/review-blocks",places+"/review-blocks",200,"viewer"));
      assert.equal(readRecords.parse(blocks.items)[0]?.id,block.id);
      await call("DELETE",places+"/review-blocks/"+uuid.parse(block.id),places+"/review-blocks/{id}",200,"viewer");
      const hidden=record.parse(await call("PATCH",review+"/moderation",reviewPath+"/moderation",200,"moderator",{moderationStatus:"hidden"}));
      assert.equal(record.parse(hidden.statistics).ratingCount,0);
      await call("PATCH",review+"/moderation",reviewPath+"/moderation",200,"moderator",{moderationStatus:"visible"});
      await call("DELETE",place+"/my-rating",reviewTemplate+"/my-rating",200,"reviewer");

      const image=await sharp({create:{width:48,height:24,channels:3,background:"#343da1"}}).jpeg().toBuffer();
      const uploadPath="/api/media/upload-url";
      await call("POST",uploadPath,uploadPath,403,"viewer",{purpose:"place",mime_type:"image/jpeg",file_size:image.length});
      const upload=record.parse(await call("POST",uploadPath,uploadPath,201,"moderator",{
        purpose:"place",mime_type:"image/jpeg",file_size:image.length,
      }));
      assert.equal(upload.visibility,"private");
      const presigned=new URL(z.string().parse(upload.upload_url));
      assert.ok(["localhost","127.0.0.1"].includes(presigned.hostname));
      const stored=await fetch(base+presigned.pathname+presigned.search,{
        method:"PUT",headers:{"Content-Type":"image/jpeg"},body:new Uint8Array(image),
      });
      assert.equal(stored.status,200);
      const assetId=uuid.parse(upload.media_id);
      const asset="/api/media/"+assetId;
      const assetPath="/api/media/{id}";
      await call("POST",asset+"/confirm",assetPath+"/confirm",200,"moderator");
      await call("GET",asset+"/url",assetPath+"/url",403,"viewer");
      const imageUrl=z.string().parse(upload.media_reference);
      const images=place+"/images";
      const imagesPath=placeTemplate+"/images";
      const draft=record.parse(await call("POST",images,imagesPath,201,"moderator",{image_url:imageUrl,caption:"test photo"}));
      assert.equal(draft.publication_status,"draft");
      assert.equal(readRecords.parse(await call("GET",images,imagesPath,200)).length,0);
      const published=record.parse(await call("POST",images,imagesPath,201,"moderator",{
        image_url:imageUrl,rights:{source_url:"https://example.test/rights",license:"Fixture rights",attribution:"Synthetic fixture"},
      }));
      assert.equal(published.id,draft.id);
      assert.equal(published.publication_status,"published");
      assert.equal(readRecords.parse(await call("GET",images,imagesPath,200)).length,1);
      await call("GET",asset+"/url",assetPath+"/url",200,"viewer");
      await call("POST","/api/media/signed-urls","/api/media/signed-urls",200,"viewer",{media_ids:[assetId]});
      await call("DELETE",images+"/"+uuid.parse(published.id),imagesPath+"/{imageId}",200,"moderator");
      await call("GET",asset+"/url",assetPath+"/url",403,"viewer");
      await call("DELETE",asset,assetPath,200,"moderator");
      assert.equal(await prisma.media_assets.count({where:{id:assetId}}),0);

      const syncPath=places+"/sync";
      await call("GET",syncPath+"/status",syncPath+"/status",200,"moderator");
      await call("GET",syncPath+"/history",syncPath+"/history",200,"moderator");
      await call("POST",syncPath,syncPath,403,"viewer",{dryRun:true});

      // Publish a checksum-verified synthetic provider artifact through the same V2 import service used by the curator route.
      const providerRecord={
        id:providerId,names:{primary:`Provider ${id}`},latitude:30.025,longitude:31.305,
        basic_category:"cafe",confidence:.98,operating_status:"open",version:1,
        taxonomy:{primary:"cafe",hierarchy:["food_and_drink","cafe"]},
        sources:[{dataset:"synth",license:"CDLA-Permissive-2.0"}],
      };
      const ambiguous={...providerRecord,id:ambiguousId,taxonomy:{...providerRecord.taxonomy,alternates:["bar"]}};
      const artifact=[providerRecord,ambiguous].map(record=>JSON.stringify({region:"EG-C",record})).join("\n")+"\n";
      const boundary=JSON.stringify({type:"FeatureCollection",features:[{type:"Feature",properties:{region:"EG-C"},geometry:{
        type:"Polygon",coordinates:[[[31.29,30.01],[31.31,30.01],[31.31,30.03],[31.29,30.03],[31.29,30.01]]],
      }}]});
      await Promise.all([writeFile(artifactPath,artifact),writeFile(boundaryPath,boundary)]);
      const generatedAt = new Date().toISOString();
      await writeFile(manifestPath,JSON.stringify({source:"overture",country:"EG",governorates:["EG-C"],complete:true,path:artifactPath,
        boundary_path:boundaryPath,sha256:hash(artifact),boundary_sha256:hash(boundary),boundary_version:hash(boundary),release,
        fetched_at:generatedAt,generated_at:generatedAt,records:{"EG-C":2},schema_version:3,format:"ndjson",upstream_scope:"global",
        dataset:"Synthetic fixture",license:["CDLA-Permissive-2.0"],attribution:"Fixture",producer_version:"3.0.0",
        extraction_parameters:{fixture:true},url:`https://example.test/release/${release}/`,
      }));
      const {CatalogUseCase}=await import("../src/usecases/places/catalog.usecase.js");
      t.mock.method(CatalogUseCase.prototype,"sync",(options:Parameters<CatalogUseCase["sync"]>[0]) =>
        synchronizePlaces({...options,manifest:manifestPath}));
      const planned=record.parse(await call("POST",syncPath,syncPath,200,"moderator",{city:"cairo",dryRun:true}));
      assert.equal(planned.inserted,1,JSON.stringify(planned.diagnostics));
      assert.equal(await prisma.place_sync_runs.count({where:{source_release:release}}),0);
      const imported=record.parse(await call("POST",syncPath,syncPath,200,"moderator",{city:"cairo"}));
      assert.equal(imported.inserted,1);
      assert.equal((await synchronizePlaces({city:"cairo",manifest:manifestPath})).inserted,0);
      const runId=uuid.parse(imported.run_id);
      const staged=await prisma.place_import_candidates.findFirst({where:{run_id:runId,external_id:providerId}});
      assert.equal(staged?.status,"imported");
      assert.equal(staged?.matched_area_id,area);
      assert.ok(staged?.matched_place_id);
      const reviewCandidate=await prisma.place_import_candidates.findFirst({where:{run_id:runId,external_id:ambiguousId}});
      assert.equal(reviewCandidate?.status,"review");
      assert.equal(reviewCandidate?.reason,"mixed_or_ambiguous");
      assert.equal(reviewCandidate?.matched_place_id,null);
      await call("GET",places+"/"+staged.matched_place_id,placeTemplate,200);
      await call("GET",syncPath+"/history",syncPath+"/history",200,"moderator");

      const changes=places+"/changes";
      let cursor:string|undefined, checkpoint:string|undefined;
      const bootstrapped:string[]=[];
      for(let i=0;i<10;i++) {
        const next=record.parse(await call("GET",changes+(cursor?"?cursor="+encodeURIComponent(cursor):""),changes,200));
        bootstrapped.push(...readRecords.parse(next.changes).filter(row=>row.kind==="place").map(row=>uuid.parse(row.id)));
        cursor=z.string().parse(next.cursor);
        if(!next.has_more){checkpoint=cursor;break;}
      }
      assert.ok(checkpoint);
      assert.ok(bootstrapped.includes(placeId));
      const version=record.parse(await call("GET",places+"/version",places+"/version",200));
      assert.ok(version.generation);
      const currentCursor=z.string().parse(version.cursor);
      const geographyPath=places+"/geography";
      const geography=record.parse(await call("GET",geographyPath,geographyPath,200));
      assert.ok(readRecords.parse(geography.countries).some(row=>row.id===country.id));
      assert.ok(readRecords.parse(geography.governorates).some(row=>row.id===governorateId&&row.country_id===country.id));
      assert.ok(readRecords.parse(geography.areas).some(row=>row.id===area&&row.governorate_id===governorateId));
      const scope=new URLSearchParams({country_id:country.id,governorate_id:governorateId,area_id:area});
      const scoped=readRecords.parse(await call("GET",places+"?"+scope,places,200));
      assert.ok(scoped.some(row=>row.id===placeId));
      assert.ok(scoped.every(row=>row.area_id===area));
      scope.set("governorate_id",randomUUID());
      assert.deepEqual(await call("GET",places+"?"+scope,places,200),[]);
      await call("GET",places+"?area_id=not-a-uuid",places,400);
      await call("DELETE",place,placeTemplate,200,"moderator");
      await call("GET",place,placeTemplate,404);
      const delta=record.parse(await call("GET",changes+"?cursor="+encodeURIComponent(checkpoint),changes,200));
      assert.deepEqual(delta.changes,[{kind:"place",id:placeId,record:null}]);
      const fromHead=record.parse(await call("GET",changes+"?cursor="+encodeURIComponent(currentCursor),changes,200));
      assert.deepEqual(fromHead.changes,delta.changes);
      const old=Buffer.from(JSON.stringify({revision:"1",kind:"",id:""})).toString("base64url");
      const reset=record.parse(await call("GET",changes+"?cursor="+old,changes,200));
      assert.equal(reset.reset_required,true);
      assert.equal(reset.generation,version.generation);

      const compactPath=changes+"?format=compact";
      const compact=record.parse(await call("GET",compactPath+"&limit=500",changes,200));
      assert.equal(compact.schema_version,1);
      const compactRows=readRecords.parse(compact.changes);
      const publicId=staged.matched_place_id;
      const publicRow=record.parse(compactRows.find(row=>row.kind==="place"&&row.id===publicId)?.record);
      assert.equal(publicRow.publication_status,"published");
      assert.equal(publicRow.category_group_id,"food_drinks");
      assert.ok(!("description" in publicRow)&&!("source_payload" in publicRow)&&!("place_images" in publicRow));
      assert.ok(!compactRows.some(row=>row.kind==="place"&&row.id===placeId));
      assert.ok(compactRows.findIndex(row=>row.kind==="area")<compactRows.findIndex(row=>row.kind==="place"));
      const conditional=await fetch(base+places+"/version");
      const etag=conditional.headers.get("etag");
      assert.ok(etag);
      const cached=await fetch(base+places+"/version",{headers:{"If-None-Match":etag}});
      assert.equal(cached.status,304);
      const current=record.parse(await conditional.json());
      let compactCursor=z.string().parse(record.parse(current.data).cursor);

      const alias="Compact fixture alias";
      await prisma.area_aliases.create({data:{area_id:area,locale:"en",name:alias,normalized_name:alias.toLowerCase()}});
      await prisma.brand_aliases.create({data:{brand_id:brandId,locale:"en",name:alias,normalized_name:alias.toLowerCase()}});
      await prisma.places.update({where:{id:publicId},data:{brand_id:brandId,category_id:"restaurants"}});
      await prisma.place_budgets.upsert({where:{place_id:publicId},create:{place_id:publicId,budget_level:"moderate",currency:"EGP",source:"manual"},
        update:{budget_level:"moderate"}});
      const changed=new Map<string, Record<string, unknown>>();
      for(let i=0;i<20;i++) {
        const page=record.parse(await call("GET",compactPath+"&limit=1&cursor="+encodeURIComponent(compactCursor),changes,200));
        assert.equal(page.reset_required,false);
        for(const entry of readRecords.parse(page.changes)) changed.set(`${entry.kind}:${entry.id}`,entry);
        compactCursor=z.string().parse(page.cursor);
        if(!page.has_more) break;
      }
      assert.deepEqual(record.parse(changed.get("area:"+area)?.record).aliases,[alias]);
      const brandAliases=z.array(z.string()).parse(record.parse(changed.get("brand:"+brandId)?.record).aliases);
      assert.deepEqual(new Set(brandAliases),new Set([alias,brandName]));
      const changedPlace=record.parse(changed.get("place:"+publicId)?.record);
      assert.equal(changedPlace.category_id,"restaurants");
      assert.equal(changedPlace.brand_id,brandId);
      assert.equal(changedPlace.price_level,"moderate");

      const policy=await prisma.place_eligibility_policies.findFirstOrThrow({where:{country_id:country.id,is_active:true}});
      await prisma.place_suppressions.create({data:{country_id:country.id,source_id:"overture",
        object_type:"place",external_id:providerId,policy_version:policy.version,reason:"Synthetic compact feed suppression"}});
      const suppressed=record.parse(await call("GET",compactPath+"&cursor="+encodeURIComponent(compactCursor),changes,200));
      assert.equal(suppressed.reset_required,false);
      assert.deepEqual(suppressed.changes,[{kind:"place",id:publicId,record:null}]);
      const invalidCompact=record.parse(await call("GET",compactPath+"&cursor=invalid%21",changes,200));
      assert.equal(invalidCompact.reset_required,true);
    });
  } finally {
    try {
      await prisma.$transaction(async tx => {
        await tx.place_sync_runs.deleteMany({where:{source_release:release}});
        await tx.place_suppressions.deleteMany({where:{source_id:"overture",external_id:{in:[providerId,ambiguousId]}}});
        await tx.places.deleteMany({where:{area_id:area}});
        await tx.brands.deleteMany({where:{name:brandName}});
        await tx.areas.deleteMany({where:{id:area}});
        await tx.governorates.deleteMany({where:{id:gov}});
        await tx.media_assets.deleteMany({where:{owner_user_id:{in:[reviewer,moderator,viewer]}}});
        await tx.users.deleteMany({where:{id:{in:[reviewer,moderator,viewer]}}});
      });
    } finally {
      await deleteApp(firebase);
      await Promise.all([artifactPath,boundaryPath,manifestPath].map(path=>unlink(path).catch(()=>undefined)));
      await rmdir(directory).catch(()=>undefined);
      await prisma.$disconnect();
    }
  }
});
