import { z } from "zod";

const commons = "commons.wikimedia.org";
export const commonsImageHosts = ["upload.wikimedia.org"];
export const maxCommonsImageBytes = 20 * 1024 * 1024;
export const commonsImageTypes = ["image/jpeg", "image/png", "image/webp"] as const;

const statementValue = z.object({ datavalue: z.object({ value: z.unknown() }).optional() });
const statementsSchema = z.record(z.string(), z.array(z.object({
  rank: z.enum(["preferred", "normal", "deprecated"]),
  mainsnak: statementValue,
  references: z.array(z.object({ snaks: z.record(z.string(), z.array(statementValue)) })).optional(),
})));
const earthPoint = z.object({
  latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180),
  globe: z.string().regex(/^https?:\/\/www\.wikidata\.org\/entity\/Q2$/),
  precision: z.number().nonnegative().max(.0003),
});
const pageSchema = z.object({
  title: z.string().max(300), pageid: z.number().int().positive(),
  imageinfo: z.array(z.object({
    url: z.string().max(2048), descriptionurl: z.string().max(2048), size: z.number().int().positive().max(maxCommonsImageBytes),
    mime: z.enum(commonsImageTypes), sha1: z.string().regex(/^[0-9a-z]{24,40}$/i),
    extmetadata: z.record(z.string(), z.object({ value: z.string().optional() })),
  })).min(1),
});

export type Point = { latitude: number; longitude: number };
export type ImageBranch = Point & { type?: string; id?: string; wikidataId?: string };
type CommonsImageEvidence = {
  provider: "wikimedia-commons"; externalId: string; title: string; imageUrl: string; sourceUrl: string;
  license: string; licenseUrl: string; author: string; attribution: string; mime: string; sha1: string;
  size: number; depictedPoint: Point; identityMethod: "osm_object" | "wikidata_venue"; identityReference: string;
};
export type VerifiedPlaceImage = CommonsImageEvidence & { sha256: string; width: number; height: number; checkedAt: Date };
export type PlaceImageWithdrawal = { externalId: string; title: string; reason: "license_restricted" | "original_removed" };

export function closeToBranch(a: Point, b: Point): boolean {
  const meanLatitude = ((a.latitude + b.latitude) / 2) * (Math.PI / 180);
  const x = (a.longitude - b.longitude) * Math.cos(meanLatitude);
  const y = a.latitude - b.latitude;
  return Math.hypot(x, y) * 111195 <= 30;
}

function allowedHttps(raw: string, hosts: readonly string[]) {
  const url = URL.parse(raw);
  return url && url.protocol === "https:" && !url.username && !url.password && !url.port && hosts.includes(url.hostname) ? url : null;
}

export function commonsFileTitle(raw: string): string | null {
  const value = raw.trim();
  const link = allowedHttps(value, [commons]);
  const original = allowedHttps(value, commonsImageHosts);
  let title = value;
  try {
    if (link && link.pathname.startsWith("/wiki/")) title = decodeURIComponent(link.pathname.slice(6));
    else if (original && /^\/wikipedia\/commons\/[a-f0-9]\/[a-f0-9]{2}\/[^/]+$/i.test(original.pathname)) {
      title = `File:${decodeURIComponent(original.pathname.split("/").at(-1)!)}`;
    }
  } catch { return null; }
  title = title.replaceAll("_", " ").normalize("NFC");
  if (!/^File:[^#|[\]{}<>\x00-\x1f/]{1,250}\.(?:jpe?g|png|webp)$/i.test(title)) return null;
  return `File:${title[5]!.toUpperCase()}${title.slice(6)}`;
}

function plainText(raw: string | undefined) {
  return (raw ?? "").replace(/<[^>]*>/g, " ").replace(/&(?:amp|quot|apos|nbsp|lt|gt);/gi, entity => ({
    "&amp;": "&", "&quot;": '"', "&apos;": "'", "&nbsp;": " ", "&lt;": "<", "&gt;": ">",
  })[entity.toLowerCase()] ?? "").replace(/\s+/g, " ").trim();
}

function licensePath(license: string): string | null {
  if (/^CC0(?: 1\.0)?$/i.test(license)) return "/publicdomain/zero/1.0/";
  if (/^Public domain$/i.test(license)) return "/publicdomain/mark/1.0/";
  const cc = /^CC (BY(?:-SA)?) (1\.0|2\.0|2\.5|3\.0|4\.0)$/.exec(license);
  return cc ? `/licenses/${cc[1]!.toLowerCase()}/${cc[2]}/` : null;
}

const osmProperties: Record<string, string> = { node: "P11693", way: "P10689", relation: "P402" };

function depictedBranch(statements: z.infer<typeof statementsSchema>, branch: ImageBranch) {
  const osmProperty = branch.type && osmProperties[branch.type];
  const current = (property: string) => (statements[property] ?? []).filter(item => item.rank !== "deprecated");
  const positions = current("P9149");
  if (positions.length !== 1) return null;
  const statement = positions[0]!;
  const point = earthPoint.safeParse(statement.mainsnak.datavalue?.value);
  if (!point.success || !closeToBranch(branch, point.data)) return null;
  if (osmProperty && branch.id) {
    const refs = [
      ...current(osmProperty).map(entry => entry.mainsnak.datavalue?.value),
      ...(statement.references ?? []).flatMap(ref => (ref.snaks[osmProperty] ?? []).map(snak => snak.datavalue?.value)),
    ];
    if (refs.length) return refs.every(value => value === branch.id)
      ? { depictedPoint: point.data, identityMethod: "osm_object" as const, identityReference: `${branch.type}:${branch.id}` } : null;
  }
  const depicts = current("P180").map(item => item.mainsnak.datavalue?.value);
  const subject = z.object({ id: z.string() }).safeParse(depicts.length === 1 ? depicts[0] : undefined);
  return branch.wikidataId && subject.success && subject.data.id === branch.wikidataId
    ? { depictedPoint: point.data, identityMethod: "wikidata_venue" as const, identityReference: branch.wikidataId } : null;
}

export function checkCommonsImage(rawPage: unknown, rawStatements: unknown, branch: ImageBranch):
  { status: "approved"; image: CommonsImageEvidence } |
  { status: "withheld" | "rejected"; reason: string; withdrawal?: PlaceImageWithdrawal } {
  const page = pageSchema.safeParse(rawPage);
  if (!page.success) return { status: "rejected", reason: "image_invalid_metadata" };
  const { title, pageid, imageinfo } = page.data;
  const info = imageinfo[0]!;
  const origin = allowedHttps(info.url, commonsImageHosts);
  const source = allowedHttps(info.descriptionurl, [commons]);
  if (!origin || origin.hash || commonsFileTitle(origin.href) !== commonsFileTitle(title) ||
      [...origin.searchParams.keys()].some(key => !["utm_source", "utm_campaign", "utm_content"].includes(key)) ||
      !source || !commonsFileTitle(title) || commonsFileTitle(source.href) !== commonsFileTitle(title)) {
    return { status: "rejected", reason: "image_invalid_origin" };
  }
  origin.search = "";
  const meta = info.extmetadata;
  const license = plainText(meta.LicenseShortName?.value);
  const licenseUrl = allowedHttps(meta.LicenseUrl?.value ?? "", ["creativecommons.org"]);
  const expectedPath = licensePath(license);
  const explicitlyRestricted = /(?:CC BY(?:-SA)?-?(?:NC|ND)|all rights reserved|fair use)/i.test(license) ||
    /(?:-|^)(?:NC|ND)(?:-| |$)/i.test(license) || !!plainText(meta.Restrictions?.value) || !!plainText(meta.DeletionReason?.value);
  if (explicitlyRestricted) return { status: "rejected", reason: "image_license_restricted",
    withdrawal: { externalId: `M${pageid}`, title, reason: "license_restricted" } };
  if (!expectedPath || !licenseUrl || licenseUrl.pathname.replace(/\/?$/, "/") !== expectedPath ||
      licenseUrl.search || licenseUrl.hash) {
    return { status: "rejected", reason: "image_license_unverified" };
  }
  licenseUrl.pathname = expectedPath;
  const author = plainText(meta.Artist?.value);
  const customAttribution = plainText(meta.Attribution?.value);
  const attribution = [...new Set([author, customAttribution, license].filter(Boolean))].join(" · ");
  if (!author || attribution.length > 1000) return { status: "rejected", reason: "image_attribution_missing" };
  const statements = statementsSchema.safeParse(rawStatements);
  const identity = statements.success ? depictedBranch(statements.data, branch) : null;
  if (!identity) return { status: "withheld", reason: "image_branch_unverified" };
  return { status: "approved", image: {
    provider: "wikimedia-commons", externalId: `M${pageid}`, title, imageUrl: origin.href, sourceUrl: source.href,
    license, licenseUrl: licenseUrl.href, author, attribution, mime: info.mime, sha1: info.sha1.toLowerCase(),
    size: info.size, ...identity,
  } };
}
