import { isDeepStrictEqual } from "node:util";
import { Prisma, type operational_status } from "@prisma/client";
import { z } from "zod";
import { brandEvidence, resolveBrand } from "./brand-resolution.js";
import { duplicateMatch, normalizedName } from "./import-normalization.js";
import { locatePlaceArea } from "./branch-write.js";
import { notifyCatalogChanged } from "./catalog-notifications.js";
import { parseHours, sourcePrices } from "./import-ancillary.js";
import type { PlaceVibeClassifier } from "./place-vibe-classifier.js";

const fieldsSchema = z.object({
  source: z.enum(["osm","overture"]), source_type: z.string().max(64), source_id: z.string().max(160),
  source_region: z.enum(["EG-C","EG-GZ"]),
  name: z.string().max(200), name_en: z.string().max(200).nullable(), name_ar: z.string().max(200).nullable(),
  latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180),
  category_id: z.string().max(64), district: z.string().nullable(), area: z.string(), opening_hours: z.string().nullable(),
  address: z.string().max(1000).nullable(), description: z.string().nullable(), phone: z.string().max(100).nullable(),
  website: z.string().max(2048).nullable(), status: z.enum(["active","temporarily_closed","permanently_closed","unverified"]),
  source_tags: z.record(z.string(), z.json()),
});
const rawSchema = z.record(z.string(), z.json());
const regionSchema = z.enum(["EG-C","EG-GZ"]);
const policySchema = z.object({ allowed_categories: z.array(z.string()), prohibited: z.array(z.string()).default([]) });

function providerPolicyIssue(record: SourceObservation, prohibitedTerms: string[]) {
  const banned = new Set(prohibitedTerms.map(value => normalizedName(value)));
  const prohibited = (value: unknown) => typeof value === "string" && banned.has(normalizedName(value));
  const currentName = normalizedName(record.place.name);
  const namedForProhibitedUse = banned.has(currentName) ||
    ["بار", "حانة", "خمارة", "ملهى ليلي", "كازينو"].includes(currentName);
  const osm = z.record(z.string(),z.string()).safeParse(record.raw.tags);
  if (record.place.source === "osm" && osm.success) {
    const tags = osm.data;
    if (prohibited(tags.amenity) || prohibited(tags.shop) || prohibited(tags.leisure)) return "prohibited_primary_source";
    if (namedForProhibitedUse || Object.entries(tags).some(([key,value]) =>
      (prohibited(key) || key === "drink:alcohol") && ["yes","true","1"].includes(value))) return "mixed_or_ambiguous";
  } else if (record.place.source === "overture") {
    const taxonomy = z.object({ primary:z.string().optional(), hierarchy:z.array(z.string()).optional(),
      alternates:z.array(z.string()).optional() }).safeParse(record.raw.taxonomy ?? {});
    if (prohibited(record.raw.basic_category) || (taxonomy.success &&
      [taxonomy.data.primary,...(taxonomy.data.hierarchy ?? [])].some(prohibited))) return "prohibited_primary_source";
    if (namedForProhibitedUse || (taxonomy.success && (taxonomy.data.alternates ?? []).some(prohibited))) return "mixed_or_ambiguous";
  }
  return null;
}

export type SourceObservation = {
  place: z.infer<typeof fieldsSchema>;
  raw: z.infer<typeof rawSchema>;
  inferred: ReturnType<PlaceVibeClassifier["classify"]>;
  license: string;
  attribution: string;
};

export type RejectedObservation = {
  object_type: string; external_id: string; raw: z.infer<typeof rawSchema>;
  region: z.infer<typeof regionSchema> | null;
};

export function validatedObservation(input: { data: unknown; raw: unknown; inferred: SourceObservation["inferred"];
  license: string; attribution: string }): SourceObservation {
  return { place: fieldsSchema.parse(input.data), raw: rawSchema.parse(input.raw),
    inferred: input.inferred, license: input.license, attribution: input.attribution };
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

export async function stageRejected(tx: Prisma.TransactionClient, run: Run, record: RejectedObservation, reason: string) {
  await stage(tx,run,record,{ status: "rejected",reason });
  if (reason === "private_access") {
    const policy = await tx.place_eligibility_policies.findFirst({ where: { country_id: run.countryId,is_active:true },
      orderBy: { version: "desc" }, select: { version:true } });
    if (policy) await suppressSource(tx,run.countryId,policy.version,{source_id:run.source,
      object_type:record.object_type,external_id:record.external_id},reason);
  }
  // A seen provider identity with an untrusted payload is never an absence.
  await tx.place_sources.updateMany({ where: {
    source_id: run.source, object_type: record.object_type, external_id: record.external_id,
    places_ref: { areas_ref: { governorates_ref: { country_id: run.countryId } } },
  }, data: { last_seen_at: new Date(), missing_count: 0 } });
}

async function suppressSource(tx: Prisma.TransactionClient, countryId: string, policyVersion: number,
  identity: { source_id: string; object_type: string; external_id: string }, reason: string) {
  const result = await tx.place_suppressions.createMany({ data: {
    country_id: countryId, ...identity, policy_version: policyVersion, reason,
    evidence: { decision: "source_policy" },
  }, skipDuplicates: true });
  if (result.count) await notifyCatalogChanged(tx);
}

export async function commitObservation(
  tx: Prisma.TransactionClient, observation: SourceObservation, input: {
    run: Run | null; countryId: string; governorateId: string; maxDistance: number; counters: Counters;
  },
) {
  const { run, countryId, governorateId, maxDistance, counters } = input;
  const { place, raw, license, attribution } = observation;
  const entry = { object_type: place.source_type, external_id: place.source_id, raw };
  const identity = { source_id: place.source, object_type: place.source_type, external_id: place.source_id };
  const existingSource = await tx.place_sources.findUnique({
    where: { source_id_object_type_external_id: identity }, include: {
      places_ref: { include: { areas_ref: { select: { governorates_ref: { select: { country_id: true } } } } } },
    },
  });
  const current = existingSource?.places_ref;
  const area = await locatePlaceArea(tx,{
    latitude: place.latitude, longitude: place.longitude,
    areaName: place.district ?? (place.area || undefined), governorateId,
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
  const sourceIssue = allowed.success ? providerPolicyIssue(observation,allowed.data.prohibited) : null;
  const issue = suppression ? "suppressed_source" : sourceIssue ??
    (
    !area || area.country_id !== countryId ? "unverified_geography" :
    !category || !policy || !allowed.success || !allowed.data.allowed_categories.includes(place.category_id) ? "ineligible_category" :
    current && current.areas_ref.governorates_ref.country_id !== countryId ? "cross_country_source_identity" :
    place.status === "unverified" ? "unverified_source_status" : null
    );
  if (issue || !area || !policy || !category) {
    const prohibited = issue === "prohibited_primary_source";
    if (run && policy && prohibited && !suppression) await suppressSource(tx,countryId,policy.version,identity,issue);
    if (run) await stage(tx,run,entry,{ status: suppression || prohibited ? "rejected" : "review",
      reason: issue ?? "unverified", matched_area_id: area?.country_id === countryId ? area.id : undefined });
    // A rejected or unverified observation can establish presence but never grants visibility.
    if (run && existingSource && current?.areas_ref.governorates_ref.country_id === countryId) {
      await tx.place_sources.update({ where: { source_id_object_type_external_id: identity },
        data: { last_seen_at: new Date(), missing_count: 0 } });
    }
    counters.skipped++;
    return;
  }

  if (!current && place.status === "permanently_closed") {
    if (run) await stage(tx,run,entry,{ status: "review", reason: "closed_source_without_a_matched_venue", matched_area_id: area.id });
    counters.skipped++;
    return;
  }

  let placeId = current?.id;
  if (!placeId) {
    const padding = maxDistance / 80000 * 2;
    const nearby = await tx.places.findMany({ where: { area_id: area.id,
      latitude: { gte: place.latitude - padding, lte: place.latitude + padding },
      longitude: { gte: place.longitude - padding, lte: place.longitude + padding },
    }, take: 501 });
    const matches = nearby.filter(candidate => duplicateMatch(place,candidate,maxDistance));
    if (matches.length > 1 || nearby.length > 500) {
      if (run) await stage(tx,run,entry,{ status: "review", reason: "ambiguous_branch", matched_area_id: area.id });
      counters.skipped++;
      return;
    }
    placeId = matches[0]?.id;
    if (placeId) counters.duplicates++;
  }

  const sourceVersion = z.object({ version: z.number().optional() });
  const oldVersion = sourceVersion.safeParse(existingSource?.source_payload);
  const newVersion = sourceVersion.safeParse(raw);
  const stale = oldVersion.success && (oldVersion.data.version ?? 0) > (newVersion.success ? newVersion.data.version ?? 0 : 0);
  const sourceOrder = placeId ? await tx.place_sources.findFirst({ where: {
    place_id: placeId,
    source_status: "active",
  }, orderBy: [{ first_seen_at: "asc" }, { source_id: "asc" }, { object_type: "asc" }, { external_id: "asc" }],
    select: { source_id: true, object_type: true, external_id: true } }) : null;
  const primary = !sourceOrder || (sourceOrder.source_id === identity.source_id &&
    sourceOrder.object_type === identity.object_type && sourceOrder.external_id === identity.external_id);
  const editable = !placeId || (current && !current.manually_managed && current.eligibility_status !== "excluded" && primary && !stale);
  const operational_status: operational_status = place.status === "active"
    ? (place.source_tags.operating_status === "open" ? "open" : "unknown")
    : place.status === "unverified" ? "unknown" : place.status;
  const publication_status = operational_status === "permanently_closed" ? "archived" : "published";
  const eligibility_status = current?.eligibility_status === "review_pending" && existingSource?.source_status !== "missing"
    ? "review_pending" : "eligible";
  const fields = {
    area_id: area.id, category_id: category.id, timezone: area.timezone,
    name: place.name, normalized_name: normalizedName(place.name), name_ar: place.name_ar, name_en: place.name_en,
    latitude: place.latitude, longitude: place.longitude, address: place.address,
    normalized_address: place.address ? normalizedName(place.address) : null, phone: place.phone, website: place.website,
    description: place.description, operational_status,
    publication_status: eligibility_status === "review_pending" ? "review" : publication_status,
    eligibility_status, eligibility_policy_version: policy.version,
  } satisfies Omit<Prisma.placesUncheckedCreateInput,"brand_id">;
  const changed = !current || Object.entries(fields).some(([key, value]) =>
    !isDeepStrictEqual(Object.fromEntries(Object.entries(current))[key], value)) ||
    !isDeepStrictEqual(existingSource?.source_payload, raw);

  if (editable && changed) {
    if (current) counters.updated++; else counters.inserted++;
    if (current && current.operational_status !== operational_status &&
        (operational_status === "temporarily_closed" || operational_status === "permanently_closed")) counters.closed++;
    if (run) {
      const log = (code: string, details: Prisma.InputJsonObject) => tx.place_sync_logs.create({ data: {
        run_id: run.id, level: "warning", code, external_id: place.source_id, details,
      } }).then(() => undefined);
      const brand_id = current?.brand_id ?? await resolveBrand(tx, countryId, brandEvidence(raw), log,
        [place.name,place.name_en,place.name_ar].filter((name): name is string => !!name));
      const data = { ...fields, brand_id, geography_verified_at: new Date(), last_verified_at: new Date() };
      const venue = current ? await tx.places.update({ where: { id: current.id },data }) : await tx.places.create({ data });
      placeId = venue.id;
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
      await writeAncillary(tx,observation,venue.id);
    }
  } else counters.skipped++;
  if (!run || !placeId) return;

  if (!stale) await tx.place_sources.upsert({
    where: { source_id_object_type_external_id: identity },
    create: { ...identity, place_id: placeId, license, attribution: attribution.slice(0,1000),
      source_status: "active", source_release: run.release, source_payload: raw },
    update: { source_release: run.release, source_payload: raw, license, attribution: attribution.slice(0,1000),
      source_status: "active", last_seen_at: new Date(), missing_count: 0 },
  });
  await stage(tx,run,entry,{
    status: editable && changed ? (current ? "matched" : "imported") : "matched",
    matched_place_id: placeId, matched_area_id: area.id, ...(stale ? { reason: "stale_source_observation" } : {}),
  });
}

async function writeAncillary(tx: Prisma.TransactionClient, observation: SourceObservation, placeId: string) {
  const { place, inferred, raw } = observation;
  const source = place.source;
  await tx.place_vibes.deleteMany({ where: { place_id: placeId, source } });
  const activeVibes = new Set((await tx.vibes.findMany({ where: { is_active: true, id: { in: inferred.map(v => v.id) } },
    select: { id: true } })).map(v => v.id));
  await tx.place_vibes.createMany({ data: inferred.filter(v => activeVibes.has(v.id)).map(v => ({
    place_id: placeId, vibe_id: v.id, source, confidence: v.confidence, evidence: { reason: v.evidence },
  })), skipDuplicates: true });
  await tx.place_opening_days.deleteMany({ where: { place_id: placeId, source } });
  const hours = parseHours(place.opening_hours, true);
  if (hours.supported) {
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
  await tx.place_prices.deleteMany({ where: { place_id: placeId, source } });
  const tags = z.record(z.string(), z.string()).safeParse(raw.tags);
  if (source === "osm" && tags.success) await tx.place_prices.createMany({ data: sourcePrices(tags.data).map(price => ({
    ...price, place_id: placeId, source, pricing_unit: "admission",
  })) });
}
