import { errorCode, logger } from "../monitoring/logger.js";
import { prisma } from "../config/database.js";
import { getChatIo } from "./chat-emitter.js";
import { groupRealtimeRoom, userRealtimeRoom } from "./rooms.js";
import { randomUUID } from "node:crypto";
import { outingRoundId } from "../services/outings/outing-v2.js";
import { SmartMeetupRealtimeService } from "../services/meetups/smart-meetup-realtime.service.js";

export type DataChange =
  | { kind: "group" | "membership" | "outing" | "outings"; id: string }
  | { kind: "group_activity"; id: string; payload?: { voting_outing_id: string } }
  | { kind: "attendance"; id: string; payload: { user_id: string; status: string; updated_at: string };
    }
  | { kind: "profile" | "inbox" | "personal_locations" };

const epoch = randomUUID();
let sequence = 0;
let recoveryFloor = 0;
type Invalidation = Exclude<DataChange, { kind: "attendance" }>;
const journal: { sequence: number; at: number; change: Invalidation; users: Set<string>;
}[] = [];

/** Bounded invalidations for this single-process deployment; never domain data. */
export function reconcileDataChanges(uid: string, cursor: unknown) {
  const prior = cursor && typeof cursor === "object" && "epoch" in cursor && cursor.epoch === epoch &&
    "sequence" in cursor && typeof cursor.sequence === "number" ? cursor.sequence : null;
  const valid = prior !== null && Number.isInteger(prior) && prior >= recoveryFloor && prior <= sequence &&
    (prior === sequence || (journal.length > 0 && prior >= journal[0]!.sequence - 1 &&
      journal[0]!.at > Date.now() - 600_000));
  return {
    ok: true, reset: !valid, cursor: { epoch, sequence },
    // Replay identifiers only: membership may have been revoked since a write.
    // REST rechecks current access before returning any domain payload.
    changes: valid ? journal.filter(
            (e) => e.sequence > prior && e.users.has(uid),
          ).map((e) => ({
      ...e.change,
      cursor: { epoch, sequence: e.sequence },
    })) : [],
  };
}

export function emitDataChange(change: DataChange, users: readonly string[],
): void {
  sequence++;
  const invalidation: Invalidation = change.kind === "attendance"
    ? { kind: "outing", id: change.id } : change;
  journal.push({ sequence, at: Date.now(), change: invalidation, users: new Set(users),
  });
  while (journal.length > 512 || journal[0]!.at < Date.now() - 600_000) journal.shift();
  const rooms = [...new Set(users)].filter(Boolean).map(userRealtimeRoom);
  if (rooms.length) getChatIo()?.to(rooms).emit("data:changed", { ...change, cursor: { epoch, sequence } });
}

const meetupRealtime = new SmartMeetupRealtimeService();

/** Database triggers update versions in the mutation transaction. Send metadata after commit. */
export function publishCurrentUserLocationChange(uid: string, groupId?: string): void {
  emitDataChange({ kind: "personal_locations" }, [uid]);
  publishMeetupLocationChange(uid, groupId);
}

export function publishMeetupLocationChange(uid: string, groupId?: string): void {
  const io = getChatIo();
  if (!io) return;
  void prisma.meetup_sessions.findMany({
    where: {
      status: "active", expires_at: { gt: new Date() },
      group_id: groupId ?? { not: null },
      OR: [
        { created_by_user_id: uid },
        { meetup_participants_via_meetup_session_id: { some: { user_id: uid } } },
        { groups_ref: { group_members_via_group_id: { some: { user_id: uid } } } },
      ],
    },
    select: { id: true, input_version: true },
  }).then(rows => Promise.all(rows.map(row => meetupRealtime.deliver(io, {
    sessionId: row.id, inputVersion: row.input_version, changeType: "READINESS_CHANGED",
  })))).catch(error => {
    logger.warn({ errorCode: errorCode(error) }, "Meetup location invalidation delivery failed");
  });
}

export async function groupRealtimeUsers(id: string): Promise<string[]> {
  if (!getChatIo()) return [];
  try {
    const rows = await prisma.group_members.findMany({
      where: { group_id: id, users_ref: { status: "active" } },
      select: { user_id: true },
    });
    return rows.map((row) => row.user_id);
  } catch (error) {
    recoveryFloor = ++sequence;
    logger.warn({ errorCode: errorCode(error) }, "Group audience lookup failed");
    return [];
  }
}

export async function outingRealtimeUsers(id: string, includePending = true,
): Promise<string[]> {
  if (!getChatIo()) return [];
  try {
    const rows = await prisma.$queryRaw<{ user_id: string }[]>`
      SELECT p.user_id FROM outing_participants p
      JOIN users u ON u.id=p.user_id AND u.status='active'
      WHERE p.outing_id=${id}::uuid AND (
        v2_can_participate(p.outing_id,p.user_id) OR (
          ${includePending} AND p.status='pending' AND p.participation_source='explicit_invitation'
          AND p.expires_at>statement_timestamp()
        )
      )
    `;
    return rows.map(row => row.user_id);
  } catch (error) {
    recoveryFloor = ++sequence;
    logger.warn({ errorCode: errorCode(error) }, "Outing audience lookup failed");
    return [];
  }
}

export async function publishGroupChange(
  id: string, kind: "group" | "membership", extraUsers: string[] = [],
): Promise<void> {
  const currentUsers = await groupRealtimeUsers(id);
  emitDataChange({ kind, id }, [...currentUsers, ...extraUsers]);
  emitDataChange({ kind: "inbox" }, [...currentUsers, ...extraUsers]);
  if (kind === "membership") {
    // Revoked users still receive their account-level invalidation, but lose
    // the group subscription immediately on every connected device.
    const allowed = new Set(currentUsers);
    const sockets = await getChatIo()?.in(groupRealtimeRoom(id)).fetchSockets();
    await Promise.all((sockets ?? []).filter((socket) => !allowed.has(socket.data.uid))
      .map((socket) => socket.leave(groupRealtimeRoom(id))),
    );
  }
}

export function emitGroupActivity(groupId: string | null | undefined, users: readonly string[], votingOutingId?: string) {
  if (groupId && users.length) emitDataChange({ kind: "group_activity", id: groupId,
    ...(votingOutingId && { payload: { voting_outing_id: votingOutingId } }) }, users);
}

export async function publishOutingChange(
  id: string, kind: "outing" | "outings" = "outing", extraUsers: string[] = [],
  votingEvent?: "outing:voting_tie_detected" | "outing:voting_revote_started" | "outing:voting_round_updated" | "outing:location_confirmed",
  expectedRound?: number,
): Promise<void> {
  const recipients = [...(await outingRealtimeUsers(id)), ...extraUsers];
  emitDataChange({ kind, id }, recipients);
  emitDataChange({ kind: "inbox" }, recipients);
  const io = getChatIo();
  if (!io || recipients.length === 0) return;
  if (kind === "outings" || (votingEvent && votingEvent !== "outing:voting_round_updated")) {
    const outing = await prisma.outings.findUnique({ where: { id }, select: { group_id: true } })
      .catch((error) => {
        recoveryFloor = ++sequence;
        logger.warn({ errorCode: errorCode(error) }, "Group activity scope lookup failed");
        return null;
      });
    emitGroupActivity(outing?.group_id, recipients, votingEvent ? id : undefined);
  }
  if (!votingEvent) return;
  try {
    const [row] = await prisma.$queryRaw<Array<{
      group_id: string | null; round_number: number; round_status: string; close_reason: string | null; outing_status: string;
      winning_option_id: string | null; updated_at: Date; option_ids: string[]; tied_option_ids: string[];
    }>>`
      SELECT o.group_id, r.round_number, r.status AS round_status, r.close_reason, o.status AS outing_status,
             o.winning_option_id, o.updated_at,
             ARRAY(SELECT option_id FROM outing_voting_round_options
                   WHERE outing_id = o.id AND round_number = r.round_number ORDER BY option_id) AS option_ids,
             CASE WHEN r.close_reason IN ('tie','zero_votes')
               THEN ARRAY(SELECT v2_tied_options(o.id,r.round_number)) ELSE ARRAY[]::uuid[] END AS tied_option_ids
      FROM outings o JOIN outing_voting_rounds r
        ON r.outing_id = o.id AND r.round_number = o.current_round_number
      WHERE o.id = ${id}::uuid
    `;
    if (!row || (expectedRound !== undefined && row.round_number !== expectedRound)) return;
    // The group card also needs ordinary ballot changes, not just round transitions.
    if (kind === "outing" && votingEvent === "outing:voting_round_updated") {
      emitGroupActivity(row.group_id, recipients, id);
    }
    const votingState = row.outing_status === "cancelled" ? "cancelled" :
      row.outing_status === "confirmed" || row.winning_option_id ? "confirmed" :
      row.outing_status === "voting" && row.round_status === "closed" && row.tied_option_ids.length >= 2 ? "tie_pending" :
      row.round_number > 1 ? "revote_active" : "active";
    if (votingEvent === "outing:voting_tie_detected" && votingState !== "tie_pending") return;
    if (votingEvent === "outing:voting_revote_started" && votingState !== "revote_active") return;
    if (votingEvent === "outing:location_confirmed" && votingState !== "confirmed") return;
    io.to([...new Set(recipients)].map(userRealtimeRoom)).emit(votingEvent, {
      outingId: id, roundId: outingRoundId(id, row.round_number), roundNumber: row.round_number, votingState,
      optionIds: row.option_ids, tiedOptionIds: votingState === "tie_pending" ? row.tied_option_ids : [],
      confirmedOptionId: row.winning_option_id, updatedAt: row.updated_at.toISOString(),
    });
  } catch (error) {
    logger.warn({ errorCode: errorCode(error) }, "Voting update delivery failed");
  }
}
