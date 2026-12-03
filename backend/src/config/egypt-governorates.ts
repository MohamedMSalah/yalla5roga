import registry from "./egypt-governorates.json" with { type: "json" };

export const egyptGovernorates = registry.governorates;
export const defaultGovernorateCodes = registry.defaultGovernorates;

function normalizeAlias(value: string) {
  return value.normalize("NFKD").toLowerCase().replace(/\p{M}|\u0640/gu, "")
    .replace(/[أإآٱ]/g, "ا").replace(/ى/g, "ي").replace(/[^\p{L}\p{N}]+/gu, " ").trim();
}

const aliases = new Map<string, (typeof egyptGovernorates)[number]>();
const codes = new Set<string>();
for (const governorate of egyptGovernorates) {
  codes.add(governorate.code);
  const variants = [governorate.nameEn, governorate.nameAr, ...governorate.aliases];
  const administrativeNames = variants.map(alias => /\p{Script=Arabic}/u.test(alias) ? `محافظة ${alias}` : `${alias} Governorate`);
  for (const alias of [governorate.code, governorate.slug, ...variants, ...administrativeNames]) {
    const key = normalizeAlias(alias);
    const previous = aliases.get(key);
    if (previous && previous.code !== governorate.code) throw new Error(`Duplicate governorate alias: ${alias}`);
    aliases.set(key, governorate);
  }
}

export function governorateForAlias(value: string) {
  return aliases.get(normalizeAlias(value));
}

export function isEgyptGovernorateCode(value: unknown): value is string {
  return typeof value === "string" && codes.has(value);
}
