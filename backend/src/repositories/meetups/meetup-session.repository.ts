import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { AppError, ConflictError, ForbiddenError, NotFoundError } from "../../utils/errors.js";
import type { MeetupSession } from "../../types/meetups/meetup-session.js";

export class MeetupSessionAuthorizationPolicy {
  async requireMember(tx: Prisma.TransactionClient, groupId: string, uid: string) {
    const member = await tx.group_members.findUnique({
      where: { group_id_user_id: { group_id: groupId, user_id: uid }, users_ref: { status: "active" } }, select: { user_id: true },
    });
    if (!member) throw new ForbiddenError("Current group membership required");
  }

  async requireAccess(tx: Prisma.TransactionClient, session: MeetupSession, uid: string) {
    const [row] = await tx.$queryRaw<Array<{ allowed: boolean }>>`
      SELECT v2_session_access(${session.id}::uuid, ${uid}) AS allowed
    `;
    if (!row?.allowed) throw new ForbiddenError("Current meetup participation required");
  }

  requireManager(session: MeetupSession, uid: string) {
    if (session.created_by_user_id !== uid) throw new ForbiddenError("Only the session creator can manage it");
  }
}

export class MeetupSessionRepository {
  invalidateInputs(tx: Prisma.TransactionClient, sessionId: string) {
    return tx.meetup_sessions.update({
      where: { id: sessionId },
      data: { input_version: { increment: 1 }, input_fingerprint: null },
    });
  }

  async transaction<T>(
    run: (tx: Prisma.TransactionClient) => Promise<T>,
    isolationLevel: Prisma.TransactionIsolationLevel = "RepeatableRead",
  ): Promise<T> {
    for (let attempt = 0; ; attempt++) {
      try {
        return await prisma.$transaction(run, { isolationLevel });
      } catch (error) {
        // Retry a concurrent partial-unique insert or a conflicting version/lifecycle update.
        if (attempt >= 4 || !(error instanceof Prisma.PrismaClientKnownRequestError) ||
            !(["P2034", "P2002"].includes(error.code) || error.code === "P2010" &&
              ["40001", "40P01"].includes(String(error.meta?.code)))) throw error;
      }
    }
  }

  async spatialSearch<T>(signal: AbortSignal, run: (tx: Prisma.TransactionClient) => Promise<T>) {
    try {
      return await this.transaction(async tx => {
        signal.throwIfAborted();
        await tx.$queryRaw`SELECT set_config('statement_timeout','8000',true)`;
        signal.throwIfAborted();
        return run(tx);
      });
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError &&
          error.code === "P2010" && error.meta?.code === "57014") {
        throw new AppError(504, "Smart Meetup calculation exceeded its deadline", "DEADLINE_EXCEEDED");
      }
      throw error;
    }
  }

  async expireDue(tx: Prisma.TransactionClient, scope: Prisma.meetup_sessionsWhereInput) {
    await tx.meetup_sessions.updateMany({ where: { ...scope, status: "active", expires_at: { lte: new Date() } },
      data: { status: "expired", input_fingerprint: null } });
  }

  closedOuting(tx: Prisma.TransactionClient, outingId: string) {
    return tx.outings.findFirst({ where: { id: outingId, status: { in: ["past", "cancelled"] } }, select: { id: true } });
  }

  cleanupExpired() {
    return this.transaction(async tx => {
      await this.expireDue(tx, {});
      const now = new Date();
      await tx.meetup_sessions.updateMany({
        where: { status: "active", outings_ref: { status: { in: ["past", "cancelled"] } } },
        data: { status: "cancelled", input_fingerprint: null },
      });
      await tx.$executeRaw`SELECT v2_expire_private_inputs()`;
      const closedSearches = {
        status: { notIn: ["superseded", "expired"] },
        OR: [{ expires_at: { lte: now } }, { meetup_sessions_ref: { status: { not: "active" } } }],
      } satisfies Prisma.meetup_discovery_searchesWhereInput;
      await tx.meetup_discovery_batches.updateMany({
        where: { status: { in: ["queued", "running"] }, meetup_discovery_searches_ref: {
          OR: [...closedSearches.OR, { status: { in: ["superseded", "expired"] } }],
        } },
        data: { status: "cancelled", stage: "search_cancelled", finished_at: now, lease_token: null, lease_expires_at: null },
      });
      await tx.meetup_discovery_searches.updateMany({
        where: closedSearches,
        data: { status: "expired" },
      });
      // Scope authorization is checked in the database. Private coordinates never leave the query.
      await tx.$executeRaw`
        DELETE FROM starting_location_overrides o
        WHERE o.id IN (
          SELECT item.id FROM starting_location_overrides item
          LEFT JOIN meetup_sessions s ON s.id=item.meetup_session_id
          LEFT JOIN outings outing ON outing.id=item.outing_id
          WHERE (item.meetup_session_id IS NOT NULL AND (s.status<>'active' OR NOT v2_session_access(s.id,item.user_id)))
            OR (item.outing_id IS NOT NULL AND (outing.status IN ('past','cancelled') OR NOT v2_can_participate(outing.id,item.user_id)))
          LIMIT 500 FOR UPDATE OF item SKIP LOCKED
        )
      `;
      await tx.meetup_location_requests.updateMany({
        where: { status: "pending", expires_at: { lte: now } }, data: { status: "expired" },
      });
      await tx.meetup_participants.updateMany({
        where: { participant_type: "manual", manual_latitude: { not: null }, meetup_sessions_ref: { status: { not: "active" } } },
        data: { manual_latitude: null, manual_longitude: null, location_status: "expired" },
      });
      await tx.$executeRaw`DELETE FROM notification_events
        WHERE event_key LIKE 'smart-meetup:%' AND channel = 'realtime'
          AND status IN ('sent', 'dead') AND created_at < now() - interval '7 days'`;
    });
  }

  async initializeStandalone(tx: Prisma.TransactionClient, uid: string) {
    const scope = { created_by_user_id: uid, session_type: "standalone" as const };
    await this.expireDue(tx, scope);
    const existing = await tx.meetup_sessions.findFirst({ where: { ...scope, status: "active" } });
    return existing ?? tx.meetup_sessions.create({ data: {
      ...scope, status: "active", expires_at: new Date(Date.now() + 24 * 60 * 60 * 1000),
    } });
  }

  async initialize(tx: Prisma.TransactionClient, groupId: string, outingId: string | null, uid: string) {
    if (outingId && !await tx.outings.findFirst({ where: { id: outingId, group_id: groupId }, select: { id: true } })) {
      throw new NotFoundError("Group outing");
    }
    if (outingId) {
      const [row] = await tx.$queryRaw<Array<{ allowed: boolean }>>`
        SELECT v2_can_participate(${outingId}::uuid, ${uid}) AS allowed
      `;
      if (!row?.allowed) throw new ForbiddenError("Current outing participation required");
      if (await this.closedOuting(tx, outingId)) throw new ConflictError("Outing is closed");
    }
    const scope = { group_id: groupId, outing_id: outingId, session_type: "group" as const };
    await this.expireDue(tx, scope);
    const existing = await tx.meetup_sessions.findFirst({ where: { ...scope, status: "active" } });
    return existing ?? tx.meetup_sessions.create({ data: {
      ...scope, status: "active", created_by_user_id: uid, expires_at: new Date(Date.now() + 24 * 60 * 60 * 1000),
    } });
  }

  async get(tx: Prisma.TransactionClient, id: string) {
    const session = await tx.meetup_sessions.findUnique({ where: { id } });
    if (!session) throw new NotFoundError("Meetup");
    return session;
  }
}
