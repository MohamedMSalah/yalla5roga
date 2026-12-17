import { createHash, randomUUID } from "node:crypto";
import type { outing_participants, outing_voting_rounds, Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { entityImageSelect, entityImageUrl } from "../media/entity-image.js";
import type { CreateVoteOptionInput, Outing, OutingGuest, OutingVoteOption, OutingVibe } from "../../types/outings/outing.types.js";
import { ConflictError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { deletedAccountPlaceholder } from "../users/account-deletion-access.js";

export const outingRelations = {
  outing_voting_rounds_ref: true,
  media_assets_ref: { select: entityImageSelect },
  users_ref: { select: { status: true } },
} satisfies Prisma.outingsInclude;

const wireResolution = {
  direct: "direct",
  highest_votes: "votes",
  revote: "votes",
  random_tie_break: "random",
  owner_decision: "creator",
} as const;

export function outingView(row: Prisma.outingsGetPayload<{ include: typeof outingRelations }>): Outing {
  const { outing_type, selected_place_id, location_area_name, current_round_number,
    outing_voting_rounds_ref: round, media_assets_ref, cover_media_id,
    cancelled_at, users_ref, ...rest } = row;
  return {
    ...rest,
    created_by: users_ref.status === "deletion_pending" || users_ref.status === "deleted" ? deletedAccountPlaceholder : row.created_by,
    type: outing_type,
    location_place_id: selected_place_id,
    location_area: location_area_name,
    image_url: entityImageUrl(media_assets_ref) ?? "",
    current_voting_round: current_round_number ?? 1,
    vote_ends_at: round?.ends_at ?? null,
    vote_closed_at: round?.closed_at ?? null,
    vote_close_reason: row.resolution_method === "random_tie_break" ? "tie_break" : round?.close_reason ?? null,
    vote_deadline_hours: round ? Math.min(168, Math.max(1,
      Math.ceil((round.ends_at.getTime() - round.starts_at.getTime()) / 3_600_000))) : null,
    resolution_method: row.resolution_method ? wireResolution[row.resolution_method] : null,
  };
}

export async function readOuting(id: string, db: Prisma.TransactionClient = prisma) {
  const row = await db.outings.findUnique({ where: { id }, include: outingRelations });
  return row ? outingView(row) : null;
}

export async function lockOuting(tx: Prisma.TransactionClient, id: string) {
  await tx.$queryRaw`SELECT id FROM outings WHERE id=${id}::uuid FOR UPDATE`;
  return readOuting(id, tx);
}

/** Stable UUID for the existing wire key. V2 uses (outing_id, round_number). */
export function outingRoundId(id: string, number: number) {
  const hash = createHash("sha256").update(`outing-round:${id}:${number}`).digest("hex");
  return `${hash.slice(0, 8)}-${hash.slice(8, 12)}-5${hash.slice(13, 16)}-a${hash.slice(17,20)}-${hash.slice(20,32)}`;
}

export function roundView(round: outing_voting_rounds, outing: Outing) {
  return {
    ...round, id: outingRoundId(round.outing_id, round.round_number),
    status: outing.status === "confirmed" && outing.winning_option_id ? "confirmed"
      : isPendingTie(outing, round) ? "tie_pending" : round.status,
  };
}

export function isPendingTie(outing: Outing, round: Pick<outing_voting_rounds, "status" | "close_reason">) {
  return outing.status === "voting" && round.status === "closed" &&
    (round.close_reason === "tie" || round.close_reason === "zero_votes");
}

export function outingVibe(categoryId?: string | null, groupId?: string | null): OutingVibe {
  if (categoryId === "cinemas") return "movie";
  if (groupId === "food_drinks") return "food";
  if (groupId === "outdoor") return "outdoor";
  return "activity";
}

export const optionRelations = {
  media_assets_ref: { select: entityImageSelect },
  place_categories_ref: { select: { category_group_id: true } },
} satisfies Prisma.outing_vote_optionsInclude;

export const approvedVenueImages = {
  where: { publication_status: "published", identity_status: "verified", media_assets_ref: {
    status: "ready", visibility: "public",
    media_provenance_via_media_asset_id: { some: { rights_status: "approved", availability_status: "available" } },
  } },
  orderBy: [{ image_role: "asc" }, { sort_order: "asc" }, { id: "asc" }],
  take: 1,
  select: { media_asset_id: true, media_assets_ref: { select: entityImageSelect } },
} satisfies Prisma.places$place_images_via_place_idArgs;

export function optionView(row: Prisma.outing_vote_optionsGetPayload<{ include: typeof optionRelations }>): OutingVoteOption {
  const { snapshot_name, snapshot_area, snapshot_address, media_assets_ref, place_categories_ref, cover_media_id, ...rest } = row;
  return {
    ...rest, label: snapshot_name, area: snapshot_area ?? "", address: snapshot_address,
    image_url: entityImageUrl(media_assets_ref) ?? "", vibe: outingVibe(row.category_id, place_categories_ref?.category_group_id),
  };
}

const venueSnapshotSelect = {
  id: true, name: true, address: true, latitude: true, longitude: true, category_id: true,
  areas_ref: { select: { name_en: true } },
  place_images_via_place_id: approvedVenueImages,
} satisfies Prisma.placesSelect;

type VenueSnapshotRow = Prisma.placesGetPayload<{ select: typeof venueSnapshotSelect }>;

function venueSnapshot(venue: VenueSnapshotRow | null | undefined) {
  if (!venue) throw new NotFoundError("Place");
  return {
    selected_place_id: venue.id, location_name: venue.name, location_address: venue.address,
    location_category_id: venue.category_id, location_area_name: venue.areas_ref.name_en,
    location_latitude: venue.latitude, location_longitude: venue.longitude,
    cover_media_id: venue.place_images_via_place_id[0]?.media_asset_id ?? null,
  };
}

export async function placeSnapshot(tx: Prisma.TransactionClient, id: string) {
  return venueSnapshot(await tx.places.findUnique({ where: { id }, select: venueSnapshotSelect }));
}

function optionData(input: CreateVoteOptionInput, venue: ReturnType<typeof venueSnapshot> | null) {
  const latitude = venue ? venue.location_latitude : input.latitude ?? null;
  const longitude = venue ? venue.location_longitude : input.longitude ?? null;
  if ((latitude === null) !== (longitude === null)) throw new ValidationError("Provide both coordinates for a location");
  if (latitude === null) throw new ValidationError("A voting candidate needs a catalog venue or coordinates");
  return {
    outing_id: input.outing_id,
    place_id: venue?.selected_place_id,
    snapshot_name: venue ? venue.location_name : input.label,
    snapshot_area: venue ? venue.location_area_name : input.area,
    snapshot_address: venue ? venue.location_address : input.address,
    category_id: venue ? venue.location_category_id : input.category_id || null,
    latitude, longitude, cover_media_id: venue?.cover_media_id, sort_order: input.sort_order,
  } satisfies Prisma.outing_vote_optionsCreateManyInput;
}

export async function createOption(tx: Prisma.TransactionClient, input: CreateVoteOptionInput) {
  const venue = input.place_id ? await placeSnapshot(tx, input.place_id) : null;
  return optionView(await tx.outing_vote_options.create({
    data: optionData(input, venue), include: optionRelations,
  }));
}

export async function createRoundOptions(
  tx: Prisma.TransactionClient,
  outingId: string,
  roundNumber: number,
  options: Omit<CreateVoteOptionInput, "outing_id">[],
): Promise<string[]> {
  if (!options.length) return [];
  const placeIds = [...new Set(options.flatMap(({ place_id }) => place_id ? [place_id.toLowerCase()] : []))];
  const venues = placeIds.length ? await tx.places.findMany({
    where: { id: { in: placeIds } }, select: venueSnapshotSelect,
  }) : [];
  const venuesById = new Map(venues.map(venue => [venue.id, venue]));
  const rows = options.map(input => {
    const venue = input.place_id ? venueSnapshot(venuesById.get(input.place_id.toLowerCase())) : null;
    return { id: randomUUID(), ...optionData({ ...input, outing_id: outingId }, venue) };
  });
  await tx.outing_vote_options.createMany({ data: rows });
  await tx.outing_voting_round_options.createMany({
    data: rows.map(({ id }) => ({ outing_id: outingId, round_number: roundNumber, option_id: id })),
  });
  return rows.map(({ id }) => id);
}

export async function activeVotingRound(tx: Prisma.TransactionClient, outing: Outing, expectedRound?: number) {
  if ((expectedRound ?? 1) !== outing.current_voting_round) throw new ConflictError("Voting round changed");
  const round = await tx.outing_voting_rounds.findUnique({
    where: { outing_id_round_number: { outing_id: outing.id, round_number: outing.current_voting_round } },
  });
  const now = new Date();
  if (outing.status !== "voting" || !round || round.status !== "active" || round.starts_at > now || round.ends_at <= now) {
    throw new ConflictError("Voting is closed");
  }
  return round;
}

export function guestView(row: outing_participants, users?: OutingGuest["users"]): OutingGuest {
  return { outing_id: row.outing_id, user_id: row.user_id, status: row.status, invited_at: row.invited_at ?? row.created_at, ...(users && { users }) };
}
