import { isDeepStrictEqual } from "node:util";
import { Prisma, type operational_status, type places } from "@prisma/client";
import { z } from "zod";
import { isEgyptGovernorateCode } from "../../config/egypt-governorates.js";
import { brandEvidence, resolveBrand } from "./brand-resolution.js";
import { setPlaceBranch } from "./branch-write.js";
import { cleanText, distanceMeters, duplicateDecision, normalizedName, type VenueIdentity } from "./import-normalization.js";
import { lifecycle } from "./osm.js";
import { locatePlaceArea } from "./branch-write.js";
import { notifyCatalogChanged } from "./catalog-notifications.js";
import { parseHours, sourcePrices } from "./import-ancillary.js";
import type { PlaceVibeClassifier } from "./place-vibe-classifier.js";

const regionSchema = z.string().refine(isEgyptGovernorateCode);
const fieldsSchema = z.object({
  source: z.enum(["osm","overture"]), source_type: z.string().max(64), source_id: z.string().max(160),
  source_region: regionSchema,
  name: z.string().max(200), name_en: z.string().max(200).nullable(), name_ar: z.string().max(200).nullable(),
  latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180),
  category_id: z.string().max(64), district: z.string().nullable(), area: z.string(), opening_hours: z.string().nullable(),
  address: z.string().max(1000).nullable(), description: z.string().nullable(), phone: z.string().max(100).nullable(),
  website: z.string().max(2048).nullable(), status: z.enum(["active","temporarily_closed","permanently_closed","unverified"]),
  source_tags: z.record(z.string(), z.json()),
});
const rawSchema = z.record(z.string(), z.json());
const policySchema = z.object({ allowed_categories: z.array(z.string()), prohibited: z.array(z.string()).default([]) });

const PROHIBITED_ACTIVITY_TOKENS = [
  "bar", "pub", "sports_bar", "cocktail_bar", "wine_bar", "nightclub", "night_club", "disco", "discotheque",
  "dance_club", "bar_and_grill_restaurant", "adult_entertainment_venue", "casino", "gambling",
  "gambling_venue", "betting_shop", "bookmaker", "liquor_store", "alcohol_store", "wine_shop",
  "brewery", "distillery", "beer_garden", "biergarten", "wine_store", "beer_bar", "beer_store",
  "tobacco", "tobacco_shop", "vape_shop", "e_cigarette", "hookah_bar", "shisha_bar",
  "adult_store", "sex_shop", "swingerclub", "betting", "casino_hotel",
  "alcohol", "liquor", "wine", "strip_club", "adult_entertainment", "brothel",
];
// Names alone can only trigger review. Keep these separate from verified activity.
const REVIEW_NAME = /(?:^| )(?:بار|حانة|خمارة|ملاهي ليلية|ملهي ليلي|كازينو|خمور|شيشة|فيب|night ?club|disco|bar|pub|casino|wine|beer|hookah|shisha|vape|tobacco|strip club)(?: |$)/u;
const excludedTokens = new Set([
  "mobile_phone_store", "swimming_instructor", "department_store", "supermarket", "grocery", "convenience", "pharmacy", "parking", "fuel",
  "hospital", "clinic", "school", "university", "bank", "atm", "police", "coworking_space",
  "study_space", "study_room", "coworking", "hotel", "hostel", "apartments", "car_repair",
  "electronics", "mobile_phone", "clothes", "shoes", "jewelry", "furniture", "hardware",
]);
const baselineBanned = new Set(PROHIBITED_ACTIVITY_TOKENS.map(normalizedName));
export function providerPolicyIssue(source: "osm" | "overture", raw: Record<string, unknown>, prohibitedTerms: string[]) {
  const banned = prohibitedTerms.length ? new Set([...baselineBanned, ...prohibitedTerms.map(normalizedName)]) : baselineBanned;
  const prohibited = (value: unknown) => typeof value === "string" && banned.has(normalizedName(value));
  const suspiciousName = (value: unknown) => {
    const name = cleanText(value);
    return name !== null && (prohibited(name) || REVIEW_NAME.test(normalizedName(name)));
  };
  const osm = z.record(z.string(),z.string()).safeParse(raw.tags);
  if (source === "osm" && osm.success) {
    const tags = osm.data;
    if (["private", "no"].includes(tags.access ?? "")) return "private_access";
    if (prohibited(tags.amenity) || prohibited(tags.shop) || prohibited(tags.leisure)) return "prohibited_primary_source";
    if (Object.entries(tags).some(([key,value]) =>
      /^(?:drink:)?(?:alcohol|beer|wine|spirits|cocktails|liquor|champagne|vodka|whisky|whiskey|rum|gin|tequila|brandy)$/.test(key) &&
      /^(yes|true|1|served|retail|draught|draft|bottled|bottle|cans)$/i.test(value))) return "prohibited_primary_source";
    if (tags.shop === "coffee" && !tags.amenity) return "irrelevant_activity";
    if ([tags.shop,tags.amenity,tags.tourism].some(t => t && excludedTokens.has(t)))
      return tags.amenity && (tags.shop || tags.tourism) ? "mixed_or_ambiguous" : "irrelevant_activity";
    if ((tags.shop === "bakery" && tags.dine_in !== "yes" && tags.amenity !== "cafe") ||
        ["marketplace","lounge","community_centre","social_centre"].includes(tags.amenity ?? "") ||
        (tags.leisure === "beach_resort" && tags.access !== "yes") ||
        [tags.shisha,tags.hookah,tags.gambling].includes("yes")) return "mixed_or_ambiguous";
    if ([tags.name,tags["name:en"],tags["name:ar"],tags.brand].some(suspiciousName) || Object.entries(tags).some(([key,value]) =>
      (prohibited(key) || key === "drink:alcohol") && ["yes","true","1"].includes(value))) return "mixed_or_ambiguous";
  } else if (source === "overture") {
    const taxonomy = z.object({ primary:z.string().nullish(), hierarchy:z.array(z.string()).nullish(),
      alternates:z.array(z.string()).nullish() }).safeParse(raw.taxonomy ?? {});
    const names = z.object({ primary:z.string().nullish(), common:z.record(z.string(),z.unknown()).nullish() }).safeParse(raw.names);
    if (prohibited(raw.basic_category) || (taxonomy.success &&
      [taxonomy.data.primary,...(taxonomy.data.hierarchy ?? [])].some(prohibited))) return "prohibited_primary_source";
    if (taxonomy.success) {
      const primary = taxonomy.data.primary ?? raw.basic_category;
      if (typeof primary === "string" && excludedTokens.has(primary)) return "irrelevant_activity";
      if (typeof primary === "string" && ["bakery","bagel_shop","beach","library","social_club","internet_cafe"].includes(primary))
        return "mixed_or_ambiguous";
      if (taxonomy.data.alternates?.some(token => excludedTokens.has(token))) return "mixed_or_ambiguous";
    }
    if ((names.success && [names.data.primary,names.data.common?.ar,names.data.common?.en].some(suspiciousName)) ||
        (taxonomy.success && (taxonomy.data.alternates ?? []).some(prohibited))) return "mixed_or_ambiguous";
  }
  return null;
}

export type SourceObservation = {
  place: z.infer<typeof fieldsSchema>;
  raw: z.infer<typeof rawSchema>;
  inferred: ReturnType<PlaceVibeClassifier["classify"]>;
  license: string;
  attribution: string;
  licenseEvidence?: Array<{ dataset: string; license: string; authority: string }>;
  enrichedFields?: Array<"phone" | "website" | "opening_hours">;
};

export type RejectedObservation = {
  object_type: string; external_id: string; raw: z.infer<typeof rawSchema>;
  region: z.infer<typeof regionSchema> | null;
};

export function validatedObservation(input: { data: unknown; raw: unknown; inferred: SourceObservation["inferred"];
  license: string; attribution: string; licenseEvidence?: SourceObservation["licenseEvidence"] }): SourceObservation {
  return { place: fieldsSchema.parse(input.data), raw: rawSchema.parse(input.raw),
    inferred: input.inferred, license: input.license, attribution: input.attribution, licenseEvidence: input.licenseEvidence };
}

export function rejectedObservation(source: string, envelope: unknown): RejectedObservation | null {
  const record = z.object({ region: regionSchema.optional(), record: rawSchema }).safeParse(envelope);
  if (!record.success) return null;
  const raw = record.data.record;
  const external_id = source === "overture" ? z.uuid().safeParse(raw.id)
    : z.number().int().positive().safeParse(raw.id);
  const type = source === "overture" ? "place" : z.enum(["node","way","relation"]).safeParse(raw.type);
  if (!external_id.success || (typeof type !== "string" && !type.success)) return null;
  return { object_type: typeof type === "string" ? type : type.data,
    external_id: String(external_id.data), raw, region: record.data.region ?? null };
}

export type Counters = { processed: number; inserted: number; updated: number; skipped: number; failed: number; duplicates: number; closed: number };
export const emptyCounters = (): Counters => ({ processed: 0, inserted: 0, updated: 0, skipped: 0, failed: 0, duplicates: 0, closed: 0 });
type Run = { id: string; countryId: string; source: "osm" | "overture"; release: string };

export type ObservationDecision = {
  outcome: "inserted" | "updated" | "matched" | "unchanged" | "withheld";
  placeId?: string;
  areaId?: string;
  brandId?: string;
  published: boolean;
  reason?: string;
  match?: "provider_identity" | "physical_evidence";
};

type ProposedVenue = VenueIdentity & { id: string; countryId: string; areaId: string; brandId?: string };
type Identity = { source_id: string; object_type: string; external_id: string };

function separateEvidence(payload: unknown) {
  const result = rawSchema.safeParse(payload);
  const { enrichment, license_evidence: _, ...sourceRecord } = result.success ? result.data : {};
  const providers = rawSchema.safeParse(enrichment);
  return { sourceRecord, enrichment: providers.success ? providers.data : {} };
}

function evidence(raw: unknown): Pick<VenueIdentity,"entityId" | "branchRef" | "branch_name"> {
  const result = z.object({ tags: z.record(z.string(),z.string()).optional() }).safeParse(raw);
  const tags = result.success ? result.data.tags : undefined;
  const branchRef = cleanText(tags?.["ref:branch"], 80);
  const entityId = tags?.wikidata;
  return {
    entityId: entityId && /^Q[1-9]\d*$/.test(entityId) && entityId !== tags?.["brand:wikidata"] ? entityId : null,
    branch_name: cleanText(tags?.branch, 150),
    branchRef,
  };
}

const cellSize = .01;
const cell = (coordinate: number) => Math.floor(coordinate / cellSize);
const cellKey = (countryId: string, x: number, y: number) => `${countryId}:${x}:${y}`;
const nearbyPadding = (meters: number) => meters / 40000; // Conservative angular prefilter in Egypt.

/** Dry-run venues remain outside PostgreSQL and are visible to the next source. */
export class DryRunCatalog {
  private readonly cells = new Map<string, ProposedVenue[]>();

  beginBatch(): DryRunCatalogBatch {
    return new DryRunCatalogBatch(this);
  }

  add(venue: ProposedVenue) {
    const key = cellKey(venue.countryId, cell(venue.longitude), cell(venue.latitude));
    const entries = this.cells.get(key) ?? [];
    entries.push(venue);
    this.cells.set(key, entries);
  }

  nearby(venue: VenueIdentity, countryId: string, radius: number): ProposedVenue[] {
    const padding = nearbyPadding(radius);
    const found: ProposedVenue[] = [];
    for (let x = cell(venue.longitude - padding); x <= cell(venue.longitude + padding); x++) {
      for (let y = cell(venue.latitude - padding); y <= cell(venue.latitude + padding); y++) {
        for (const candidate of this.cells.get(cellKey(countryId, x, y)) ?? []) found.push(candidate);
      }
    }
    return found.filter(candidate => distanceMeters(venue,candidate) <= radius);
  }
}

export class DryRunCatalogBatch {
  private readonly pending = new DryRunCatalog();
  private readonly venues: ProposedVenue[] = [];
  constructor(private readonly parent: DryRunCatalog) {}

  add(venue: ProposedVenue) {
    this.venues.push(venue);
    this.pending.add(venue);
  }

  nearby(venue: VenueIdentity, countryId: string, radius: number) {
    return [...this.pending.nearby(venue,countryId,radius), ...this.parent.nearby(venue,countryId,radius)];
  }

  commit() {
    for (const venue of this.venues.splice(0)) this.parent.add(venue);
  }
}

async function stage(tx: Prisma.TransactionClient, run: Run, entry: {
  object_type: string; external_id: string; raw: Prisma.InputJsonObject;
}, fields: { status: "matched" | "imported" | "rejected" | "review"; reason?: string; matched_place_id?: string; matched_area_id?: string }) {
  const key = { run_id: run.id, source_id: run.source, object_type: entry.object_type, external_id: entry.external_id };
  await tx.place_import_candidates.upsert({
    where: { run_id_source_id_object_type_external_id: key },
    create: { ...key, ...fields, raw_payload: entry.raw },
    update: { ...fields, raw_payload: entry.raw },
  });
}

type Rejection = { record: RejectedObservation; reason: string };

// Flush consecutive rejections before the next accepted observation so that
// repeated provider identities retain stream order. Suppression decisions
// still require the canonical country and stale-version checks below.
export async function stageRejections(tx: Prisma.TransactionClient, run: Run, rows: Rejection[]) {
  if (!rows.length) return;
  const policy = await tx.place_eligibility_policies.findFirst({
    where: { country_id: run.countryId, is_active: true }, orderBy: { version: "desc" }, select: { version: true, rules: true },
  });
  const rules = policySchema.safeParse(policy?.rules);
  const staged = new Map<string, Rejection>();
  for (const { record, reason } of rows) {
    const key = record.object_type + ":" + record.external_id;
    const check = ["private_access","invalid_or_unmapped_osm","unmapped_overture_taxonomy"].includes(reason);
    const actual = check && rules.success ? providerPolicyIssue(run.source,record.raw,rules.data.prohibited) ?? reason : reason;
    if (policy && rules.success && (actual === "private_access" || actual === "prohibited_primary_source")) {
      const identity = { source_id:run.source,object_type:record.object_type,external_id:record.external_id };
      const known = await tx.place_sources.findUnique({
        where: { source_id_object_type_external_id: identity },
        select: { source_payload: true,places_ref: { select: { areas_ref: { select: { governorates_ref: {
          select: { country_id: true },
        } } } } } },
      });
      if (known && known.places_ref.areas_ref.governorates_ref.country_id === run.countryId &&
          !olderObservation(known.source_payload,record.raw)) {
        await suppressSource(tx,run.countryId,policy.version,identity,actual);
      }
    }
    staged.set(key, {record,reason:actual});
  }
  const batch = JSON.stringify([...staged.values()].map(({record,reason}) => ({
    object_type:record.object_type, external_id:record.external_id, raw:record.raw, reason,
  })));
  await tx.$executeRaw`
    WITH incoming AS (
      SELECT * FROM jsonb_to_recordset(${batch}::jsonb)
        AS r(object_type text, external_id text, raw jsonb, reason text)
    ), staged AS (
      INSERT INTO place_import_candidates(run_id,source_id,object_type,external_id,raw_payload,status,reason)
      SELECT ${run.id}::uuid,${run.source},object_type,external_id,raw,
        (CASE WHEN reason='mixed_or_ambiguous' THEN 'review' ELSE 'rejected' END)::place_import_candidates_status,reason
      FROM incoming
      ON CONFLICT (run_id,source_id,object_type,external_id) DO UPDATE
        SET status=excluded.status, reason=excluded.reason, raw_payload=excluded.raw_payload, updated_at=now()
    )
    UPDATE place_sources s SET last_seen_at=now(),missing_count=0
    FROM incoming i,places p,areas a,governorates g
    WHERE s.source_id=${run.source} AND s.object_type=i.object_type AND s.external_id=i.external_id
      AND p.id=s.place_id AND p.area_id=a.id AND a.governorate_id=g.id AND g.country_id=${run.countryId}::uuid`;
}

function olderObservation(previous: unknown, incoming: unknown) {
  const version = z.object({ version: z.number().int().nonnegative() });
  const oldVersion = version.safeParse(previous), newVersion = version.safeParse(incoming);
  return oldVersion.success && (!newVersion.success || oldVersion.data.version > newVersion.data.version);
}

async function suppressSource(tx: Prisma.TransactionClient, countryId: string, policyVersion: number,
  identity: { source_id: string; object_type: string; external_id: string }, reason: string) {
  const result = await tx.place_suppressions.createMany({ data: {
    country_id: countryId, ...identity, policy_version: policyVersion, reason,
    evidence: { decision: "source_policy" },
  }, skipDuplicates: true });
  if (result.count) await notifyCatalogChanged(tx);
}

async function findNearbyVenues(tx: Prisma.TransactionClient, venue: VenueIdentity, countryId: string, radius: number) {
  const padding = nearbyPadding(radius);
  const candidates = await tx.$queryRaw<Array<VenueIdentity & {id: string; source_payload: unknown}>>`
    WITH origin AS (SELECT ST_SetSRID(ST_MakePoint(${venue.longitude},${venue.latitude}),4326) AS point)
    SELECT p.id,p.name,p.name_ar,p.name_en,p.category_id,p.address,p.phone,p.website,p.branch_name,
      p.latitude,p.longitude,s.source_payload
    FROM places p
    JOIN areas a ON p.area_id=a.id
    JOIN governorates g ON a.governorate_id=g.id
    CROSS JOIN origin
    LEFT JOIN LATERAL (
      SELECT source_payload FROM place_sources
      WHERE place_id=p.id AND source_id='osm' AND source_status='active'
      ORDER BY first_seen_at ASC,object_type,external_id LIMIT 1
    ) s ON true
    WHERE g.country_id=${countryId}::uuid
      AND p.location && ST_Expand(origin.point,${padding}::double precision)
      AND ST_DWithin(p.location::geography,origin.point::geography,${radius}::double precision)
    ORDER BY p.location <-> origin.point,p.id LIMIT 501`;
  return candidates.map(({ source_payload, ...candidate }) => {
    const sourceEvidence = evidence(source_payload);
    return { ...candidate, ...sourceEvidence, branch_name: candidate.branch_name ?? sourceEvidence.branch_name };
  });
}

async function hasVenueSuppression(tx: Prisma.TransactionClient, placeId: string, countryId: string) {
  const [decision] = await tx.$queryRaw<Array<{ suppressed: boolean }>>`
    SELECT EXISTS (
      SELECT FROM place_suppressions suppression
      WHERE suppression.country_id=${countryId}::uuid AND suppression.is_active
        AND (suppression.place_id=${placeId}::uuid OR EXISTS (
          SELECT FROM place_sources source WHERE source.place_id=${placeId}::uuid
            AND (source.source_id,source.object_type,source.external_id) =
              (suppression.source_id,suppression.object_type,suppression.external_id)
        ))
    ) AS suppressed`;
  return decision?.suppressed === true;
}

const canonicalIsPublished = (place: Pick<places,"publication_status"|"eligibility_status"|"operational_status">) =>
  place.publication_status === "published" && place.eligibility_status === "eligible" &&
  (place.operational_status === "open" || place.operational_status === "unknown");

export async function commitObservation(
  tx: Prisma.TransactionClient, observation: SourceObservation, input: {
    run: Run | null; countryId: string; governorateId: string; maxDistance: number; counters: Counters;
    simulation?: DryRunCatalogBatch;
  },
): Promise<ObservationDecision> {
  const { run, countryId, governorateId, maxDistance, counters, simulation } = input;
  const { place, raw, license, attribution, licenseEvidence } = observation;
  // Curated branch creation and ingestion must perform duplicate lookup under the same lock.
  if (run) await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('places-branch-create'))`;
  const entry = { object_type: place.source_type, external_id: place.source_id, raw };
  const identity: Identity = { source_id: place.source, object_type: place.source_type, external_id: place.source_id };
  const existingSource = await tx.place_sources.findUnique({
    where: { source_id_object_type_external_id: identity }, include: {
      places_ref: { include: { areas_ref: { select: { governorates_ref: { select: { country_id: true } } } } } },
    },
  });
  let current: places | null | undefined = existingSource?.places_ref;
  const currentCountryId = existingSource?.places_ref.areas_ref.governorates_ref.country_id;
  const stale = olderObservation(existingSource?.source_payload,raw);
  const area = await locatePlaceArea(tx,{
    latitude: place.latitude, longitude: place.longitude,
    areaName: place.district ?? (place.area || undefined), governorateId,
    requireBoundary: true, lock: Boolean(run),
  });
  const policy = await tx.place_eligibility_policies.findFirst({
    where: { country_id: countryId, is_active: true }, orderBy: { version: "desc" },
  });
  const allowed = policySchema.safeParse(policy?.rules);
  const category = await tx.place_categories.findUnique({
    where: { id: place.category_id, is_active: true, category_groups_ref: { is_active: true } }, select: { id: true },
  });
  const suppression = await tx.place_suppressions.findFirst({ where: { country_id: countryId, is_active: true,
    OR: [{ source_id: place.source, object_type: place.source_type, external_id: place.source_id },
      ...(current ? [{ place_id: current.id }] : [])],
  }, select: { id: true } });
  const sourceIssue = allowed.success ? providerPolicyIssue(place.source,raw,allowed.data.prohibited) : null;
  const areaId = area?.country_id === countryId ? area.id : undefined;
  const withhold = async (reason: string, rejected = false): Promise<ObservationDecision> => {
    if (run) await stage(tx,run,entry,{ status: rejected ? "rejected" : "review", reason, matched_area_id: areaId });
    // A rejected or unverified observation can establish presence but never grants visibility.
    if (run && existingSource && currentCountryId === countryId) {
      await tx.place_sources.update({ where: { source_id_object_type_external_id: identity },
        data: { last_seen_at: new Date(), missing_count: 0 } });
    }
    counters.skipped++;
    return { outcome: "withheld", published: false, reason, areaId };
  };
  if (currentCountryId && currentCountryId !== countryId) return withhold("cross_country_source_identity");
  if (suppression || current?.eligibility_status === "excluded" || (current && await hasVenueSuppression(tx,current.id,countryId)))
    return withhold("suppressed_source",true);
  const prohibited = sourceIssue === "prohibited_primary_source" || sourceIssue === "private_access";
  if (sourceIssue && !stale) {
    if (run && policy && prohibited && current) await suppressSource(tx,countryId,policy.version,identity,sourceIssue);
    return withhold(sourceIssue,prohibited || sourceIssue === "irrelevant_activity");
  }
  if (!area || !areaId) return withhold("unverified_geography");
  if (!category || !policy || !allowed.success || !allowed.data.allowed_categories.includes(place.category_id))
    return withhold("ineligible_category");
  if (stale) return withhold("stale_source_observation");
  if (place.status === "unverified") return withhold("unverified_source_status");
  if (current && distanceMeters(place,current) > Math.max(250,maxDistance))
    return withhold("source_identity_relocation");

  if (!current && place.status === "permanently_closed") {
    return withhold("closed_source_without_a_matched_venue");
  }

  const physicalIdentity = { ...place, ...evidence(raw) };
  let placeId: string | undefined = current?.id;
  let match: ObservationDecision["match"] = placeId ? "provider_identity" : undefined;
  if (!placeId) {
    const nearby = await findNearbyVenues(tx,physicalIdentity,countryId,maxDistance);
    const proposals = simulation?.nearby(physicalIdentity,countryId,maxDistance) ?? [];
    const decisions = [...nearby, ...proposals].map(candidate => ({
      candidate, match: duplicateDecision(physicalIdentity,candidate,maxDistance),
    }));
    const matches = decisions.filter(item => item.match === "confirmed");
    if (matches.length > 1 || nearby.length > 500 || (!matches.length && decisions.some(item => item.match === "ambiguous")))
      return withhold("ambiguous_branch");
    placeId = matches[0]?.candidate.id;
    if (placeId) {
      counters.duplicates++;
      match = "physical_evidence";
      const planned = proposals.find(candidate => candidate.id === placeId);
      if (planned) {
        counters.skipped++;
        return { outcome: "matched", placeId, areaId: planned.areaId, brandId: planned.brandId, published: true, match };
      }
      current = await tx.places.findUnique({ where: { id: placeId } });
      if (!current) return withhold("matched_venue_disappeared");
      if (current.eligibility_status === "excluded" || await hasVenueSuppression(tx,current.id,countryId))
        return withhold("suppressed_match",true);
    }
  }

  const sourceOrder = placeId ? await tx.place_sources.findFirst({ where: {
    place_id: placeId,
    source_status: "active",
  }, orderBy: [{ first_seen_at: "asc" }, { source_id: "asc" }, { object_type: "asc" }, { external_id: "asc" }],
    select: { source_id: true, object_type: true, external_id: true } }) : null;
  const manualSource = placeId ? await tx.place_sources.findFirst({ where: { place_id: placeId, source_id: "manual" },
    select: { source_id: true } }) : null;
  const primary = !sourceOrder || (sourceOrder.source_id === identity.source_id &&
    sourceOrder.object_type === identity.object_type && sourceOrder.external_id === identity.external_id);
  const editable = !current || (!current.manually_managed && !manualSource);
  const controlsCanonical = editable && (!current || (primary && !!existingSource));
  const documentedStatus = place.status === "active"
    ? (place.source_tags.operating_status === "open" ? "open" : "unknown")
    : place.status;
  const previousOsm = z.object({ tags: z.record(z.string(),z.string()) }).safeParse(existingSource?.source_payload);
  const osmReopened = place.source === "osm" && place.status === "active" && previousOsm.success &&
    lifecycle(previousOsm.data.tags).status !== "active";
  const operational_status: operational_status = controlsCanonical && (documentedStatus !== "unknown" || osmReopened)
    ? documentedStatus : current?.operational_status ?? "unknown";
  const publication_status = operational_status === "permanently_closed" ? "archived" : "published";
  const eligibility_status = current?.eligibility_status ?? "eligible";
  const confirmedPublicationChange = controlsCanonical && eligibility_status === "eligible" &&
    (current?.publication_status === "published" || current?.operational_status === "permanently_closed");
  const value = (incoming: string | null, prior: string | null | undefined, fillOnly = false) =>
    (controlsCanonical && !fillOnly ? (incoming || prior) : (prior || incoming)) || null;
  const fields = {
    area_id: controlsCanonical ? area.id : current!.area_id,
    category_id: controlsCanonical ? category.id : current!.category_id,
    timezone: controlsCanonical ? area.timezone : current!.timezone,
    name: controlsCanonical ? place.name : current!.name,
    normalized_name: controlsCanonical ? normalizedName(place.name) : current!.normalized_name,
    name_ar: value(place.name_ar,current?.name_ar), name_en: value(place.name_en,current?.name_en),
    branch_name: current?.branch_name ?? physicalIdentity.branch_name,
    latitude: controlsCanonical ? place.latitude : current!.latitude,
    longitude: controlsCanonical ? place.longitude : current!.longitude,
    address: value(place.address,current?.address),
    normalized_address: normalizedName(value(place.address,current?.address) ?? "") || null,
    phone: value(place.phone,current?.phone,observation.enrichedFields?.includes("phone")),
    website: value(place.website,current?.website,observation.enrichedFields?.includes("website")),
    description: value(place.description,current?.description), operational_status,
    publication_status: confirmedPublicationChange ? publication_status : current?.publication_status ?? publication_status,
    eligibility_status, eligibility_policy_version: controlsCanonical ? policy.version : current!.eligibility_policy_version,
  } satisfies Omit<Prisma.placesUncheckedCreateInput,"brand_id">;
  const logBrand = async (code: string, details: Prisma.InputJsonObject) => {
    if (run) await tx.place_sync_logs.create({ data: { run_id: run.id, level: "warning",
      code, external_id: place.source_id, details } });
  };
  const existingBranch = current ? await tx.branch.findUnique({
    where: { place_id: current.id }, select: { brand_id: true },
  }) : null;
  const existingBrandId = existingBranch?.brand_id;
  let brandId = existingBrandId;
  if (editable && !brandId) brandId = await resolveBrand(tx,countryId,brandEvidence(raw),logBrand) ?? undefined;
  const changed = !current || (editable && (existingBrandId !== brandId ||
    Object.entries(fields).some(([key, val]) => !isDeepStrictEqual(current![key as keyof typeof fields], val))));
  const previousEvidence = separateEvidence(existingSource?.source_payload);
  const incomingEvidence = separateEvidence(raw);
  const enrichment = { ...previousEvidence.enrichment, ...incomingEvidence.enrichment };
  const sourcePayload: Prisma.InputJsonObject = {
    ...incomingEvidence.sourceRecord,
    ...(Object.keys(enrichment).length ? { enrichment } : {}),
    ...(licenseEvidence?.length ? { license_evidence: licenseEvidence } : {}),
  };
  const rawChanged = !isDeepStrictEqual(previousEvidence.sourceRecord,incomingEvidence.sourceRecord);

  if (changed) {
    if (current) counters.updated++; else counters.inserted++;
    if (current && current.operational_status !== operational_status &&
        (operational_status === "temporarily_closed" || operational_status === "permanently_closed")) counters.closed++;
    if (run) {
      const data = { ...fields, last_verified_at: new Date(),
        ...(controlsCanonical && { geography_verified_at: new Date() }) };
      const venue = current ? await tx.places.update({ where: { id: current.id },data }) : await tx.places.create({ data });
      placeId = venue.id;
      if (brandId && !existingBrandId) {
        // The venue write holds the row lock. Keep any membership set by a
        // curator between our initial read and the write.
        const concurrent = current ? await tx.branch.findUnique({
          where: { place_id: venue.id }, select: { brand_id: true },
        }) : null;
        if (concurrent) brandId = concurrent.brand_id;
        else await setPlaceBranch(tx, venue.id, brandId);
      }
      if (!current || current.operational_status !== operational_status) {
        await tx.place_status_history.create({ data: { place_id: venue.id, run_id: run.id,
          old_status: current?.operational_status, new_status: operational_status, reason: "source_observation",
          evidence: { source_id: identity.source_id, external_id: identity.external_id },
        } });
      }
      if (!current || current.eligibility_status !== eligibility_status) {
        await tx.place_eligibility_history.create({ data: { place_id: venue.id, country_id: countryId,
          policy_version: policy.version, previous_status: current?.eligibility_status, new_status: eligibility_status,
          reason: "normalized_source_policy",
        } });
      }
    }
  } else counters.skipped++;
  const published = canonicalIsPublished(changed || !current ? fields : current);
  const outcome = changed ? current ? "updated" : "inserted" : existingSource ? "unchanged" : "matched";
  if (!run) {
    placeId ??= `proposed:${identity.source_id}:${identity.object_type}:${identity.external_id}`;
    if (simulation && !current && published) simulation.add({ ...physicalIdentity, id: placeId,countryId,areaId,brandId });
    return { outcome, placeId, areaId: fields.area_id, brandId, published, match };
  }
  if (!placeId) throw new Error("Observation was committed without a venue identifier");
  const refreshPrimaryAncillary = rawChanged || !current || current.category_id !== fields.category_id;
  if (controlsCanonical && (refreshPrimaryAncillary || observation.enrichedFields?.includes("opening_hours")))
    await writeAncillary(tx,observation,placeId,refreshPrimaryAncillary);

  await tx.place_sources.upsert({
    where: { source_id_object_type_external_id: identity },
    create: { ...identity, place_id: placeId, license, attribution: attribution.slice(0,1000),
      source_status: "active", source_release: run.release, source_payload: sourcePayload,
      match_confidence: match === "physical_evidence" ? .95 : null,
      source_url: place.source === "osm" ? `https://www.openstreetmap.org/${place.source_type}/${place.source_id}` : null },
    update: { source_release: run.release, source_payload: sourcePayload, license, attribution: attribution.slice(0,1000),
      source_status: "active", last_seen_at: new Date(), missing_count: 0 },
  });
  await stage(tx,run,entry,{
    status: outcome === "inserted" ? "imported" : "matched",
    matched_place_id: placeId, matched_area_id: fields.area_id,
  });
  return { outcome, placeId, areaId: fields.area_id, brandId, published, match };
}

async function writeAncillary(
  tx: Prisma.TransactionClient, observation: SourceObservation, placeId: string, refreshPrimary: boolean,
) {
  const { place, inferred, raw } = observation;
  const source = place.source;
  if (refreshPrimary) {
    await tx.place_vibes.deleteMany({ where: { place_id: placeId, source } });
    const activeVibes = new Set((await tx.vibes.findMany({ where: { is_active: true, id: { in: inferred.map(v => v.id) } },
      select: { id: true } })).map(v => v.id));
    await tx.place_vibes.createMany({ data: inferred.filter(v => activeVibes.has(v.id)).map(v => ({
      place_id: placeId, vibe_id: v.id, source, confidence: v.confidence, evidence: { reason: v.evidence },
    })), skipDuplicates: true });
  }
  const hours = parseHours(place.opening_hours, true);
  const currentHours = observation.enrichedFields?.includes("opening_hours") && hours.rows.length ?
    await tx.place_opening_days.findFirst({ where: { place_id: placeId }, select: { weekday: true } }) : null;
  if (!currentHours && hours.supported && hours.rows.length) {
    await tx.place_opening_days.deleteMany({ where: { place_id: placeId, source } });
    for (const row of hours.rows) {
      const day = await tx.place_opening_days.createMany({ data: {
        place_id: placeId, weekday: row.day, day_status: row.is_closed ? "closed" : "open", source,
      }, skipDuplicates: true });
      if (day.count && row.opens_at && row.closes_at) await tx.place_opening_intervals.create({ data: {
        place_id: placeId, weekday: row.day, opens_at: row.opens_at, closes_at: row.closes_at,
        closes_next_day: row.closes_at <= row.opens_at || row.closes_next_day === true,
      } });
    }
  }
  const tags = z.record(z.string(), z.string()).safeParse(raw.tags);
  const prices = source === "osm" && tags.success ? sourcePrices(tags.data) : [];
  if (refreshPrimary && prices.length) {
    await tx.place_prices.deleteMany({ where: { place_id: placeId, source } });
    await tx.place_prices.createMany({ data: prices.map(price => ({
      ...price, place_id: placeId, source, pricing_unit: "admission",
    })) });
  }
}
