import { randomUUID } from "node:crypto";
import type { PrismaClient } from "@prisma/client";

export const futureSchedule = () => new Date(Date.now() + 2 * 24 * 3_600_000);
export const manualCandidate = { latitude: 30, longitude: 31 };

export async function seedOutingGroup(db: PrismaClient, name: string, owner: string, members: string[] = []) {
  return db.$transaction(async tx => {
    const group = await tx.groups.create({ data: { name, owner_id: owner } });
    await tx.group_members.createMany({ data: [owner, ...members].map(user_id => ({ group_id: group.id, user_id })) });
    return group;
  });
}

export async function endVotingRound(db: PrismaClient, outingId: string, roundNumber = 1) {
  const now = Date.now();
  await db.outing_voting_rounds.update({
    where: { outing_id_round_number: { outing_id: outingId, round_number: roundNumber } },
    data: { starts_at: new Date(now - 2_000), ends_at: new Date(now - 1_000) },
  });
}

export async function seedOutingCatalogPlace(db: PrismaClient, name: string, category_id = "cafes") {
  return db.$transaction(async tx => {
    const country = await tx.countries.findFirstOrThrow({ where: { is_active: true }, select: { id: true } });
    const suffix = randomUUID().slice(0, 8);
    const governorate = await tx.governorates.create({ data: {
      country_id: country.id, name_en: `Test governorate ${suffix}`, name_ar: `Test governorate ${suffix}`,
      normalized_name: `test-governorate-${suffix}`, status: "verified",
    } });
    const area = await tx.areas.create({ data: {
      governorate_id: governorate.id, name_en: `Test area ${suffix}`, name_ar: `Test area ${suffix}`,
      normalized_name: `test-area-${suffix}`, area_type: "district", status: "verified",
    } });
    const place = await tx.places.create({ data: {
      area_id: area.id, category_id, name, normalized_name: `${name.toLowerCase()}-${suffix}`,
      latitude: 30, longitude: 31, operational_status: "open", publication_status: "published", eligibility_status: "eligible",
    } });
    return { ...place, governorateId: governorate.id };
  });
}

export async function cleanupOutingCatalogPlace(db: PrismaClient, place: { id: string; area_id: string; governorateId: string }) {
  await db.$transaction([
    db.places.delete({ where: { id: place.id } }),
    db.areas.delete({ where: { id: place.area_id } }),
    db.governorates.delete({ where: { id: place.governorateId } }),
  ]);
}
