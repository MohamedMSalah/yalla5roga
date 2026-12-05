import { prisma } from "../../config/database.js";
import { emitGroupActivity } from "../../realtime/data-changes.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";

/** Persists an authenticated display receipt, independent of ballots and inbox state. */
export async function markActivityViewed(outingId: string, uid: string, round?: number) {
  const result = await prisma.$transaction(async (tx) => {
    const [outing] = await tx.$queryRaw<{ group_id: string | null }[]>`
      SELECT group_id FROM outings WHERE id = ${outingId}::uuid FOR SHARE
    `;
    if (!outing) throw new NotFoundError("Outing");
    if (!outing.group_id) throw new ForbiddenError("Current group membership is required");
    const [member] = await tx.$queryRaw<{ joined_at: Date }[]>`
      SELECT gm.joined_at FROM group_members gm
      JOIN users u ON u.id = gm.user_id AND u.status = 'active'
      WHERE gm.group_id = ${outing.group_id}::uuid AND gm.user_id = ${uid}
      FOR SHARE OF gm, u
    `;
    if (!member) throw new ForbiddenError("Current group membership is required");
    const [participant] = await tx.$queryRaw<{ user_id: string }[]>`
      SELECT user_id FROM outing_participants
      WHERE outing_id = ${outingId}::uuid AND user_id = ${uid} AND status = 'accepted'
      FOR UPDATE
    `;
    if (!participant) throw new ForbiddenError("Current outing participation is required");

    if (round === undefined) {
      const changed = await tx.$executeRaw`
        UPDATE outing_participants SET outing_seen_at = statement_timestamp()
        WHERE outing_id = ${outingId}::uuid AND user_id = ${uid}
          AND (outing_seen_at IS NULL OR outing_seen_at < ${member.joined_at})
      `;
      return { groupId: outing.group_id, changed };
    }
    const votingRound = await tx.outing_voting_rounds.findUnique({
      where: { outing_id_round_number: { outing_id: outingId, round_number: round } },
      select: { round_number: true },
    });
    if (!votingRound) throw new NotFoundError("Voting round");
    const changed = await tx.$executeRaw`
      INSERT INTO outing_voting_views (outing_id, round_number, user_id)
      VALUES (${outingId}::uuid, ${round}, ${uid})
      ON CONFLICT (outing_id, round_number, user_id) DO UPDATE SET seen_at = statement_timestamp()
      WHERE outing_voting_views.seen_at < ${member.joined_at}
    `;
    return { groupId: outing.group_id, changed };
  });
  if (result.changed) emitGroupActivity(result.groupId, [uid]);
}
