import { createHash } from "node:crypto";
import type { Prisma } from "@prisma/client";
import { cleanText, normalizedName } from "./import-normalization.js";

export type BrandEvidence = {
  name: string; aliases: string[]; identity?: string; nameAr?: string | null; nameEn?: string | null;
};
/** Translation is evidence supplied by the source, never guessed transliteration. */
export function brandEvidence(raw: Record<string, unknown>): BrandEvidence | null {
  const object = (value: unknown): Record<string, unknown> | null =>
    value !== null && typeof value === "object" && !Array.isArray(value)
      ? Object.fromEntries(Object.entries(value)) : null;
  const tags = object(raw.tags);
  const brand = object(raw.brand);
  const names = object(brand?.names);
  const localized = object(names?.common);
  const nameAr = cleanText(tags?.["brand:ar"] ?? localized?.ar,100);
  const nameEn = cleanText(tags?.["brand:en"] ?? localized?.en,100);
  const name = cleanText(tags?.brand,100) ?? cleanText(names?.primary,100) ?? nameAr ?? nameEn;
  if (!name || normalizedName(name).length < 2) return null;
  const wikidata = tags?.["brand:wikidata"] ?? brand?.wikidata;
  return { name, nameAr, nameEn, aliases: [name, nameAr, nameEn]
    .map((s) => cleanText(s, 100)).filter((s): s is string => !!s && normalizedName(s).length > 1),
    identity: typeof wikidata === "string" && /^Q[1-9][0-9]*$/.test(wikidata) ? `wikidata:${wikidata}` : undefined };
}

/** Serialize explicit brand creation and do not merge ambiguous aliases. */
export async function resolveBrand(
  tx: Prisma.TransactionClient,
  countryId: string,
  evidence: BrandEvidence | null,
  review: (code: string, details: Prisma.InputJsonObject) => Promise<void>,
  branchNames: string[] = [],
  options: { dryRun?: boolean } = {},
): Promise<string | null> {
  const names = [...new Set((evidence ? [evidence.name, ...evidence.aliases] : branchNames)
    .map(normalizedName).filter(Boolean))];
  if (!names.length) return null;
  if (!options.dryRun) await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('places-brand-resolution'))`;
  const candidates = await tx.brands.findMany({ where: { is_active: true,
    ...(!evidence && { brand_markets_via_brand_id: { some: { country_id: countryId, is_active: true } } }),
    OR: [
      ...(evidence?.identity ? [{ identity_key: evidence.identity }] : []),
      { normalized_name: { in: names } },
      { brand_aliases_via_brand_id: { some: { normalized_name: { in: names } } } },
    ],
  }, take: 3, orderBy: { id: "asc" } });
  const exact = evidence?.identity
    ? await tx.brands.findUnique({ where: { identity_key: evidence.identity } }) : null;
  const first = candidates[0];
  if ((exact && !exact.is_active) || (!exact && (candidates.length > 1 ||
      (evidence?.identity && first?.identity_key.startsWith("wikidata:") && first.identity_key !== evidence.identity)))) {
    await review("ambiguous_brand", { names, candidate_ids: candidates.map(b => b.id) });
    return null;
  }
  let brand = exact ?? first;
  if (!evidence) return brand?.id ?? null;

  if (!brand) {
    const normalized = normalizedName(evidence.name);
    const identity_key = evidence.identity ?? `name:${createHash("sha256").update(normalized).digest("hex")}`;
    const existing = await tx.brands.findUnique({ where: { identity_key } });
    if (existing && !existing.is_active) return null;
    if (!existing && options.dryRun) return `proposed:brand:${identity_key}`;
    brand = existing ?? await tx.brands.create({ data: {
      name: evidence.name, name_ar: evidence.nameAr, name_en: evidence.nameEn,
      normalized_name: normalized, identity_key,
      verification_status: "unverified",
    } });
  }
  const market = await tx.brand_markets.findUnique({ where: { brand_id_country_id: { brand_id: brand.id, country_id: countryId } } });
  if (market && !market.is_active) return null;
  if (options.dryRun) return brand.id;
  if (!market) await tx.brand_markets.create({ data: { brand_id: brand.id, country_id: countryId } });
  const aliases = [...new Set([evidence.name, ...evidence.aliases])].map((name) => ({
    brand_id: brand.id, name, locale: name === evidence.nameAr ? "ar" : name === evidence.nameEn ? "en" : "und",
    normalized_name: normalizedName(name),
  }));
  await tx.brand_aliases.createMany({ data: aliases, skipDuplicates: true });
  return brand.id;
}
