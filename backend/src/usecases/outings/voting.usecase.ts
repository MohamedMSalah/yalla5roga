import type { Prisma } from "@prisma/client";
import { persistOutingTransition } from "../../services/notifications/outing-events.js";
import { prisma } from "../../config/database.js";
import { assertSelectablePlaces } from "../../services/places/place-selection.js";
import type { IOutingRepository } from "../../repositories/outings/i-outing.repository.js";
import { OutingRepository } from "../../repositories/outings/outing.repository.js";
import { notifyOutingParticipants } from "../../services/notifications/outing-notifier.js";
import { assertIsOutingCreator, hasOutingAccess } from "../../services/outings/outing-access.js";
import { assertEligibleVoter, listEligibleVoterIds,
} from "../../services/outings/outing-participants.js";
import {
  assertCanAddVoteOption,
  assertVotingOpen,
  breakTieRandomly,
  emitResolutionNotifications,
  hasOutingEnded,
  tryCloseIfAllVoted,
  tiedOptions,
  type VoteResolutionResult,
} from "../../services/outings/vote-resolution.js";
import { activeVotingRound, createOption, createRoundOptions, isPendingTie, lockOuting, optionRelations, optionView, outingRelations, outingView, readOuting, roundView } from "../../services/outings/outing-v2.js";
import type {
  CreateVoteOptionInput,
  Outing,
  OutingVote,
  OutingVoteOption,
} from "../../types/outings/outing.types.js";
import { ConflictError, ForbiddenError, NotFoundError, ValidationError,
} from "../../utils/errors.js";

function assertDeadlineOpen(outing: Outing): void {
  if (!outing.vote_ends_at) {
    throw new ValidationError("Outing is missing a mandatory voting deadline");
  }
  if (outing.vote_ends_at.getTime() <= Date.now()) {
    throw new ConflictError("Voting deadline has passed");
  }
  if (!outing.scheduled_at || outing.vote_ends_at >= outing.scheduled_at) {
    throw new ValidationError("Voting requires a schedule after the deadline");
  }
}

async function changeCandidates<T>(
  outingId: string,
  uid: string,
  write: (tx: Prisma.TransactionClient, lockedOuting: Outing) => Promise<T>,
): Promise<T> {
  return prisma.$transaction(async (tx) => {
    const outing = await lockOuting(tx, outingId);
    if (!outing) throw new NotFoundError("Outing");
    assertIsOutingCreator(outing, uid);
    assertCanAddVoteOption(outing);
    assertDeadlineOpen(outing);
    await tx.outing_votes.deleteMany({ where: { outing_id: outingId, round_number: outing.current_voting_round } });
    const result = await write(tx, outing);
    const updated = outingView(await tx.outings.update({
      where: { id: outingId },
      include: outingRelations,
      data: {
        status: outing.status === "draft" ? "voting" : outing.status,
        updated_at: new Date(
          Math.max(Date.now(), outing.updated_at.getTime() + 1),
        ),
      },
    }));
    await persistOutingTransition(tx, outing, updated);
    await notifyOutingParticipants(
      {
        outing: updated,
        type: "vote",
        eventType: "outing_updated",
        body: `Voting options for "${outing.title}" changed. Votes were reset � please vote again.`,
        eventKey: `vote_options_reset:${outingId}:${updated.updated_at.toISOString()}`,
        excludeUserId: uid,
        data: { navigationSection: "voting" },
      },
      tx,
    );
    return result;
  });
}

export class ListVoteOptionsUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string): Promise<OutingVoteOption[]> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    return this.outings.listVoteOptions(outingId);
  }
}

export class CreateVoteOptionUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(
    callerUid: string,
    input: Omit<CreateVoteOptionInput, "outing_id"> & { outing_id: string },
  ): Promise<OutingVoteOption> {
    if (!input.label) throw new ValidationError("label is required");
    const outing = await this.outings.findById(input.outing_id);
    if (!outing) throw new NotFoundError("Outing");
    assertIsOutingCreator(outing, callerUid);
    assertCanAddVoteOption(outing);
    assertDeadlineOpen(outing);

    return changeCandidates(outing.id, callerUid, async (tx, lockedOuting) => {
      await assertSelectablePlaces(tx, [input.place_id]);
      const option = await createOption(tx, input);
      await tx.outing_voting_round_options.create({ data: {
        outing_id: outing.id, round_number: lockedOuting.current_voting_round, option_id: option.id,
      } });
      return option;
    });
  }
}

export class DeleteVoteOptionUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(
    optionId: string,
    callerUid: string,
    outingId?: string,
  ): Promise<OutingVoteOption> {
    const option = await this.outings.findVoteOptionById(optionId);
    if (!option || (outingId && option.outing_id !== outingId)) throw new NotFoundError("Vote option");

    const outing = await this.outings.findById(option.outing_id);
    if (!outing) throw new NotFoundError("Outing");
    assertIsOutingCreator(outing, callerUid);
    assertCanAddVoteOption(outing);
    assertDeadlineOpen(outing);

    return changeCandidates(outing.id, callerUid, async tx =>
      optionView(await tx.outing_vote_options.delete({ where: { id: optionId, outing_id: outing.id }, include: optionRelations })),
    );
  }
}

export class ReplaceVoteOptionsUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(
    outingId: string,
    callerUid: string,
    options: Array<Omit<CreateVoteOptionInput, "outing_id">>,
  ): Promise<OutingVoteOption[]> {
    if (!options.length || options.length > 5) {
      throw new ValidationError("Choose between one and five vote options");
    }
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    assertIsOutingCreator(outing, callerUid);
    assertCanAddVoteOption(outing);
    assertDeadlineOpen(outing);

    return changeCandidates(outingId, callerUid, async (tx, lockedOuting) => {
      await assertSelectablePlaces(
        tx,
        options.map((o) => o.place_id),
      );
      await tx.outing_vote_options.deleteMany({ where: { outing_id: outingId },
      });

      const candidates = options.map((option, index) => {
        if (!option.label) throw new ValidationError("label is required");
        return { ...option, sort_order: option.sort_order ?? index };
      });
      const ids = await createRoundOptions(tx, outingId, lockedOuting.current_voting_round, candidates);
      const rows = await tx.outing_vote_options.findMany({
        where: { id: { in: ids } }, include: optionRelations,
      });
      const optionsById = new Map(rows.map(row => [row.id, optionView(row)]));
      return ids.map(id => optionsById.get(id)!);
    });
  }
}

export class ListVotesUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string): Promise<OutingVote[]> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    return this.outings.listVotes(outingId);
  }
}

export class CastVoteUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(
    outingId: string,
    userId: string,
    optionId: string,
    expectedRound?: number,
  ): Promise<{ vote: OutingVote; resolution: VoteResolutionResult | null }> {
    if (!optionId) throw new ValidationError("option_id is required");
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    assertVotingOpen(outing);
    await assertEligibleVoter(outing, userId);

    const option = await this.outings.findVoteOptionById(optionId);
    if (!option || option.outing_id !== outingId) {
      throw new NotFoundError("Vote option");
    }

    const vote = await this.outings.castVote({
      outing_id: outingId,
      user_id: userId,
      option_id: optionId,
      round_number: expectedRound,
    });

    const resolution = await tryCloseIfAllVoted(outingId);
    if (resolution) {
      await emitResolutionNotifications(resolution);
    }

    return { vote, resolution };
  }
}

/** Replace a complete ballot before evaluating early closure. */
export class ReplaceBallotUseCase {
  async execute(outingId: string, userId: string, optionIds: string[], expectedRound?: number) {
    if (!Array.isArray(optionIds) || optionIds.length > 5 || new Set(optionIds).size !== optionIds.length) {
      throw new ValidationError("Select up to five distinct options");
    }
    const result = await prisma.$transaction(async (tx) => {
      const outing = await lockOuting(tx, outingId);
      if (!outing) throw new NotFoundError("Outing");
      await activeVotingRound(tx, outing, expectedRound);
      const eligible = await listEligibleVoterIds(outing, tx);
      if (!eligible.includes(userId)) throw new ForbiddenError("Only outing members can vote");
      const optionCount = await tx.outing_voting_round_options.count({
        where: { outing_id: outingId, round_number: outing.current_voting_round, option_id: { in: optionIds } },
      });
      if (optionCount !== optionIds.length) throw new ValidationError("Every option must belong to this outing");
      await tx.outing_votes.deleteMany({ where: { outing_id: outingId, round_number: outing.current_voting_round, user_id: userId },
      });
      if (optionIds.length) await tx.outing_votes.createMany({ data: optionIds.map((option_id) => ({ outing_id: outingId, round_number: outing.current_voting_round, user_id: userId, option_id,
          })),
        });
      const votes = await tx.outing_votes.findMany({
        where: { outing_id: outingId, round_number: outing.current_voting_round, user_id: userId },
      });
      await tx.outings.update({ where: { id: outingId }, data: { updated_at: new Date(Math.max(Date.now(), outing.updated_at.getTime()+1)) } });
      const resolution = null;
      return { votes, resolution,
      };
    });
    if (result.resolution) await emitResolutionNotifications(result.resolution);
    return result;
  }
}

export class RemoveVoteUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string, userId: string, optionId?: string, expectedRound?: number,
  ): Promise<OutingVote> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    assertVotingOpen(outing);
    await assertEligibleVoter(outing, userId);
    return this.outings.removeVote(outingId, userId, optionId, expectedRound);
  }
}

export class TieBreakUseCase {
  async execute(
    outingId: string,
    callerUid: string,
    expectedRound?: number,
  ): Promise<VoteResolutionResult> {
    return breakTieRandomly(outingId, callerUid, expectedRound);
  }
}

export class GetVotingStateUseCase {
  async execute(outingId: string, uid: string) {
    return prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM outings WHERE id = ${outingId}::uuid FOR SHARE`;
      const outing = await readOuting(outingId,tx);
      if (!outing || !(await hasOutingAccess(outing, uid, tx))) throw new NotFoundError("Outing");
      const round = await tx.outing_voting_rounds.findUnique({
        where: { outing_id_round_number: { outing_id: outingId, round_number: outing.current_voting_round } },
        include: { outing_voting_round_options_via_outing_id_round_number: {
          include: { outing_vote_options_ref: { include: optionRelations } },
        } },
      });
      const eligible = await listEligibleVoterIds(outing, tx);
      const votes = round ? await tx.outing_votes.findMany({
        where: { outing_id: outingId, round_number: round.round_number, ...(round.status === "active" && { user_id: { in: eligible } }) },
      }) : [];
      const counts = new Map<string, number>();
      for (const vote of votes) counts.set(vote.option_id, (counts.get(vote.option_id) ?? 0) + 1);
      const tiedOptionIds = round && isPendingTie(outing,round)
        ? await tiedOptions(tx, outingId, round.round_number)
        : [];
      const isTied = tiedOptionIds.length >= 2;
      const isConfirmed = outing.status === "confirmed" || Boolean(outing.resolved_at);
      const voting_state = outing.status === "cancelled" ? "cancelled" : isConfirmed ? "confirmed" : isTied ? "tie_pending" : outing.current_voting_round > 1 ? "revote_active" : "active";
      const options = round?.outing_voting_round_options_via_outing_id_round_number.map(({ outing_vote_options_ref: option }) => ({
        ...optionView(option), persisted_vote_count: counts.get(option.id) ?? 0,
      })).sort((a,b) => a.sort_order-b.sort_order || a.id.localeCompare(b.id)) ?? [];
      const current_round = round ? roundView(round,outing) : null;
      return { outing, current_round, voting_state, resolution_method: outing.resolution_method,
        can_resolve_tie: isTied && outing.created_by === uid && !hasOutingEnded(outing),
        options, votes,
        tiedOptionIds: isTied ? tiedOptionIds : [],
        eligible_voter_count: eligible.length, isTied, isClosed: Boolean(outing.vote_closed_at) || outing.status !== "voting" };
    });
  }
}

export class CancelOutingUseCase {
  constructor(
    private readonly outings: IOutingRepository = new OutingRepository(),
  ) {}

  async execute(outingId: string, callerUid: string): Promise<Outing> {
    const outing = await this.outings.findById(outingId);
    if (!outing) throw new NotFoundError("Outing");
    assertIsOutingCreator(outing, callerUid);
    if (outing.status === "cancelled") return outing;
    if (outing.status === "past") {
      throw new ConflictError("Past outings cannot be cancelled");
    }
    const cancelled = await this.outings.update(outingId, { status: "cancelled",
    });

    return cancelled;
  }
}
