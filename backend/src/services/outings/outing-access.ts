import { measure } from "../../monitoring/context.js";
import { prisma } from "../../config/database.js";
import type { Prisma } from "@prisma/client";
import type { Outing } from "../../types/outings/outing.types.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";
import { readOuting } from "./outing-v2.js";

/**
 * Loads an outing and requires the caller to be `created_by`.
 * Used for update/delete, guest management, and vote-option mutations.
 */
export async function assertOutingCreator(
  outingId: string,
  callerUid: string,
): Promise<Outing> {
  const outing = await readOuting(outingId);
  if (!outing) throw new NotFoundError("Outing");
  if (outing.created_by !== callerUid) {
    throw new ForbiddenError("Only the outing creator can perform this action");
  }
  return outing;
}

/**
 * Same rule when the outing row is already loaded.
 */
export function assertIsOutingCreator(outing: Outing, callerUid: string): void {
  if (outing.created_by !== callerUid) {
    throw new ForbiddenError("Only the outing creator can perform this action");
  }
}

/** Read access is independent of whether chat or voting is open. */
export function assertOutingAccess(outingId: string, uid: string): Promise<Outing> {
  return measure("authorizationMs", async () => {
    const outing = await readOuting(outingId);
    if (!outing) throw new NotFoundError("Outing");
    if (!await hasOutingAccess(outing, uid)) throw new ForbiddenError("Only outing participants can access this outing");
    return outing;
  });
}

export function outingAccessWhere(uid: string): Prisma.outingsWhereInput {
  return { outing_participants_via_outing_id: { some: {
    user_id: uid, users_via_user_id: { status: "active" }, OR: [
      { status: "accepted" },
      { status: "pending", participation_source: "explicit_invitation", expires_at: { gt: new Date() } },
    ],
  } } };
}

export async function hasOutingAccess(outing: Pick<Outing, "id">, uid: string, db: Prisma.TransactionClient = prisma): Promise<boolean> {
  return Boolean(await db.outings.findFirst({ where: { id: outing.id, ...outingAccessWhere(uid) }, select: { id: true } }));
}
