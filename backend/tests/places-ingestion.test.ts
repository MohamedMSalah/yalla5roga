import { test } from "node:test";
import assert from "node:assert/strict";
import type { Prisma } from "@prisma/client";
import { classify as classifyOsmDestination } from "../src/services/places/taxonomy.js";
import { classifyOverture } from "../src/services/places/overture-taxonomy.js";
import { normalizedName, normalizedPhone, normalizeSource, insideBoundary, duplicateMatch, safeWebsite } from "../src/services/places/import-normalization.js";
import { parseHours, sourcePrices } from "../src/services/places/import-ancillary.js";
import { PlaceVibeClassifier } from "../src/services/places/place-vibe-classifier.js";
import { catalogQuerySchema } from "../src/validators/places/catalog.validator.js";
import { decodeCatalogCursor, encodeCatalogCursor } from "../src/services/places/catalog-cursor.js";
import { publicPlace } from "../src/services/places/public-place.js";
import { commitObservation, DryRunCatalog, emptyCounters, providerPolicyIssue, validatedObservation } from "../src/services/places/import-store.js";
import { brandEvidence, resolveBrand } from "../src/services/places/brand-resolution.js";

const polygon = { type: "Polygon", coordinates: [[[31, 29], [32, 29], [32, 31], [31, 31], [31, 29]], [[31.5,30],[31.6,30],[31.6,30.1],[31.5,30.1],[31.5,30]]] };
const boundary = { features: [{ properties: { region: "EG-C" }, geometry: polygon }] };
const source = () => ({ region: "EG-C", record: { id: "00000000-0000-4000-8000-000000000001", names: { primary: "اختبار مقهى" },
  latitude: 30, longitude: 31.2, basic_category: "cafe", taxonomy: { primary: "cafe", hierarchy: ["food_and_drink", "cafe"] },
  confidence: .9, operating_status: "open", sources: [{ dataset: "meta", license: "CDLA-Permissive-2.0" }], version: 1 } });

test("current Overture hierarchy handles specialized restaurants and never reads legacy categories", () => {
  assert.equal(classifyOverture("food_and_drink", { primary: "regional_specialty", hierarchy: ["food_and_drink", "restaurant", "regional_specialty"] }).primary, "restaurants");
  assert.equal(classifyOverture("parking", { primary: "car_park", alternates: ["park"] }).primary, null);
  assert.equal(classifyOverture("park").primary, "parks");
  assert.equal(classifyOverture("medical_center").primary, null);
  assert.equal(classifyOverture("bookstore").primary, "bookstores");
  assert.equal(classifyOverture("smoothie_juice_bar").primary, "juice_shops");
  assert.equal(classifyOverture("sports_bar").primary, null);
  assert.equal(classifyOsmDestination({ shop: "books" }), "bookstores");
  assert.equal(classifyOsmDestination({ shop: "bookmaker" }), null);
  assert.equal(classifyOsmDestination({ highway: "residential" }), null);
});
test("administrative inclusion supports holes and multipolygons", () => {
  assert.equal(insideBoundary(31.2, 30, polygon), true);
  assert.equal(insideBoundary(31.55, 30.05, polygon), false);
  assert.equal(insideBoundary(31.5, 30.05, polygon), true);
  assert.equal(insideBoundary(33, 30, polygon), false);
  assert.equal(insideBoundary(31.2, 30, { type: "MultiPolygon", coordinates: [polygon.coordinates] }), true);
});
test("source quality, coordinates, identity and licensing fail closed", () => {
  const good = normalizeSource("overture", source(), boundary, .7);
  assert.equal(good.data.category_id, "cafes"); assert.equal(good.data.address, null);
  assert.equal(good.data.city, null);
  assert.ok(!("rating" in good.data)); assert.ok(!("cover_image_url" in good.data));
  for (const mutation of [
    (r: any) => r.id = "bad", (r: any) => r.confidence = .4,
    (r: any) => r.confidence = null, (r: any) => r.longitude = 33,
    (r: any) => r.names.primary = " ", (r: any) => r.sources[0].license = "restricted",
  ]) { const input = source(); mutation(input.record); assert.throws(() => normalizeSource("overture", input, boundary, .7)); }
  const closed = source(); closed.record.operating_status = "permanently_closed"; closed.record.confidence = 0;
  assert.equal(normalizeSource("overture", closed, boundary, .7).data.status, "permanently_closed");
  const unknown = source(); (unknown.record as any).operating_status = null;
  const eligible = normalizeSource("overture", unknown, boundary, .7);
  assert.equal(eligible.data.status, "active");
  assert.equal(eligible.data.source_tags.operating_status, null);
  const input = source();
  const impliedLicense = { ...input, record: { ...input.record, sources: [{ dataset: "meta", license: null }] } };
  const meta = normalizeSource("overture", impliedLicense, boundary, .7);
  assert.equal(meta.license, "CDLA-Permissive-2.0");
  assert.match(meta.licenseEvidence?.[0]?.authority ?? "", /attribution\/#places$/);
  assert.equal(meta.raw.sources[0].license, null);
  impliedLicense.record.sources[0]!.dataset = "unknown dataset";
  assert.throws(() => normalizeSource("overture", impliedLicense, boundary, .7), /unreviewed_source_license/);
});
test("Arabic/English normalization preserves original text while comparing variants", () => {
  assert.equal(normalizedName("أَهْلاً ـ كافيه"), normalizedName("اهلا كافيه"));
  assert.equal(normalizedName("Café  Nile"), "cafe nile");
  assert.equal(normalizedName("شارع ٤٢"), normalizedName("شارع 42"));
  assert.equal(normalizedPhone("01012345678"), "+201012345678");
  assert.equal(normalizedPhone("not a phone"), null);
  assert.equal(safeWebsite("javascript:alert(1)"), null);
  assert.equal(safeWebsite("https://user:secret@example.com"), null);
});
test("cross-source duplicate matching protects co-located venues and nearby branches", () => {
  const a = { name: "Nile Cafe", category_id: "cafes", latitude: 30, longitude: 31.2, phone: "+201012345678" };
  assert.equal(duplicateMatch(a, { ...a }), true);
  assert.equal(duplicateMatch(a, { ...a, name: "Other cafe" }), false);
  assert.equal(duplicateMatch(a, { ...a, phone: null }), false);
  assert.equal(duplicateMatch(a, { ...a, latitude: 30.01 }), false);
  assert.equal(duplicateMatch(a, { ...a, category_id: "restaurants" }), false);
  assert.equal(duplicateMatch({ ...a, address: "Cairo" }, { ...a, phone: null, address: "Cairo" }), false);
  assert.equal(duplicateMatch({ ...a, branch_name: "Raml Station" }, { ...a, branch_name: "Ahmed Oraby Square" }), false);
  assert.equal(duplicateMatch({ ...a, name: "Nile Velodrome", address: "40 Corniche Road" },
    { ...a, name: "Nile Velodrom", address: "40 Corniche Road" }), true);
});
test("taxonomy accepts public outdoor, learning and riding destinations", () => {
  assert.equal(classifyOverture("beach").primary, "beaches");
  assert.equal(classifyOverture("library").primary, "libraries");
  assert.equal(classifyOverture("horseback_riding_service").primary, "horse_riding");
  assert.equal(classifyOverture("home_office").primary, null);
  assert.equal(classifyOverture("constructor").primary, null);
});
test("provider policy exposes prohibited and mixed use without substring false positives", () => {
  assert.equal(providerPolicyIssue("osm", { tags: { amenity: "cafe", name: "Baraka Café" } }, []), null);
  assert.equal(providerPolicyIssue("osm", { tags: { amenity: "cafe", "drink:alcohol": "yes" } }, []), "prohibited_primary_source");
  for (const name of ["Old Bar Cairo","مقهى شيشة","Juice Bar"]) {
    assert.equal(providerPolicyIssue("osm", { tags: { amenity: "cafe", name } }, []), "mixed_or_ambiguous");
  }
  for (const shop of ["vape_shop","tobacco","e-cigarette"]) {
    assert.equal(providerPolicyIssue("osm", { tags: { amenity: "cafe", shop } }, []), "prohibited_primary_source");
  }
  assert.equal(providerPolicyIssue("osm", { tags: { shop: "bakery" } }, []), "mixed_or_ambiguous");
  assert.equal(providerPolicyIssue("osm", { tags: { shop: "bakery", dine_in: "yes" } }, []), null);
  assert.equal(providerPolicyIssue("osm", { tags: { shop: "coffee" } }, []), "irrelevant_activity");
  assert.equal(providerPolicyIssue("osm", { tags: { amenity: "cafe", "drink:beer": "no" } }, []), null);
  assert.equal(providerPolicyIssue("osm", { tags: { leisure: "beach_resort", access: "private" } }, []), "private_access");
  assert.equal(providerPolicyIssue("overture", { taxonomy: { primary: "strip_club", alternates: null } }, []), "prohibited_primary_source");
  assert.equal(providerPolicyIssue("overture", { taxonomy: { primary: "restaurant", alternates: ["wine_bar"] } }, []), "mixed_or_ambiguous");
  assert.equal(providerPolicyIssue("osm", { tags: { leisure: "amusement_arcade", name: "حانة" } }, []), "mixed_or_ambiguous");
});
test("brand resolution preserves localized evidence and requires a verified identity", async () => {
  const evidence = brandEvidence({ tags: { "brand:ar": "مثال", "brand:en": "Example Brand", "brand:wikidata": "Q42" } });
  assert.equal(evidence?.nameAr, "مثال");
  assert.equal(evidence?.nameEn, "Example Brand");
  const tx = { brands: { findMany: async () => [{ id: "canonical" }] } } as unknown as Prisma.TransactionClient;
  assert.equal(await resolveBrand(tx,"country",evidence, async () => assert.fail("Unexpected ambiguity")), "canonical");
  const review: string[] = [];
  const empty = { brands: { findMany: async () => [] } } as unknown as Prisma.TransactionClient;
  const log = async (code: string) => { review.push(code); };
  assert.equal(await resolveBrand(empty,"country",evidence,log),null);
  assert.equal(await resolveBrand(tx,"country",brandEvidence({ tags: { brand: "Example Brand" } }),log),null);
  assert.deepEqual(review,["brand_identity_review","brand_identity_review"]);
  assert.equal(brandEvidence({ tags: { name: "Independent branch" } }),null);
});

const countryId = "00000000-0000-4000-8000-000000000002";
const governorateId = "00000000-0000-4000-8000-000000000003";
const areaId = "00000000-0000-4000-8000-000000000004";
const placeId = "00000000-0000-4000-8000-000000000005";
const primary = { source_id: "overture", object_type: "place", external_id: source().record.id };
const café = () => ({ ...source(), record: { ...source().record, addresses: [{ country: "EG", freeform: "42 Corniche Road" }] } });
const osmCafe = () => ({ region: "EG-C", record: { id: 713, type: "way", lat: 30, lon: 31.20001,
  tags: { name: "اختبار مقهى", amenity: "cafe", "addr:full": "42 Corniche Road" },
} });

function observationCatalog(existing?: Record<string, unknown>, writes?: {
  previous: unknown; sourceUpdate: (data: unknown) => void;
}) {
  const find = (table: unknown) => new Proxy(table as object, {
    get(target, key) {
      assert.ok(Object.hasOwn(target,key), `Unexpected operation: ${String(key)}`);
      return Reflect.get(target,key);
    },
  });
  return {
    $queryRaw: async (parts: TemplateStringsArray) => {
      const sql = parts.join(" ");
      if (sql.includes("WITH origin")) return [];
      if (sql.includes("SELECT EXISTS")) return [{ suppressed: false }];
      assert.match(sql,/WITH p AS/);
      return [{ id: areaId, country_id: countryId, timezone: "Africa/Cairo" }];
    },
    place_sources: find({
      findUnique: async () => existing ? { ...primary, source_payload: writes?.previous ?? { version: 1 }, places_ref: existing } : null,
      findFirst: async (args: { where: { source_id?: string } }) => args.where.source_id ? null : primary,
      ...(writes && { upsert: async ({ update }: { update: unknown }) => writes.sourceUpdate(update) }),
    }),
    place_categories: find({ findUnique: async () => ({ id: "cafes" }) }),
    branch: find({ findUnique: async () => null }),
    place_suppressions: find({ findFirst: async () => null }),
    place_eligibility_policies: find({ findFirst: async () => ({ version: 1, rules: { allowed_categories: ["cafes"] } }) }),
    ...(writes && { place_import_candidates: find({ upsert: async () => undefined }),
      $executeRaw: async (parts: TemplateStringsArray) => assert.match(parts.join(""), /places-branch-create/) }),
  } as unknown as Prisma.TransactionClient;
}

test("dry batch transactions match physical venues across sources without writes", async () => {
  const catalog = new DryRunCatalog();
  const tx = observationCatalog();
  const first = validatedObservation(normalizeSource("overture",café(),boundary,.7));
  const second = validatedObservation(normalizeSource("osm",osmCafe(),boundary,.7));
  const run = { run: null,countryId,governorateId,maxDistance: 60,counters:emptyCounters() };
  const abandoned = catalog.beginBatch();
  assert.equal((await commitObservation(tx,first,{ ...run,simulation:abandoned })).outcome,"inserted");
  const batch = catalog.beginBatch();
  const inserted = await commitObservation(tx,first,{ ...run,simulation:batch });
  assert.equal(inserted.outcome,"inserted");
  batch.commit();
  const matched = await commitObservation(tx,second,{ ...run,simulation:catalog.beginBatch() });
  assert.equal(matched.placeId,inserted.placeId);
  assert.equal(matched.outcome,"matched");
  assert.equal(matched.match,"physical_evidence");
  assert.equal(matched.published,true);
});

test("reimport preserves an existing canonical ID, known values and curator corrections", async () => {
  const incoming = source();
  const observation = validatedObservation(normalizeSource("overture",incoming,boundary,.7));
  const existing = { id:placeId, area_id:areaId, category_id:"cafes", brand_id:null, timezone:"Africa/Cairo",
    name:incoming.record.names.primary, normalized_name:normalizedName(incoming.record.names.primary),
    name_ar:null, name_en:"Verified English name", branch_name:null, address:"42 Corniche Road",
    normalized_address:"42 corniche road", phone:"+201012345678", website:"https://example.com/raml",
    description:"Verified description",latitude:30,longitude:31.2,operational_status:"open",
    publication_status:"published",eligibility_status:"eligible",eligibility_policy_version:1,
    areas_ref:{ governorates_ref:{ country_id:countryId } },
  };
  const run = { run: null,countryId,governorateId,maxDistance:60,counters:emptyCounters() };
  const decision = await commitObservation(observationCatalog(existing),observation,run);
  assert.equal(decision.outcome,"unchanged");
  assert.equal(decision.placeId,placeId);
  const supplement = { ...observation, place:{ ...observation.place, website:"https://example.net" },
    enrichedFields:["website"] as Array<"website"> };
  assert.equal((await commitObservation(observationCatalog(existing),supplement,run)).outcome,"unchanged");
  const changedName = validatedObservation(normalizeSource("overture",{
    ...incoming,record:{ ...incoming.record,names:{ primary:"Supplier rename" } },
  },boundary,.7));
  const protectedDecision = await commitObservation(observationCatalog({ ...existing,manually_managed:true }),changedName,run);
  assert.equal(protectedDecision.outcome,"unchanged");
  const excludedDecision = await commitObservation(observationCatalog({ ...existing,eligibility_status:"excluded" }),changedName,run);
  assert.equal(excludedDecision.reason,"suppressed_source");
  assert.equal(excludedDecision.published,false);
  const closed = validatedObservation(normalizeSource("overture",{
    ...incoming,record:{ ...incoming.record,operating_status:"permanently_closed",version:2 },
  },boundary,.7));
  const closure = await commitObservation(observationCatalog(existing),closed,run);
  assert.equal(closure.placeId,placeId);
  assert.equal(closure.outcome,"updated");
  assert.equal(closure.published,false);
  observation.raw.enrichment = { overpass: { website: "https://example.com/raml" } };
  const previous = { ...incoming.record, enrichment: { wikidata: { id: "Q123" } } };
  let sourcePayload: unknown;
  const tx = observationCatalog({ ...existing,manually_managed:true },{
    previous,sourceUpdate: (update) => { sourcePayload = update; },
  });
  await commitObservation(tx,observation,{
    ...run,run:{ id:"fixture",countryId,source:"overture",release:"fixture-release" },
  });
  assert.deepEqual((sourcePayload as { source_payload?: { enrichment?: unknown } })?.source_payload?.enrichment,{
    wikidata:{ id:"Q123" },overpass:{ website:"https://example.com/raml" },
  });
});
test("vibes infer broad activities but require evidence for sensitive characteristics", () => {
  const classifier = new PlaceVibeClassifier();
  const ordinary = classifier.classify("cafes", { internet_access: "wlan", description: "cheap luxury romantic cafe" });
  for (const forbidden of ["study_work", "romantic", "budget_friendly", "luxury", "kids_friendly"]) assert.ok(!ordinary.some((v) => v.id === forbidden));
  assert.ok(classifier.classify("cafes", { coworking: "yes" }).some((v) => v.id === "study_work"));
  assert.ok(!classifier.classify("cinemas").some((v) => v.id === "date_night"));
  assert.ok(classifier.classify("parks").every((v) => v.confidence > 0 && v.confidence <= 1));
});
test("hours parser keeps unsupported or unknown schedules raw without inventing a day", () => {
  assert.deepEqual(parseHours(null), { rows: [], supported: true });
  const hours = parseHours("Mo-Fr 09:00-18:00; Sa off");
  assert.equal(hours.supported, true); assert.equal(hours.rows.length, 6);
  assert.equal(hours.rows[0].opens_at.toISOString(), "1970-01-01T09:00:00.000Z");
  for (const expression of ["24/7", "Mo 20:00-02:00", "Mo 09:00-12:00,13:00-18:00", "PH off", "Mo 25:00-26:00"]) assert.deepEqual(parseHours(expression), { rows: [], supported: false });
  assert.deepEqual(sourcePrices({}), []); assert.deepEqual(sourcePrices({ charge: "cheap" }), []);
  assert.equal(sourcePrices({ charge: "150 EGP" })[0]!.amount, "150");
});
test("bounds aliases and scoped keyset cursor reject changed filters and malformed cursors", () => {
  const q = catalogQuerySchema.parse({ minLat: "29", minLng: "31", maxLat: "31", maxLng: "32", category: "cafes", sort: "name" });
  assert.deepEqual(q.bbox, [31, 29, 32, 31]); assert.deepEqual(q.categories, ["cafes"]);
  const cursor = encodeCatalogCursor(q, { id: "00000000-0000-4000-8000-000000000001", name: "Nile" });
  assert.equal(decodeCatalogCursor({ ...q, cursor })!.value, "Nile");
  assert.throws(() => decodeCatalogCursor({ ...q, cursor, categories: ["parks"] }));
  assert.throws(() => decodeCatalogCursor({ ...q, cursor: "garbage" }));
  assert.equal(catalogQuerySchema.safeParse({ minLat: "29" }).success, false);
});
test("public projection excludes internal import and curator state", () => {
  const result = publicPlace({ id: "p", name: "N", source: "manual", source_tags: { secret: "internal" }, manually_managed: true, missing_sync_count: 2, source_records: [] });
  assert.equal(result.id, "p"); assert.equal(result.name, "N");
  for (const key of ["source_tags", "manually_managed", "missing_sync_count", "source_records", "brand"]) assert.ok(!(key in result));
  assert.equal(result.branch_id, "p"); assert.equal(result.brand_id, null);
  assert.equal(result.external_source, "manual:");
});
