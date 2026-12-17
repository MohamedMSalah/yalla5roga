import { parsePhoneNumberFromString } from "libphonenumber-js";
import { z } from "zod";
import { isEgyptGovernorateCode } from "../../config/egypt-governorates.js";
import { categories } from "./taxonomy.js";
import { normalizeOsm } from "./osm.js";
import { classifyOverture } from "./overture-taxonomy.js";
import { PlaceVibeClassifier } from "./place-vibe-classifier.js";
import { OVERTURE_ATTRIBUTION_URL, overtureSourceLicense } from "./data-licenses.js";

export const CATALOG_ATTRIBUTION = "Overture Maps Foundation (CDLA Permissive 2.0 / source licenses); © OpenStreetMap contributors (ODbL 1.0)";
export function cleanText(value: unknown, max = 1000): string | null {
  return typeof value === "string" ? value.normalize("NFC").replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim().slice(0, max) || null : null;
}
export function normalizedName(value: string): string {
  return value.normalize("NFKD").toLowerCase().replace(/[\u0300-\u036f\u064b-\u065f\u0670\u0640]/g, "")
    .replace(/[أإآٱ]/g, "ا").replace(/ى/g, "ي")
    .replace(/[\u0660-\u0669\u06f0-\u06f9]/g, (digit) => String(digit.charCodeAt(0) & 0xf))
    .replace(/[^\p{L}\p{N}]+/gu, " ").trim();
}
export function normalizedPhone(value: unknown): string | null {
  const text = cleanText(value, 100);
  if (!text) return null;
  return text.split(/[;,]/).map((part) => parsePhoneNumberFromString(part.trim(), "EG"))
    .find((phone) => phone?.isValid())?.number ?? null;
}
export function safeWebsite(value: unknown): string | null {
  if (typeof value !== "string" || !value.trim()) return null;
  try {
    const url = new URL(value.includes("://") ? value : `https://${value}`);
    return ["https:", "http:"].includes(url.protocol) && !url.username && !url.password &&
      url.hostname.includes(".") ? url.toString().slice(0, 2048) : null;
  } catch { return null; }
}

type Position = number[];
function inRing(x: number, y: number, ring: Position[]): "inside" | "edge" | "outside" {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [a, b] = ring[i]!, [c, d] = ring[j]!;
    if (a === undefined || b === undefined || c === undefined || d === undefined) continue;
    const orientation = (x - a) * (d - b) - (y - b) * (c - a);
    if (orientation === 0 &&
      x >= Math.min(a, c) && x <= Math.max(a, c) && y >= Math.min(b, d) && y <= Math.max(b, d)) return "edge";
    if ((b > y) !== (d > y) && (orientation < 0) === (d > b)) inside = !inside;
  }
  return inside ? "inside" : "outside";
}
export function insideBoundary(lng: number, lat: number, geometry: any): boolean {
  const polygons = geometry?.type === "Polygon" ? [geometry.coordinates] : geometry?.type === "MultiPolygon" ? geometry.coordinates : [];
  return polygons.some((rings: Position[][]) => rings.length && inRing(lng, lat, rings[0]!) !== "outside" &&
    !rings.slice(1).some((ring) => inRing(lng, lat, ring) === "inside"));
}

export class RecordRejected extends Error {
  constructor(readonly code: string, readonly details: Record<string, unknown> = {}) { super(code); }
}

const OVERTURE_TAXONOMY = z.object({
  primary: z.string().nullish(), hierarchy: z.array(z.string()).nullish(), alternates: z.array(z.string()).nullish(),
});
const OVERTURE_SOURCE = z.object({ dataset: z.string().trim().min(1), license: z.string().trim().min(1).nullish() });

export function normalizeSource(source: "osm" | "overture", envelope: any, boundary: any, minConfidence: number, evidenceReplay = false) {
  const raw = envelope.record;
  const region = envelope.region;
  if (!isEgyptGovernorateCode(region)) throw new RecordRejected("invalid_region");
  let data: any, secondary: string[] = [], license: string, attribution: string;
  let licenseEvidence: Array<{ dataset: string; license: string; authority: string }> | undefined;
  if (source === "osm") {
    if (!raw || !z.record(z.string(),z.string()).safeParse(raw.tags).success)
      throw new RecordRejected("invalid_osm_tags");
    data = normalizeOsm(raw, region);
    if (!data) throw new RecordRejected("invalid_or_unmapped_osm", { tags: raw?.tags ?? {} });
    delete data.vibes;
    delete data.evidence;
    license = "ODbL-1.0";
    attribution = "© OpenStreetMap contributors — https://www.openstreetmap.org/copyright";
  } else {
    if (typeof raw?.id !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(raw.id))
      throw new RecordRejected("invalid_source_id");
    const status = raw.operating_status === "permanently_closed" ? "permanently_closed" :
      raw.operating_status === "temporarily_closed" ? "temporarily_closed" : raw.operating_status == null || raw.operating_status === "open" ? "active" : "unverified";
    if (raw.confidence != null && (typeof raw.confidence !== "number" || !Number.isFinite(raw.confidence) || raw.confidence < 0 || raw.confidence > 1))
      throw new RecordRejected("invalid_confidence");
    // Only the isolated recovery pass can opt into this rule. A phone and
    // street address are supporting signals, never independent verification.
    const supported = evidenceReplay && (raw.confidence == null || raw.confidence >= 0.5) &&
      Array.isArray(raw.phones) && raw.phones.some(normalizedPhone) &&
      Array.isArray(raw.addresses) && raw.addresses.some((a: any) => a?.country === "EG" && (cleanText(a.freeform)?.length ?? 0) >= 8);
    if (!supported && status !== "permanently_closed" && (raw.confidence == null || raw.confidence < minConfidence))
      throw new RecordRejected("low_confidence", { confidence: raw.confidence ?? null });
    const provenance = z.array(OVERTURE_SOURCE).min(1).safeParse(raw.sources);
    if (!provenance.success) throw new RecordRejected("unreviewed_source_license", { sources: raw.sources });
    const sources = provenance.data;
    licenseEvidence = sources.map((contributor) => {
      const verified = overtureSourceLicense(contributor.dataset,contributor.license);
      if (!verified) throw new RecordRejected("unreviewed_source_license", { dataset: contributor.dataset, license: contributor.license });
      return { dataset: contributor.dataset, license: verified,
        authority: contributor.license == null ? OVERTURE_ATTRIBUTION_URL : "source_record" };
    });
    license = [...new Set(licenseEvidence.map((s) => s.license))].sort().join(",");
    attribution = `Overture Maps Foundation; ${[...new Set(sources.map((s) => s.dataset))].join(", ")}; ${OVERTURE_ATTRIBUTION_URL}`;
    const taxonomy = OVERTURE_TAXONOMY.safeParse(raw.taxonomy ?? {});
    if (!taxonomy.success) throw new RecordRejected("invalid_overture_taxonomy");
    const mapped = classifyOverture(cleanText(raw.basic_category) ?? undefined, {
      primary: taxonomy.data.primary ?? undefined,
      hierarchy: taxonomy.data.hierarchy ?? undefined,
      alternates: taxonomy.data.alternates ?? undefined,
    });
    if (!mapped.primary) throw new RecordRejected("unmapped_overture_taxonomy", { basic_category: raw.basic_category, taxonomy: raw.taxonomy });
    secondary = mapped.secondary;
    const addresses = z.array(z.object({ country: z.string().nullish(), freeform: z.string().nullish(),
      locality: z.string().nullish() })).safeParse(raw.addresses ?? []);
    const address = addresses.success ? addresses.data.find((a) => a.country === "EG") ?? addresses.data[0] : undefined;
    if (address?.country && address.country !== "EG") throw new RecordRejected("non_egypt_address");
    data = {
      source, source_type: "place", source_id: raw.id, source_region: region,
      name: cleanText(raw.names?.primary, 100) ?? cleanText(raw.names?.common?.ar, 100) ?? cleanText(raw.names?.common?.en, 100),
      name_ar: cleanText(raw.names?.common?.ar, 100), name_en: cleanText(raw.names?.common?.en, 100),
      latitude: raw.latitude, longitude: raw.longitude, category_id: mapped.primary,
      address: cleanText(address?.freeform), city: cleanText(address?.locality, 100), district: null,
      area: cleanText(address?.locality, 100) ?? "", phone: Array.isArray(raw.phones) ? raw.phones.map(normalizedPhone).find(Boolean) ?? null : null,
      website: Array.isArray(raw.websites) ? raw.websites.map(safeWebsite).find(Boolean) ?? null : null,
      description: "", opening_hours: null, status,
      source_tags: { taxonomy: raw.taxonomy, basic_category: raw.basic_category, confidence: raw.confidence, operating_status: raw.operating_status ?? null, version: raw.version, sources: raw.sources, brand: raw.brand ?? null },
    };
  }
  if (!data.name || data.name.length < 2 || !normalizedName(data.name)) throw new RecordRejected("invalid_name");
  if (!Number.isFinite(data.latitude) || !Number.isFinite(data.longitude) || Math.abs(data.latitude) > 90 || Math.abs(data.longitude) > 180)
    throw new RecordRejected("invalid_coordinates");
  const geometry = boundary.features.find((f: any) => f.properties.region === region)?.geometry;
  if (!insideBoundary(data.longitude, data.latitude, geometry)) throw new RecordRejected("outside_admin_boundary");
  const category = categories.find((c) => c[0] === data.category_id);
  if (!category) throw new RecordRejected("unknown_category");
  data.vibe = category[5];
  data.phone = normalizedPhone(data.phone);
  data.website = safeWebsite(data.website);
  data.source_tags = JSON.parse(JSON.stringify({ ...data.source_tags, classification_version: 2, secondary_categories: secondary }));
  const inferred = new PlaceVibeClassifier().classify(data.category_id, source === "osm" ? raw.tags : {}, secondary);
  return { data, inferred, license, attribution, raw, licenseEvidence };
}
export type ImportedPlace = ReturnType<typeof normalizeSource>;

export function distanceMeters(a: any, b: any): number {
  const rad = Math.PI / 180;
  const q = Math.sin((a.latitude - b.latitude) * rad / 2) ** 2 + Math.cos(a.latitude * rad) * Math.cos(b.latitude * rad) * Math.sin((a.longitude - b.longitude) * rad / 2) ** 2;
  return 12742017.6 * Math.asin(Math.min(1, Math.sqrt(q)));
}
export type VenueIdentity = {
  name: string; name_ar?: string | null; name_en?: string | null; latitude: number; longitude: number;
  category_id?: string | null; address?: string | null; phone?: string | null; website?: string | null;
  branch_name?: string | null; entityId?: string | null; branchRef?: string | null;
};

function names(place: VenueIdentity) {
  return [place.name, place.name_ar, place.name_en]
    .filter((name): name is string => Boolean(name)).map(normalizedName).filter(Boolean);
}

function similarName(a: string, b: string) {
  if (a === b || Math.min(a.length, b.length) < 8) return a === b;
  const trigrams = (name: string) => {
    const letters = [...name];
    return new Set(letters.slice(2).map((_, i) => letters.slice(i, i + 3).join("")));
  };
  const left = trigrams(a), right = trigrams(b);
  return 2 * [...left].filter(value => right.has(value)).length / (left.size + right.size) >= .82;
}

function specificWebsite(value: string | null | undefined) {
  try {
    const url = new URL(value ?? "");
    const path = url.pathname.replace(/\/+$/, "");
    return path && !["/home", "/index.html"].includes(path) ? url.hostname.replace(/^www\./, "") + path : null;
  } catch { return null; }
}

export function duplicateDecision(a: VenueIdentity, b: VenueIdentity, maxDistance = 60): "confirmed" | "ambiguous" | "distinct" {
  if (![a.latitude, a.longitude, b.latitude, b.longitude].every(Number.isFinite)) return "distinct";
  const distance = distanceMeters(a, b);
  if (distance > maxDistance) return "distinct";
  const equivalent = (category: string) => ({ coffee_shops: "cafes", gaming_centers: "arcades" }[category] ?? category);
  if (a.category_id && b.category_id && equivalent(a.category_id) !== equivalent(b.category_id)) return "distinct";
  const left = names(a), right = names(b);
  const sameName = left.some((name) => right.includes(name));
  const samePhone = !!a.phone && a.phone === b.phone;
  const addressA = normalizedName(a.address ?? ""), addressB = normalizedName(b.address ?? "");
  const house = (value: string) => /^(\d+[a-z]?)(?:\s|$)/i.exec(value)?.[1];
  const sameAddress = !!house(addressA) && addressA.length >= 8 && addressA === addressB;
  const shares = (left: string | null | undefined, right: string | null | undefined) => left && right && normalizedName(left) === normalizedName(right);
  if ((a.branch_name && b.branch_name && !shares(a.branch_name, b.branch_name)) ||
      (a.branchRef && b.branchRef && !shares(a.branchRef, b.branchRef)) ||
      (a.entityId && b.entityId && a.entityId !== b.entityId) ||
      (house(addressA) && house(addressB) && addressA !== addressB)) return "distinct";
  const sharedEntity = a.entityId && a.entityId === b.entityId;
  const branchPage = specificWebsite(a.website);
  const sharedBranchPage = branchPage && branchPage === specificWebsite(b.website);
  if (sameName && (sharedEntity || sameAddress || (samePhone && distance <= 10) || (sharedBranchPage && distance <= 10)))
    return "confirmed";
  if (sameAddress && (samePhone || distance <= 15) &&
      left.some((name) => right.some(other => similarName(name, other)))) return "confirmed";
  return sameName && (distance <= 25 || shares(a.branch_name, b.branch_name)) ? "ambiguous" : "distinct";
}

export function duplicateMatch(a: VenueIdentity, b: VenueIdentity, maxDistance = 60): boolean {
  return duplicateDecision(a, b, maxDistance) === "confirmed";
}
