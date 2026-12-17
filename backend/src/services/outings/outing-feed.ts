import type { media_assets, Prisma } from "@prisma/client";
import { PlaceRatingStatisticsRepository } from "../../repositories/places/place-rating-statistics.repository.js";
import type { AttendanceStatus, Outing } from "../../types/outings/outing.types.js";
import { entityImageUrl } from "../media/entity-image.js";
import { isPendingTie, optionRelations, optionView, roundView } from "./outing-v2.js";
import { hasOutingEnded } from "./vote-resolution.js";

type Participant = {
  outing_id: string;
  user_id: string;
  name: string;
  media_id: string | null;
  external_url: string | null;
  media_status: media_assets["status"] | null;
  status: AttendanceStatus | null;
  updated_at: Date | null;
};

function byOuting<T extends { outing_id: string }>(rows: T[]) {
  const groups = new Map<string, T[]>();
  for (const row of rows) {
    const group = groups.get(row.outing_id);
    if (group) group.push(row);
    else groups.set(row.outing_id, [row]);
  }
  return groups;
}

/** Read the list projection in the same snapshot as the caller-scoped outing list. */
export async function readOutingFeedDetails(tx: Prisma.TransactionClient, outings: Outing[], uid: string) {
  const voting = outings.filter(outing => outing.status === "voting");
  if (!voting.length) return {};
  const ids = voting.map(outing => outing.id);
  const [scope, participants, votes] = await Promise.all([
    tx.outings.findMany({
      where: { id: { in: ids } },
      select: { id: true, outing_voting_rounds_ref: {
        include: { outing_voting_round_options_via_outing_id_round_number: {
          include: { outing_vote_options_ref: { include: optionRelations } },
        } },
      } },
    }),
    tx.$queryRaw<Participant[]>`
      SELECT p.outing_id, p.user_id, u.name, m.id AS media_id, m.external_url,
             m.status AS media_status, a.status, a.updated_at
      FROM outing_participants p
      JOIN users u ON u.id = p.user_id
      LEFT JOIN media_assets m ON m.id = u.profile_media_id
      LEFT JOIN outing_attendance a ON a.outing_id = p.outing_id AND a.user_id = p.user_id
      WHERE p.outing_id = ANY(${ids}::uuid[]) AND v2_can_participate(p.outing_id, p.user_id)
      ORDER BY p.outing_id, u.name, u.id
    `,
    tx.$queryRaw<{ outing_id: string; option_id: string; user_id: string }[]>`
      SELECT v.outing_id, v.option_id, v.user_id
      FROM outing_votes v
      JOIN outings o ON o.id = v.outing_id AND o.current_round_number = v.round_number
      WHERE v.outing_id = ANY(${ids}::uuid[])
    `,
  ]);
  const rounds = new Map(scope.map(row => [row.id, row.outing_voting_rounds_ref]));
  const participantsByOuting = byOuting(participants);
  const votesByOuting = byOuting(votes);
  const options = await new PlaceRatingStatisticsRepository().attach(
    scope.flatMap(({ outing_voting_rounds_ref: round }) =>
      (round?.outing_voting_round_options_via_outing_id_round_number ?? []).map(
        ({ outing_vote_options_ref: option }) => optionView(option),
      )), option => option.place_id, tx,
  );
  const optionsByOuting = byOuting(options);
  return Object.fromEntries(voting.map(outing => {
    const round = rounds.get(outing.id);
    const roster = participantsByOuting.get(outing.id) ?? [];
    const eligible = new Set(roster.map(row => row.user_id));
    const ballots = (votesByOuting.get(outing.id) ?? [])
      .filter(row => round?.status !== "active" || eligible.has(row.user_id));
    const counts = new Map<string, number>();
    for (const { option_id } of ballots) counts.set(option_id, (counts.get(option_id) ?? 0) + 1);
    const candidates = (optionsByOuting.get(outing.id) ?? [])
      .map(option => ({ ...option, vote_count: counts.get(option.id) ?? 0 }))
      .sort((a, b) => a.sort_order - b.sort_order || a.id.localeCompare(b.id));
    const highest = Math.max(0, ...candidates.map(option => option.vote_count));
    const leaders = round && isPendingTie(outing, round)
      ? candidates.filter(option => option.vote_count === highest).map(option => option.id).sort()
      : [];
    const tie = leaders.length >= 2;
    return [outing.id, {
      voting: {
        current_round: round ? roundView(round, outing) : null,
        voting_state: outing.resolved_at ? "confirmed" : tie ? "tie_pending"
          : outing.current_voting_round > 1 ? "revote_active" : "active",
        isClosed: Boolean(outing.vote_closed_at),
        can_resolve_tie: tie && outing.created_by === uid && !hasOutingEnded(outing),
        tiedOptionIds: tie ? leaders : [],
        options: candidates,
        my_option_ids: ballots.filter(row => row.user_id === uid).map(row => row.option_id),
        voted_count: new Set(ballots.map(row => row.user_id)).size,
        eligible_voter_count: eligible.size,
      },
      attendance: eligible.has(uid) ? roster.map(row => ({
        outing_id: row.outing_id,
        user_id: row.user_id,
        status: row.status ?? (row.user_id === outing.created_by ? "going" : "no_response"),
        updated_at: row.updated_at,
        users: { name: row.name, image_url: entityImageUrl(row.media_id && row.media_status
          ? { id: row.media_id, status: row.media_status, external_url: row.external_url } : null) },
      })) : null,
    }];
  }));
}
