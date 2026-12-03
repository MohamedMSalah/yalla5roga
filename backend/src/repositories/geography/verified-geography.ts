import type { Prisma } from "@prisma/client";

export const verifiedGovernorate = {
  status: "verified", countries_ref: { is_active: true },
} satisfies Prisma.governoratesWhereInput;

export async function listVerifiedGeography(tx: Pick<Prisma.TransactionClient, "countries" | "governorates" | "areas">) {
  const [countries, governorates, areas] = await Promise.all([
    tx.countries.findMany({ where: { is_active: true },
      select: { id: true, iso2: true, name_en: true, name_ar: true },
      orderBy: [{ name_en: "asc" }, { id: "asc" }] }),
    tx.governorates.findMany({ where: verifiedGovernorate,
      select: { id: true, country_id: true, administrative_code: true, name_en: true, name_ar: true },
      orderBy: [{ name_en: "asc" }, { id: "asc" }] }),
    tx.areas.findMany({ where: { status: "verified", governorates_ref: verifiedGovernorate },
      select: { id: true, governorate_id: true, name_en: true, name_ar: true },
      orderBy: [{ name_en: "asc" }, { id: "asc" }] }),
  ]);
  return { countries, governorates, areas };
}
