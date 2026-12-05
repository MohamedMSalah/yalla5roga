import type { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { ConflictError, ForbiddenError, NotFoundError } from "../../utils/errors.js";
import type { Outing } from "../../types/outings/outing.types.js";

export async function assertChatParticipant(outingId: string, uid: string, db: Prisma.TransactionClient = prisma) {
  const [outing] = await db.$queryRaw<Array<Pick<Outing, "status" | "scheduled_at" | "group_id"> & { eligible: boolean }>>`
    SELECT status,scheduled_at,group_id,v2_can_participate(id,${uid}) AS eligible
    FROM outings WHERE id=${outingId}::uuid
  `;
  if (!outing) throw new NotFoundError("Outing");
  if (!outing.eligible) throw new ForbiddenError("NOT_A_PARTICIPANT");
  return outing;
}

export async function assertCanChat(outingId: string, uid: string, db: Prisma.TransactionClient = prisma) {
  const { status, scheduled_at } = await assertChatParticipant(outingId, uid, db);
  if (status === "past" || status === "cancelled" ||
      (scheduled_at && scheduled_at.getTime() + 7_200_000 <= Date.now())) {
    throw new ConflictError("CHAT_CLOSED");
  }
}