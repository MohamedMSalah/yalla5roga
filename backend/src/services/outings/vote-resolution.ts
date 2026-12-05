import { errorCode, logger } from "../../monitoring/logger.js";
import type { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import type { Outing, OutingVoteOption } from "../../types/outings/outing.types.js";
import { ConflictError, ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { publishOutingChange } from "../../realtime/data-changes.js";
import { persistOutingTransition } from "../notifications/outing-events.js";
import { notifyOutingParticipants } from "../notifications/outing-notifier.js";
import { hasOutingAccess } from "./outing-access.js";
import { isPendingTie, lockOuting, optionRelations, optionView, readOuting } from "./outing-v2.js";

export type VoteResolutionResult = {
  outing: Outing;
  outcome: "confirmed" | "tie" | "cancelled" | "still_open";
  winningOptionId?: string;
  tiedOptionIds?: string[];
  voting_state?: "confirmed";
  resolution_method?: Outing["resolution_method"];
  confirmed_location?: OutingVoteOption | null;
};

type Tx = Prisma.TransactionClient;

export function hasOutingEnded(outing: Outing, now = Date.now()): boolean {
  const endsAt = outing.ends_at?.getTime() ??
    (outing.scheduled_at ? outing.scheduled_at.getTime() + 6 * 3600000 : Infinity);
  return outing.status === "past" || endsAt <= now;
}

export async function tiedOptions(tx: Tx, outingId: string, roundNumber: number): Promise<string[]> {
  const rows = await tx.$queryRaw<{ option_id: string }[]>`
    SELECT option_id FROM v2_tied_options(${outingId}::uuid,${roundNumber}::int) AS tied(option_id)
    ORDER BY option_id
  `;
  return rows.map(row => row.option_id);
}

async function confirmedResult(tx: Tx, outing: Outing): Promise<VoteResolutionResult> {
  const winner = outing.winning_option_id
    ? await tx.outing_vote_options.findUnique({ where: { id: outing.winning_option_id }, include: optionRelations })
    : null;
  return {
    outing, outcome: "confirmed", winningOptionId: winner?.id,
    voting_state: "confirmed", resolution_method: outing.resolution_method, confirmed_location: winner ? optionView(winner) : null,
  };
}

async function requireCreator(tx: Tx, id: string, uid: string) {
  const row = await lockOuting(tx, id);
  if (!row || !(await hasOutingAccess(row, uid, tx))) throw new NotFoundError("Outing");
  if (row.created_by !== uid) throw new ForbiddenError("Only the outing creator can perform this action");
  return row;
}

export async function tryCloseIfAllVoted(outingId: string): Promise<VoteResolutionResult | null> {
  // The number of ballots is informational. An early ballot never closes voting.
  return closeVotingByDeadline(outingId);
}

export async function closeVotingByDeadline(outingId: string): Promise<VoteResolutionResult | null> {
  return prisma.$transaction(async tx => {
    const before = await lockOuting(tx, outingId);
    if (!before) throw new NotFoundError("Outing");
    if (before.status !== "voting" || before.vote_closed_at || !before.vote_ends_at || before.vote_ends_at > new Date()) return null;
    await tx.$queryRaw`SELECT v2_close_voting(${outingId}::uuid)::text`;
    const outing = await readOuting(outingId, tx);
    if (!outing?.vote_closed_at) return null; // single venue requires creator confirmation
    if (outing.status === "confirmed") {
      await persistOutingTransition(tx,before,outing);
      return confirmedResult(tx,outing);
    }
    const leaders = await tiedOptions(tx,outing.id,outing.current_voting_round);
    const data = { navigationSection: "voting", votingState: "tie_pending", roundNumber: String(outing.current_voting_round) };
    await notifyOutingParticipants({ outing, type: "vote", eventType: "voting_closed",
      body: outing.vote_close_reason === "zero_votes" ? "No place received votes. Waiting for the outing creator to decide."
        : "There is a tie between the proposed places. Waiting for the outing creator to decide.",
      excludeUserId: before.created_by, eventKey: `voting_tie:${outingId}:${outing.current_voting_round}`, data }, tx);
    await notifyOutingParticipants({ outing, type: "vote", eventType: "voting_closed", userIds: [before.created_by], actionRequired: true,
      body: "Your location vote needs a decision. Roll the dice or start a revote.", eventKey: `voting_tie_creator:${outingId}:${outing.current_voting_round}`, data }, tx);
    return { outing, outcome: "tie", tiedOptionIds: leaders };
  });
}

export async function breakTieRandomly(outingId: string, callerUid: string, expectedRound?: number): Promise<VoteResolutionResult> {
  const result = await prisma.$transaction(async tx => {
    const before = await requireCreator(tx, outingId, callerUid);
    const roundNumber = expectedRound ?? 1;
    if (roundNumber !== before.current_voting_round) throw new ConflictError("Voting round changed");
    if (before.status === "confirmed" && before.resolution_method === "random") return confirmedResult(tx,before);
    if (hasOutingEnded(before)) throw new ConflictError("Outing has completed");
    const round = await tx.outing_voting_rounds.findUnique({ where: { outing_id_round_number: { outing_id: outingId, round_number: roundNumber } } });
    if (!round || !isPendingTie(before,round)) throw new ConflictError("Voting is not awaiting tie resolution");
    const leaders = await tiedOptions(tx,outingId,roundNumber);
    if (leaders.length < 2) throw new ConflictError("No tie to break");
    await tx.$queryRaw`SELECT v2_resolve_tie(${outingId}::uuid,${callerUid},${roundNumber}::int)`;
    const outing = await readOuting(outingId,tx);
    if (!outing) throw new NotFoundError("Outing");
    await persistOutingTransition(tx,before,outing);
    return { ...await confirmedResult(tx,outing), tiedOptionIds: leaders };
  });
  if (result.tiedOptionIds) await emitResolutionNotifications(result);
  return result;
}

export async function confirmProposedVenue(outingId: string, callerUid: string, optionId: string): Promise<VoteResolutionResult> {
  const result = await prisma.$transaction(async tx => {
    const before = await requireCreator(tx,outingId,callerUid);
    if (before.status === "confirmed" && before.winning_option_id === optionId) return confirmedResult(tx,before);
    if (before.status !== "voting" || hasOutingEnded(before) || before.current_voting_round > 1) {
      throw new ConflictError("This outing is no longer awaiting an explicit venue decision");
    }
    const roundKey = { outing_id: outingId, round_number: before.current_voting_round };
    const round = await tx.outing_voting_rounds.findUnique({ where: { outing_id_round_number: roundKey } });
    if (!round) throw new ConflictError("No current voting round");
    const now = new Date();
    if ((round.closed_at || round.ends_at <= now) && await tx.outing_voting_round_options.count({where: roundKey}) > 1) {
      throw new ConflictError("Voting has ended. Use the round result to resolve the venue");
    }
    const option = await tx.outing_voting_round_options.findUnique({
      where: { outing_id_round_number_option_id: { ...roundKey, option_id: optionId } },
      select: { outing_vote_options_ref: true },
    });
    if (!option) throw new NotFoundError("Vote option");
    const venue = option.outing_vote_options_ref;
    if (!before.scheduled_at || (!venue.place_id && venue.latitude == null)) {
      throw new ValidationError("A confirmed outing requires a schedule and a venue with coordinates");
    }
    await tx.outing_voting_rounds.update({ where: { outing_id_round_number: roundKey }, data: {
      status: "closed", closed_at: now, close_reason: "owner_confirmed",
    } });
    await tx.outings.update({ where: { id: outingId }, data: {
      status: "confirmed", resolution_method: "owner_decision", resolved_at: now, winning_option_id: optionId,
      selected_place_id: venue.place_id, location_name: venue.snapshot_name, location_address: venue.snapshot_address,
      location_area_name: venue.snapshot_area, location_category_id: venue.category_id, location_latitude: venue.latitude,
      location_longitude: venue.longitude, cover_media_id: venue.cover_media_id,
    } });
    const outing = await readOuting(outingId,tx);
    if (!outing) throw new NotFoundError("Outing");
    await persistOutingTransition(tx,before,outing);
    return confirmedResult(tx,outing);
  });
  await emitResolutionNotifications(result).catch((error: unknown) => {
    logger.warn({ errorCode: errorCode(error) }, "Venue confirmation notification failed");
  });
  return result;
}

export async function emitResolutionNotifications(result: VoteResolutionResult): Promise<void> {
  const { outing } = result;
  const event = result.outcome === "tie" ? "outing:voting_tie_detected" :
    result.outcome === "confirmed" ? "outing:location_confirmed" : "outing:voting_round_updated";
  const kind = result.outcome === "cancelled" ? "outings" : "outing";
  await publishOutingChange(outing.id, kind, [], event, outing.current_voting_round).catch(() => {});
}

export function assertVotingOpen(outing: Outing): void {
  if (outing.status !== "voting") throw new ConflictError("Voting is not open for this outing");
  if (outing.vote_closed_at) throw new ConflictError("Voting is locked");
}

export function assertCanAddVoteOption(outing: Outing): void {
  if (outing.current_voting_round > 1) throw new ConflictError("Revote candidates are fixed");
  if (outing.status === "cancelled" || outing.status === "past") throw new ConflictError("Cannot change candidates for a closed outing");
  if (outing.vote_closed_at || outing.status === "confirmed") throw new ConflictError("Voting is locked");
}

export function assertValidStatusTransition(from: Outing["status"], to: Outing["status"]): void {
  if (from === to) return;
  const allowed: Record<Outing["status"], Outing["status"][]> = {
    draft: ["voting","cancelled"],
    voting: ["confirmed","cancelled"],
    confirmed: ["cancelled","past"],
    cancelled: [],
    past: [],
  };
  if (!allowed[from].includes(to)) throw new ValidationError(`Invalid status transition ${from} → ${to}`);
}

export async function startRevote(outingId: string, uid: string, deadline: Date, expectedRound?: number) {
  const outing = await prisma.$transaction(async tx => {
    const before = await requireCreator(tx,outingId,uid);
    const previousNumber = expectedRound ?? 1;
    if (before.current_voting_round === previousNumber + 1 && before.status === "voting" &&
        before.vote_ends_at?.getTime() === deadline.getTime()) return before;
    if (previousNumber !== before.current_voting_round) throw new ConflictError("Voting round changed");
    const round = await tx.outing_voting_rounds.findUnique({ where: { outing_id_round_number: { outing_id: outingId, round_number: previousNumber } } });
    if (!round || !isPendingTie(before,round)) throw new ConflictError("Voting is not awaiting tie resolution");
    const now = Date.now();
    if (hasOutingEnded(before)) throw new ConflictError("Outing has completed");
    if (!Number.isFinite(deadline.getTime()) || deadline.getTime() <= now || deadline.getTime() > now + 168 * 3600000 ||
        !before.scheduled_at || deadline >= before.scheduled_at) {
      throw new ValidationError("Choose a future deadline within seven days and before the outing starts");
    }
    await tx.$queryRaw`SELECT v2_resolve_tie(${outingId}::uuid,${uid},${previousNumber}::int,${deadline}::timestamptz)`;
    const after = await readOuting(outingId,tx);
    if (!after) throw new NotFoundError("Outing");
    await notifyOutingParticipants({ outing: after, type: "vote", eventType: "voting_started",
      body: "A new voting round has started. Vote for your preferred place!",
      eventKey: `revote:${outingId}:${after.current_voting_round}`,
      data: { navigationSection: "voting", roundNumber: String(after.current_voting_round) } }, tx);
    return after;
  });
  await publishOutingChange(outingId, "outing", [], "outing:voting_revote_started", outing.current_voting_round).catch(() => {});
  return outing;
}