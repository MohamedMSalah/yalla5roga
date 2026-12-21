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

/** Resolve a provider brand identity already verified in this market. */
export async function resolveBrand(
  tx: Prisma.TransactionClient,
  countryId: string,
  evidence: BrandEvidence | null,
  review: (code: string, details: Prisma.InputJsonObject) => Promise<void>,
): Promise<string | null> {
  if (!evidence) return null;
  const externalId = /^wikidata:(Q[1-9][0-9]*)$/.exec(evidence.identity ?? "")?.[1];
  if (externalId) {
    const candidates = await tx.brands.findMany({ where: {
      is_active: true, verification_status: "verified",
      brand_markets_via_brand_id: { some: { country_id: countryId, is_active: true } },
      OR: [
        { identity_key: evidence.identity },
        { brand_sources_via_brand_id: { some: {
          provider: "wikidata", external_id: externalId, verification_status: "verified",
        } } },
      ],
    }, take: 2, select: { id: true } });
    if (candidates.length === 1) return candidates[0]!.id;
  }
  await review("brand_identity_review", { name: evidence.name, identity: evidence.identity ?? null, country_id: countryId });
  return null;
}
