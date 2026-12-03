import { createHash } from "node:crypto";
import sharp from "sharp";
import { z } from "zod";
import { CatalogImageResponseError, downloadCatalogImage } from "../media/catalog-image-source.js";
import type { SourceObservation } from "./import-store.js";
import { cleanText, normalizedName, normalizedPhone, safeWebsite } from "./import-normalization.js";
import { EnrichmentBudgetReached, PlaceEnrichmentClient } from "./place-enrichment-client.js";
import {
  checkCommonsImage, closeToBranch, commonsFileTitle, commonsImageHosts, commonsImageTypes,
  maxCommonsImageBytes, type ImageBranch, type PlaceImageWithdrawal, type VerifiedPlaceImage,
} from "./place-image-verification.js";
export { writePlaceEnrichment } from "./place-image-write.js";

export type AuxiliaryProvider = "overpass" | "wikidata";
type EnrichmentOptions = { photos: boolean; enrich: readonly AuxiliaryProvider[]; requestLimit?: number; signal?: AbortSignal };
type AuxiliaryEvidence = {
  overpass?: { id: string; type: string; version: number; timestamp: string; license: "ODbL-1.0"; tags: Record<string,string> };
  wikidata?: { id: string; revision: number; license: "CC0-1.0"; types: string[]; website?: string };
};
export type PlaceEnrichmentResult = { images: VerifiedPlaceImage[]; withdrawals?: PlaceImageWithdrawal[];
  diagnostics: Record<string, number>; evidence: AuxiliaryEvidence };

export function supplementPlaceObservation(observation: SourceObservation, result: PlaceEnrichmentResult): SourceObservation {
  const { overpass, wikidata } = result.evidence;
  if (!overpass && !wikidata) return observation;
  const sourceTags = overpass?.tags;
  const website = safeWebsite(sourceTags?.["contact:website"] ?? sourceTags?.website);
  const place = { ...observation.place,
    phone: observation.place.phone ?? normalizedPhone(sourceTags?.["contact:phone"] ?? sourceTags?.phone),
    website: observation.place.website ?? website ?? safeWebsite(wikidata?.website),
    opening_hours: observation.place.opening_hours ?? cleanText(sourceTags?.opening_hours),
  };
  const enrichedFields = (["phone", "website", "opening_hours"] as const).filter(field => place[field] !== observation.place[field]);
  return { ...observation, place, enrichedFields, raw: { ...observation.raw, enrichment: {
    ...(overpass ? { overpass } : {}),
    ...(wikidata ? { wikidata: { id: wikidata.id, revision: wikidata.revision, types: wikidata.types,
      license: wikidata.license, ...(wikidata.website ? { website: wikidata.website } : {}) } } : {}),
  } } };
}

const wikidataId = z.string().regex(/^Q[1-9][0-9]{0,15}$/);
const tags = z.record(z.string(), z.string());
const point = z.object({ latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180) });
const osmPoint = z.object({ lat: z.number().min(-90).max(90), lon: z.number().min(-180).max(180) });
const osmType = z.enum(["node", "way", "relation"]);
const overpassElement = z.object({
  type: osmType, id: z.number().int().positive(), version: z.number().int().positive(),
  timestamp: z.iso.datetime(), tags, lat: z.number().optional(), lon: z.number().optional(), center: osmPoint.optional(),
});
const overpassResponse = z.object({
  elements: z.array(z.unknown()), remark: z.undefined(), osm3s: z.object({ timestamp_osm_base: z.iso.datetime() }),
});
const wikibaseResponse = z.object({ entities: z.record(z.string(), z.unknown()) });
const commonsPages = z.object({ query: z.object({ pages: z.array(z.object({ pageid: z.number().optional(), title: z.string() }).passthrough()) }) });
const categoryFiles = z.object({ query: z.object({ categorymembers: z.array(z.object({ title: z.string() })) }), continue: z.unknown() });
const openverseResults = z.object({ results: z.array(z.object({ foreign_landing_url: z.string().nullish() })), next: z.string().nullish() });
const wikidataEntity = z.object({
  lastrevid: z.number().int().positive(), labels: z.record(z.string(), z.object({ value: z.string() })).default({}),
  claims: z.record(z.string(), z.array(z.object({ rank: z.string(), mainsnak: z.object({
    datavalue: z.object({ value: z.unknown() }).optional(),
  }) }))).default({}),
});

function api(host: "commons.wikimedia.org" | "www.wikidata.org", params: Record<string,string>) {
  const url = new URL(`https://${host}/w/api.php`);
  url.search = new URLSearchParams({ ...params, format: "json", formatversion: "2", maxlag: "5" }).toString();
  return url;
}

function note(result: PlaceEnrichmentResult, code: string) {
  result.diagnostics[code] = (result.diagnostics[code] ?? 0) + 1;
}

function fail(result: PlaceEnrichmentResult, error: unknown, provider: string, signal?: AbortSignal) {
  signal?.throwIfAborted();
  note(result, `${provider}_${error instanceof EnrichmentBudgetReached ? "budget_deferred" : "unavailable"}`);
}

function categoryTitle(value: string | undefined) {
  return value && /^Category:[^#|[\]{}<>\x00-\x1f/]{1,250}$/.test(value) ? value : undefined;
}

async function discoverTitles(client: PlaceEnrichmentClient, input: {
  category?: string; names: string[]; address?: string | null; signal?: AbortSignal; result: PlaceEnrichmentResult;
}) {
  const titles = new Set<string>();
  function add(title: string) {
    const normalized = commonsFileTitle(title);
    if (normalized) titles.add(normalized);
  }
  if (input.category) {
    try {
      const response = categoryFiles.parse(await client.json(api("commons.wikimedia.org", {
        action: "query", list: "categorymembers", cmtitle: input.category, cmtype: "file", cmlimit: "20",
      })));
      response.query.categorymembers.forEach(item => add(item.title));
      if (response.continue) note(input.result, "commons_category_more_leads");
    } catch (error) { fail(input.result, error, "commons_category", input.signal); }
  }
  if (!titles.size && process.env.PLACES_OPENVERSE_DISCOVERY === "1") {
    // Openverse is a discovery index. Only original Commons file pages enter verification.
    for (const name of input.names) {
      try {
        const url = new URL("https://api.openverse.org/v1/images/");
        url.search = new URLSearchParams({ q: `${name} ${input.address ?? ""}`.trim().slice(0, 230),
          page_size: "10", category: "photograph", license_type: "commercial", mature: "false" }).toString();
        const response = openverseResults.parse(await client.json(url, { interval: 3000 }));
        response.results.forEach(item => { if (item.foreign_landing_url) add(item.foreign_landing_url); });
        if (response.next) note(input.result, "openverse_more_leads");
      } catch (error) { fail(input.result, error, "openverse", input.signal); }
    }
  }
  return titles;
}

const identityKey = (type: string, id: number | string) => `${type}:${id}`;
const rawTags = (observation: SourceObservation) => {
  const parsed = tags.safeParse(observation.raw.tags);
  return parsed.success ? parsed.data : {};
};

function osmIdentity(observation: SourceObservation) {
  const { place } = observation;
  const type = osmType.safeParse(place.source_type);
  return place.source === "osm" && type.success && /^[1-9][0-9]{0,14}$/.test(place.source_id)
    ? { type: type.data, id: place.source_id } : null;
}

async function targetedOverpass(client: PlaceEnrichmentClient, identities: NonNullable<ReturnType<typeof osmIdentity>>[]) {
  const targets = [...new Map(identities.map(row => [identityKey(row.type, row.id), row])).values()];
  const found = new Map<string,z.infer<typeof overpassElement>>();
  const endpoint = URL.parse(process.env.OSM_OVERPASS_URL?.trim() || process.env.OSM_OVERPASS_URLS?.split(",")[0]?.trim() ||
    "https://overpass-api.de/api/interpreter");
  if (!endpoint || endpoint.protocol !== "https:" || endpoint.username || endpoint.password || endpoint.hash) {
    throw new Error("Invalid targeted Overpass endpoint");
  }
  // Explicit OSM objects only. No area scans or unrestricted public bulk extraction.
  for (let offset = 0; offset < targets.length; offset += 40) {
    const group = targets.slice(offset, offset + 40);
    const selectors = osmType.options.map(type => {
      const ids = group.filter(row => row.type === type).map(row => row.id);
      return ids.length ? `${type}(id:${ids.join(",")});` : "";
    }).join("");
    const requested = new Set(group.map(row => identityKey(row.type, row.id)));
    const data = `[out:json][timeout:12][maxsize:16777216];(${selectors});out meta center;`;
    const body = await client.json(endpoint, { interval: Math.max(3000, Number(process.env.OSM_REQUEST_INTERVAL_MS) || 0),
      init: { method: "POST", body: new URLSearchParams({ data }) } });
    const response = overpassResponse.parse(body);
    const age = Date.now() - Date.parse(response.osm3s.timestamp_osm_base);
    if (age > 48 * 3600000 || age < -3600000) throw new Error("Stale targeted Overpass response");
    for (const raw of response.elements) {
      const item = overpassElement.safeParse(raw);
      if (!item.success) continue;
      const key = identityKey(item.data.type, item.data.id);
      if (requested.has(key)) found.set(key, item.data);
    }
  }
  return found;
}

function sourceNames(observation: SourceObservation) {
  const place = observation.place;
  return new Set([place.name, place.name_ar, place.name_en].filter((name): name is string => !!name).map(normalizedName));
}

function wikidataDetails(raw: unknown, id: string, observation: SourceObservation) {
  const result = wikidataEntity.safeParse(raw);
  if (!result.success) return null;
  const entity = result.data;
  const values = (property: string) => (entity.claims[property] ?? [])
    .filter(item => item.rank !== "deprecated").map(item => item.mainsnak.datavalue?.value);
  const positions = values("P625");
  const located = point.extend({ globe: z.string().regex(/^https?:\/\/www\.wikidata\.org\/entity\/Q2$/) })
    .safeParse(positions.length === 1 ? positions[0] : undefined);
  if (!located.success || !closeToBranch(located.data, observation.place)) return null;
  const names = sourceNames(observation);
  if (!Object.values(entity.labels).some(label => names.has(normalizedName(label.value)))) return null;
  const types = values("P31").flatMap(value => {
    const parsed = z.object({ id: wikidataId }).safeParse(value);
    return parsed.success ? [parsed.data.id] : [];
  });
  const imageTitles = values("P18").flatMap(value => {
    const title = typeof value === "string" ? commonsFileTitle(`File:${value}`) : null;
    return title ? [title] : [];
  });
  const website = values("P856").find((value): value is string => {
    const url = typeof value === "string" && value.length <= 2048 ? URL.parse(value) : null;
    return !!url && ["https:", "http:"].includes(url.protocol) && !url.username && !url.password;
  });
  const identity = osmIdentity(observation);
  const property = identity && { node: "P11693", way: "P10689", relation: "P402" }[identity.type];
  const exactVenue = property && identity && values(property).length === 1 && values(property)[0] === identity.id;
  const evidence = { id, revision: entity.lastrevid, types, website, license: "CC0-1.0" as const };
  return { evidence, imageTitles, exactVenue };
}

function matchesDigest(actual: string, expected: string) {
  return actual === expected || (BigInt(`0x${actual}`).toString(36) === expected.replace(/^0+(?=.)/, ""));
}

export function createPlaceEnrichment(options: EnrichmentOptions, downloadImage = downloadCatalogImage) {
  const client = new PlaceEnrichmentClient(options.requestLimit ?? Number(process.env.PLACES_ENRICHMENT_REQUEST_LIMIT ?? 120), options.signal);

  async function prepare(observations: readonly SourceObservation[]): Promise<PlaceEnrichmentResult[]> {
    const rows = observations.map(observation => ({ observation, tags: rawTags(observation),
      identity: osmIdentity(observation), result: { images: [], diagnostics: {}, evidence: {} } as PlaceEnrichmentResult }));
    if (!rows.length || (!options.photos && !options.enrich.length)) return rows.map(row => row.result);

    if (options.enrich.includes("overpass")) {
      const targeted = rows.filter(row => row.identity && (!row.observation.place.website || !row.observation.place.phone || !row.tags.wikidata));
      try {
        const data = await targetedOverpass(client, targeted.map(row => row.identity!));
        for (const row of targeted) {
          const item = data.get(identityKey(row.identity!.type, row.identity!.id));
          const position = osmPoint.safeParse(item?.center ?? { lat: item?.lat, lon: item?.lon });
          if (!item || !position.success || !closeToBranch(row.observation.place, { latitude: position.data.lat, longitude: position.data.lon })) {
            note(row.result, "overpass_identity_unverified");
            continue;
          }
          row.result.evidence.overpass = { id: String(item.id), type: item.type, timestamp: item.timestamp,
            version: item.version, tags: item.tags, license: "ODbL-1.0" };
          // Existing source tags take precedence. Overpass and the bulk extract share one OSM identity.
          row.tags = { ...item.tags, ...row.tags };
          note(row.result, "overpass_verified");
        }
      } catch (error) { for (const row of targeted) fail(row.result, error, "overpass", options.signal); }
    }

    const leads = rows.map(row => ({ ...row, titles: new Set<string>(), venueId: undefined as string | undefined }));
    if (options.enrich.includes("wikidata")) {
      const linked = leads.flatMap(row => {
        const parsed = wikidataId.safeParse(row.tags.wikidata ?? row.observation.raw.wikidata);
        return parsed.success && parsed.data !== row.tags["brand:wikidata"] ? [{ row, id: parsed.data }] : [];
      });
      const ids = [...new Set(linked.map(link => link.id))];
      for (let offset = 0; offset < ids.length; offset += 30) {
        const group = ids.slice(offset, offset + 30);
        const members = linked.filter(link => group.includes(link.id));
        try {
          const data = wikibaseResponse.parse(await client.json(api("www.wikidata.org", {
            action: "wbgetentities", ids: group.join("|"), props: "info|labels|claims", languages: "ar|en",
          })));
          for (const { row, id } of members) {
            const details = wikidataDetails(data.entities[id], id, row.observation);
            if (!details) { note(row.result, "wikidata_identity_unverified"); continue; }
            row.result.evidence.wikidata = details.evidence;
            if (details.exactVenue) row.venueId = id;
            details.imageTitles.forEach(title => row.titles.add(title));
            note(row.result, "wikidata_verified");
          }
        } catch (error) { for (const { row } of members) fail(row.result, error, "wikidata", options.signal); }
      }
    }

    if (!options.photos) return rows.map(row => row.result);
    for (const row of leads) {
      for (const lead of [row.tags.wikimedia_commons, row.tags.image]) {
        const title = lead ? commonsFileTitle(lead) : null;
        if (title) row.titles.add(title);
      }
      if (!row.titles.size) {
        const place = row.observation.place;
        const names = [...new Set([place.name_ar, place.name_en, place.name].filter((name): name is string => !!name))];
        const found = await discoverTitles(client, { category: categoryTitle(row.tags.wikimedia_commons), names,
          address: place.address, signal: options.signal, result: row.result });
        found.forEach(title => row.titles.add(title));
      }
      if (!row.titles.size) note(row.result, "image_no_exact_lead");
    }

    const titles = [...new Set(leads.flatMap(row => [...row.titles]))];
    for (let offset = 0; offset < titles.length; offset += 10) {
      const group = titles.slice(offset, offset + 10);
      const members = leads.filter(row => group.some(title => row.titles.has(title)));
      try {
        const pages = commonsPages.parse(await client.json(api("commons.wikimedia.org", {
          action: "query", prop: "imageinfo", iiprop: "url|size|mime|sha1|extmetadata",
          iiextmetadatafilter: "Artist|Attribution|LicenseShortName|LicenseUrl|Restrictions|DeletionReason", titles: group.join("|"),
        }))).query.pages;
        const present = pages.filter(page => page.pageid && page.pageid > 0);
        const statements = present.length ? wikibaseResponse.parse(await client.json(api("commons.wikimedia.org", {
          action: "wbgetentities", ids: present.map(page => `M${page.pageid}`).join("|"), props: "claims",
        }))).entities : {};
        for (const page of pages) {
          const title = commonsFileTitle(page.title);
          const candidates = members.filter(row => title && row.titles.has(title));
          const entity = z.object({ statements: z.unknown() }).safeParse(statements[`M${page.pageid}`]);
          for (const row of candidates) {
            note(row.result, "image_candidate");
            const branch: ImageBranch = { ...row.identity, latitude: row.observation.place.latitude,
              longitude: row.observation.place.longitude, wikidataId: row.venueId };
            const decision = checkCommonsImage(page, entity.success ? entity.data.statements : null, branch);
            if (decision.status !== "approved") {
              note(row.result, decision.reason);
              if (decision.withdrawal) (row.result.withdrawals ??= []).push(decision.withdrawal);
              continue;
            }
            const image = decision.image;
            try {
              const verified = await client.cached(`bytes:${image.sha1}:${image.imageUrl}`, async () => {
                const { bytes, mimeType } = await client.request(commonsImageHosts[0]!, 1000, signal =>
                  downloadImage(image.imageUrl, maxCommonsImageBytes, { allowedHosts: commonsImageHosts, mimeTypes: commonsImageTypes, signal }));
                const sha1 = createHash("sha1").update(bytes).digest("hex");
                if (bytes.length !== image.size || mimeType !== image.mime || !matchesDigest(sha1, image.sha1)) return null;
                const metadata = await sharp(bytes, { limitInputPixels: 40_000_000, failOn: "warning" }).metadata();
                if (metadata.format !== image.mime.slice(6) || !metadata.width || !metadata.height || (metadata.pages ?? 1) > 1) return null;
                await sharp(bytes, { limitInputPixels: 40_000_000, failOn: "warning" }).resize(1, 1).toBuffer();
                return { sha256: createHash("sha256").update(bytes).digest("hex"), width: metadata.width, height: metadata.height };
              });
              if (!verified) { note(row.result, "image_content_mismatch"); continue; }
              if (row.result.images.some(previous => previous.sha256 === verified.sha256 || previous.externalId === image.externalId)) {
                note(row.result, "image_duplicate"); continue;
              }
              row.result.images.push({ ...image, ...verified, checkedAt: new Date() });
              note(row.result, "image_verified");
            } catch (error) {
              if (error instanceof CatalogImageResponseError && (error.status === 404 || error.status === 410)) {
                note(row.result, "image_original_missing");
                (row.result.withdrawals ??= []).push({ externalId: image.externalId, title: image.title, reason: "original_removed" });
              } else fail(row.result, error, "image_download", options.signal);
            }
          }
        }
      } catch (error) { for (const row of members) fail(row.result, error, "commons", options.signal); }
    }
    return rows.map(row => {
      row.result.images.sort((a,b) => Number(b.identityMethod === "osm_object") - Number(a.identityMethod === "osm_object") ||
        b.width * b.height - a.width * a.height || a.externalId.localeCompare(b.externalId, "en"));
      return row.result;
    });
  }

  return { prepare, metrics: () => client.metrics() };
}
