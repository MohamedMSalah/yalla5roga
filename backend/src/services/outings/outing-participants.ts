import type { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { OutingScope } from "../../types/outings/outing.types.js";
import { ForbiddenError } from "../../utils/errors.js";
import { entityImageSelect, entityImageUrl } from "../media/entity-image.js";

/**
 * Eligibility is shared by the V2 ballot, RSVP, chat and GPS constraints.
 */
export async function listEligibleVoterIds(outing: Pick<OutingScope, "id">, db: Prisma.TransactionClient = prisma): Promise<string[]> {
  const rows = await db.$queryRaw<{ user_id: string }[]>`
    SELECT user_id FROM outing_participants
    WHERE outing_id = ${outing.id}::uuid AND v2_can_participate(outing_id,user_id)
  `;
  return rows.map(({ user_id }) => user_id);
}

export async function assertEligibleVoter(
  outing: Pick<OutingScope, "id">,
  userId: string,
  db: Prisma.TransactionClient = prisma,
): Promise<void> {
  const [row] = await db.$queryRaw<{ eligible: boolean }[]>`
    SELECT v2_can_participate(${outing.id}::uuid,${userId}) AS eligible
  `;
  if (!row?.eligible) {
    throw new ForbiddenError("Only outing members can vote");
  }
}

export async function assertOutingParticipant(
  outing: Pick<OutingScope, "id">,
  userId: string,
): Promise<void> {
  await assertEligibleVoter(outing, userId);
}

/** Participant ids used for fan-out notifications (owner + accepted members + group). */
export async function listParticipantIds(outing: Pick<OutingScope, "id">): Promise<string[]> {
  return listEligibleVoterIds(outing);
}

/** Phone-free profiles for the current accepted participant roster. */
export async function listOutingParticipantProfiles(outing: Pick<OutingScope, "id">) {
  const ids = await listEligibleVoterIds(outing);
  const profiles = await prisma.users.findMany({
    where: { id: { in: ids } },
    select: { id: true, name: true, media_assets_ref: { select: entityImageSelect } },
    orderBy: [{ name: "asc" }, { id: "asc" }],
  });
  return profiles.map(({ media_assets_ref, ...profile }) => ({ ...profile, image_url: entityImageUrl(media_assets_ref) }));
}

export async function enrollGroupMemberInOutings(tx: Prisma.TransactionClient, groupId: string, userId: string) {
  await tx.$executeRaw`
    INSERT INTO outing_participants(outing_id,user_id,participation_source,status,accepted_at)
    SELECT o.id,${userId},'group_membership','accepted',statement_timestamp()
    FROM outings o JOIN users u ON u.id=${userId} AND u.status='active'
    WHERE o.group_id=${groupId}::uuid AND o.created_by<>${userId}
      AND o.status IN ('draft','voting','confirmed')
    ORDER BY o.id
    ON CONFLICT (outing_id,user_id) DO UPDATE SET status='accepted',accepted_at=EXCLUDED.accepted_at
    WHERE outing_participants.participation_source='group_membership' AND outing_participants.status='revoked'
  `;
}
