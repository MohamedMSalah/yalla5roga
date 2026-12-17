import {enqueueInvitation} from "../../services/whatsapp/invitations.js";
import type { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { ConflictError, ForbiddenError, NotFoundError, ValidationError } from "../../utils/errors.js";
import { assertSelectablePlaces } from "../../services/places/place-selection.js";
import { ValidateMeetupSelectionService } from "../../services/meetups/validate-meetup-selection.service.js";
import { persistOutingTransition } from "../../services/notifications/outing-events.js";
import { notifyOutingParticipants } from "../../services/notifications/outing-notifier.js";
import { outingAccessWhere } from "../../services/outings/outing-access.js";
import { assertEligibleVoter } from "../../services/outings/outing-participants.js";
import { entityImageSelect, entityImageUrl } from "../../services/media/entity-image.js";
import { activeVotingRound, createOption, createRoundOptions, guestView, lockOuting, optionRelations, optionView,
  outingRelations, outingView, placeSnapshot, readOuting } from "../../services/outings/outing-v2.js";
import { readDraft, draftRelations, draftView, draftWrite } from "./outing-drafts-v2.js";
import { CatalogRepository } from "../../repositories/places/catalog.repository.js";
import type {
  AddGuestInput, CastVoteInput, CreateOutingDraftInput, CreateOutingInput, CreateVoteOptionInput,
  Outing, OutingAttendance, OutingDraft, OutingGuest, OutingVote, OutingVoteOption,
  SavedOuting, SavedPlace, UpdateOutingDraftInput, UpdateOutingInput, UpsertAttendanceInput,
} from "../../types/outings/outing.types.js";

type Tx = Prisma.TransactionClient;
const invitationLifetimeMs = 7 * 24 * 3_600_000;

function savedPlaceView({ preferred_transport_mode, ...saved }: SavedPlaceRow): SavedPlace {
  return { ...saved, preferred_transportation_mode: preferred_transport_mode };
}
type SavedPlaceRow = Prisma.saved_placesGetPayload<object>;

function manualDestination(data: CreateOutingInput | UpdateOutingInput) {
  const { location_latitude, location_longitude } = data;
  return {
    location_name: data.location_name,
    location_area_name: data.location_area,
    location_address: data.location_address,
    location_category_id: data.location_category_id === "" ? null : data.location_category_id,
    location_latitude,
    location_longitude,
  };
}

export class OutingDatasource {
  constructor(private readonly meetupSelection = new ValidateMeetupSelectionService()) {}

  findById(id: string): Promise<Outing | null> { return readOuting(id); }

  async findMany(): Promise<Outing[]> {
    const rows = await prisma.outings.findMany({ include: outingRelations, orderBy: { created_at: "desc" } });
    return rows.map(outingView);
  }

  async findByGroupId(groupId: string, userId?: string): Promise<Outing[]> {
    const rows = await prisma.outings.findMany({
      where: { group_id: groupId, ...(userId && outingAccessWhere(userId)) },
      include: outingRelations, orderBy: { scheduled_at: "desc" },
    });
    return rows.map(outingView);
  }

  async findByUserId(userId: string, db: Tx = prisma): Promise<Outing[]> {
    const rows = await db.outings.findMany({ where: outingAccessWhere(userId), include: outingRelations, orderBy: { created_at: "desc" } });
    return rows.map(outingView);
  }

  async create(data: CreateOutingInput): Promise<Outing> {
    const selection = data.smart_meetup_selection;
    if (selection) this.meetupSelection.requireMatchingSelection(data, selection);
    const create = async (tx: Tx) => {
      if (data.create_request_key) {
        const requestKey = `${data.created_by}:${data.create_request_key}`;
        await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${requestKey},0))`;
        const existing = await tx.outings.findUnique({
          where: { created_by_create_request_key: { created_by: data.created_by, create_request_key: data.create_request_key } },
          include: outingRelations,
        });
        if (existing) return outingView(existing);
      }

      if (data.group_id) {
        await tx.$queryRaw`SELECT id FROM groups WHERE id=${data.group_id}::uuid FOR UPDATE`;
        const member = await tx.group_members.findUnique({
          where: { group_id_user_id: { group_id: data.group_id, user_id: data.created_by }, users_ref: { status: "active" } },
          select: { user_id: true },
        });
        if (!member) throw new ForbiddenError("Current group membership required");
      }

      const options = data.initial_vote_options ?? [];
      if (selection) await this.meetupSelection.execute(tx, data, selection);
      await assertSelectablePlaces(tx, [data.location_place_id, ...options.map(option => option.place_id)]);
      const destination = selection && options.length > 0 ? manualDestination({})
        : data.location_place_id ? await placeSnapshot(tx, data.location_place_id) : manualDestination(data);
      const status = data.status ?? (data.location_place_id || data.location_name ? "confirmed" : "draft");
      if (status === "confirmed" && (!data.scheduled_at || !destination.location_name?.trim() ||
          (!data.location_place_id && (destination.location_latitude == null || destination.location_longitude == null)))) {
        throw new ValidationError("A confirmed outing requires a schedule and a fixed venue with coordinates");
      }
      if ((destination.location_latitude == null) !== (destination.location_longitude == null)) {
        throw new ValidationError("Provide both venue coordinates");
      }
      const type = data.type ?? (data.occasion && data.occasion !== "none" ? "special_event" : "group");
      const guestIds = [...new Set(data.guest_user_ids ?? [])].filter(uid => uid !== data.created_by);
      const invitees = await tx.users.findMany({
        where: { status: "active", id: { not: data.created_by }, OR: [
          { id: { in: guestIds } }, { phone: { in: data.guest_phones ?? [] } },
        ] },
        select: { id: true, phone:true },
      });
      if (guestIds.some(uid => !invitees.some(user => user.id === uid))) throw new ValidationError("Select active registered invitees");
      if (type === "special_event" && !data.group_id && (status === "confirmed" || status === "voting") && !invitees.length) {
        throw new ValidationError("A standalone event requires a registered invitee");
      }

      const now = new Date();
      const outing = await tx.outings.create({
        data: {
          ...destination, group_id: data.group_id, created_by: data.created_by, title: data.title,
          outing_type: type, occasion: data.occasion ?? "none", status, scheduled_at: data.scheduled_at,
          ends_at: data.ends_at, create_request_key: data.create_request_key,
          ...(status === "confirmed" && { resolution_method: "direct", resolved_at: now }),
        },
      });
      await tx.outing_participants.create({ data: {
        outing_id: outing.id, user_id: data.created_by, participation_source: "creator",
        status: "accepted", accepted_at: now,
      } });
      if (data.group_id) await tx.$executeRaw`
        INSERT INTO outing_participants(outing_id,user_id,participation_source,status,accepted_at)
        SELECT ${outing.id}::uuid,m.user_id,'group_membership','accepted',${now}
        FROM group_members m JOIN users u ON u.id=m.user_id AND u.status='active'
        WHERE m.group_id=${data.group_id}::uuid AND m.user_id<>${data.created_by}
        ON CONFLICT (outing_id,user_id) DO NOTHING
      `;
      const added = await tx.outing_participants.createManyAndReturn({ data: invitees.map(({ id }) => ({
        outing_id: outing.id, user_id: id, participation_source: "explicit_invitation",
        invited_by_user_id: data.created_by, status: "pending", invited_at: now,
        expires_at: new Date(now.getTime() + invitationLifetimeMs),
      })), skipDuplicates: true });
      const unregistered=(data.guest_phones??[]).filter(phone=>!invitees.some(user=>user.phone===phone));
      if(unregistered.length){
        const existing=await tx.users.findMany({where:{phone:{in:unregistered}},select:{phone:true}});
        const pending=await tx.outing_phone_invitations.createManyAndReturn({data:unregistered
          .filter(phone=>!existing.some(u=>u.phone===phone)).map(phone=>({outing_id:outing.id,phone,
            expires_at:new Date(Math.min(now.getTime()+invitationLifetimeMs,outing.scheduled_at?.getTime()??Infinity))})),skipDuplicates:true});
        for(const invite of pending)await enqueueInvitation(tx,invite.id,type==="group"?"outing":"special_event",invite.phone);
      }
      await tx.outing_attendance.create({ data: { outing_id: outing.id, user_id: data.created_by, status: "going" } });

      const deadline = data.vote_ends_at ?? (data.vote_deadline_hours ? new Date(now.getTime() + data.vote_deadline_hours * 3_600_000) : null);
      if (status === "voting" && !deadline) throw new ValidationError("Voting requires a deadline");
      if (deadline && status !== "confirmed") {
        if (deadline <= now) throw new ValidationError("Voting deadline must be in the future");
        await tx.outing_voting_rounds.create({ data: { outing_id: outing.id, round_number: 1, starts_at: now, ends_at: deadline, status: "active" } });
        await createRoundOptions(tx, outing.id, 1, options.map((option, index) => ({
          ...option, sort_order: index,
        })));
        await tx.outings.update({ where: { id: outing.id }, data: { current_round_number: 1 } });
      }
      const created = await readOuting(outing.id, tx);
      if (!created) throw new NotFoundError("Outing");
      await persistOutingTransition(tx, null, created);
      for (const invited of added) await this.notifyGuest(tx, created, guestView(invited));
      return created;
    };
    return selection ? this.meetupSelection.transaction(create) : prisma.$transaction(create);
  }

  update(id: string, data: UpdateOutingInput): Promise<Outing> {
    return prisma.$transaction(async tx => {
      const before = await lockOuting(tx, id);
      if (!before) throw new NotFoundError("Outing");
      if (before.status === "cancelled" && data.status === "cancelled") return before;
      if (before.status === "cancelled" || before.status === "past") throw new ConflictError("Cannot edit a closed outing");
      if (data.group_id !== undefined && data.group_id !== before.group_id) throw new ConflictError("An outing's group cannot be changed");
      const changesDeadline = data.vote_ends_at !== undefined || data.vote_deadline_hours !== undefined;
      if (changesDeadline && (before.vote_closed_at || before.current_voting_round > 1 || before.status === "confirmed")) {
        throw new ConflictError("The voting round deadline is locked");
      }
      const manual = manualDestination(data);
      const changesLocation = data.location_place_id !== undefined || Object.values(manual).some(value => value !== undefined);
      if ((before.status === "confirmed" || before.winning_option_id) && changesLocation) {
        throw new ConflictError("Confirmed winning place cannot be changed");
      }
      if (changesLocation && data.location_place_id) await assertSelectablePlaces(tx, [data.location_place_id]);
      const destination = data.location_place_id ? await placeSnapshot(tx, data.location_place_id)
        : { ...manual, selected_place_id: data.location_place_id, ...(data.location_place_id === null && { cover_media_id: null }) };

      const now = new Date();
      if (changesDeadline) {
        const deadline = data.vote_ends_at ?? (data.vote_deadline_hours ? new Date(now.getTime() + data.vote_deadline_hours * 3_600_000) : null);
        const schedule = data.scheduled_at === undefined ? before.scheduled_at : data.scheduled_at;
        if (!deadline || deadline <= now || (schedule && deadline >= schedule)) {
          throw new ValidationError("Voting deadline must be in the future and before the outing");
        }
        const key = { outing_id: id, round_number: before.current_voting_round };
        await tx.outing_voting_rounds.upsert({ where: { outing_id_round_number: key },
          create: { ...key, starts_at: now, ends_at: deadline, status: "active" },
          update: { ends_at: deadline },
        });
      }
      if (data.status === "voting" && !changesDeadline && (!before.vote_ends_at || before.vote_ends_at <= now)) {
        throw new ConflictError("Voting requires an active deadline");
      }
      if (data.status === "cancelled") {
        await tx.outing_voting_rounds.updateMany({ where: { outing_id: id, status: "active" },
          data: { status: "cancelled", closed_at: now, close_reason: "cancelled" },
        });
      }
      const saved = outingView(await tx.outings.update({
        where: { id }, include: outingRelations, data: {
          ...destination, title: data.title, occasion: data.occasion, outing_type: data.type, status: data.status,
          scheduled_at: data.scheduled_at, ends_at: data.ends_at,
          current_round_number: changesDeadline ? before.current_voting_round : undefined,
          cancelled_at: data.status === "cancelled" ? now : undefined,
        },
      }));
      await persistOutingTransition(tx, before, saved);
      return saved;
    });
  }

  delete(id: string): Promise<Outing> {
    return prisma.$transaction(async tx => {
      const before = await lockOuting(tx, id);
      if (!before) throw new NotFoundError("Outing");
      await tx.outings.delete({ where: { id } });
      return before;
    });
  }

  listAttendance(outingId: string): Promise<OutingAttendance[]> {
    return prisma.outing_attendance.findMany({ where: { outing_id: outingId } });
  }

  upsertAttendance(data: UpsertAttendanceInput): Promise<OutingAttendance> {
    return prisma.$transaction(async tx => {
      const outing = await lockOuting(tx, data.outing_id);
      if (!outing || outing.status === "past" || outing.status === "cancelled") throw new ConflictError("Attendance is closed for this outing");
      await assertEligibleVoter(outing, data.user_id, tx);
      const where = { outing_id_user_id: { outing_id: data.outing_id, user_id: data.user_id } };
      const prior = await tx.outing_attendance.findUnique({ where });
      const status = data.user_id === outing.created_by ? "going" : data.status;
      if (prior?.status === status) return prior;
      const row = await tx.outing_attendance.upsert({ where, create: { ...data, status }, update: { status, updated_at: new Date() } });
      if (data.user_id !== outing.created_by) await notifyOutingParticipants({
        outing, type: "outing", eventType: "attendance_changed", body: "A participant updated their attendance.",
        userIds: [outing.created_by],
        eventKey: `attendance:${outing.id}:${data.user_id}:${row.status}:${row.updated_at.toISOString()}`,
      }, tx);
      return row;
    });
  }

  async listGuests(outingId: string): Promise<OutingGuest[]> {
    const rows = await prisma.outing_participants.findMany({
      where: { outing_id: outingId, participation_source: "explicit_invitation", users_via_user_id: { status: "active" } },
      include: { users_via_user_id: { select: { name: true, media_assets_ref: { select: entityImageSelect } } } },
      orderBy: [{ created_at: "asc" }, { user_id: "asc" }],
    });
    return rows.map(row => guestView(row, {
      name: row.users_via_user_id.name, image_url: entityImageUrl(row.users_via_user_id.media_assets_ref),
    }));
  }

  private async notifyGuest(tx: Tx, outing: Outing, guest: OutingGuest) {
    await notifyOutingParticipants({
      outing, type: "invitation", eventType: "outing_invite", body: `You were invited to "${outing.title}".`,
      eventKey: `outing_invite:${outing.id}:${guest.user_id}:${guest.invited_at.toISOString()}`,
      userIds: [guest.user_id], actionRequired: true,
    }, tx);
  }

  addGuest(data: AddGuestInput): Promise<OutingGuest> {
    return prisma.$transaction(async tx => {
      const outing = await lockOuting(tx, data.outing_id);
      if (!outing) throw new NotFoundError("Outing");
      if (outing.status === "cancelled" || outing.status === "past") throw new ConflictError("This outing is closed");
      if (outing.created_by === data.user_id) throw new ValidationError("Owner is already a member of this outing");
      if (!await tx.users.findUnique({ where: { id: data.user_id, status: "active" }, select: { id: true } })) throw new NotFoundError("User");
      const now = new Date();
      const key = { outing_id: outing.id, user_id: data.user_id };
      const where = { outing_id_user_id: key };
      const existing = await tx.outing_participants.findUnique({ where });
      if (existing?.status === "accepted" || (existing?.status === "pending" && existing.expires_at && existing.expires_at > now)) {
        return guestView(existing);
      }
      const fields = {
        participation_source: "explicit_invitation", invited_by_user_id: outing.created_by,
        status: "pending", invited_at: now, expires_at: new Date(now.getTime() + invitationLifetimeMs), accepted_at: null,
      } satisfies Prisma.outing_participantsUncheckedUpdateInput;
      const guest = guestView(await tx.outing_participants.upsert({ where, create: { ...key, ...fields }, update: fields }));
      await this.notifyGuest(tx, outing, guest);
      return guest;
    });
  }

  removeGuest(outingId: string, userId: string): Promise<OutingGuest> {
    return prisma.$transaction(async tx => {
      const outing = await lockOuting(tx, outingId);
      if (!outing) throw new NotFoundError("Outing");
      const where = { outing_id_user_id: { outing_id: outingId, user_id: userId }, participation_source: "explicit_invitation" as const };
      const existing = await tx.outing_participants.findUnique({ where });
      if (!existing) throw new NotFoundError("Invitation");
      if (!outing.group_id && outing.type === "special_event" && ["voting","confirmed"].includes(outing.status) &&
          ["pending","accepted"].includes(existing.status) && await tx.outing_participants.count({ where: {
            outing_id: outingId, participation_source: "explicit_invitation", status: { in: ["pending","accepted"] },
          } }) <= 1) throw new ConflictError("A published standalone event requires an invitee");
      return guestView(await tx.outing_participants.update({ where, data: { status: "revoked" } }));
    });
  }

  async listVoteOptions(outingId: string): Promise<OutingVoteOption[]> {
    const outing = await readOuting(outingId);
    if (!outing) throw new NotFoundError("Outing");
    const rows = await prisma.outing_vote_options.findMany({
      where: { outing_id: outingId, outing_voting_round_options_via_option_id_outing_id: { some: { round_number: outing.current_voting_round } } },
      include: optionRelations, orderBy: [{ sort_order: "asc" }, { id: "asc" }],
    });
    return rows.map(optionView);
  }

  createVoteOption(data: CreateVoteOptionInput): Promise<OutingVoteOption> {
    return prisma.$transaction(tx => createOption(tx, data));
  }

  async findVoteOptionById(id: string): Promise<OutingVoteOption | null> {
    const row = await prisma.outing_vote_options.findUnique({ where: { id }, include: optionRelations });
    return row ? optionView(row) : null;
  }

  async deleteVoteOption(id: string): Promise<OutingVoteOption> {
    return optionView(await prisma.outing_vote_options.delete({ where: { id }, include: optionRelations }));
  }

  async listVotes(outingId: string): Promise<OutingVote[]> {
    const outing = await readOuting(outingId);
    if (!outing) throw new NotFoundError("Outing");
    return prisma.outing_votes.findMany({ where: { outing_id: outingId, round_number: outing.current_voting_round } });
  }

  castVote(data: CastVoteInput): Promise<OutingVote> {
    return prisma.$transaction(async tx => {
      const outing = await lockOuting(tx, data.outing_id);
      if (!outing) throw new NotFoundError("Outing");
      await assertEligibleVoter(outing, data.user_id, tx);
      const round = await activeVotingRound(tx, outing, data.round_number);
      const candidate = { outing_id: outing.id, round_number: round.round_number, option_id: data.option_id };
      if (!await tx.outing_voting_round_options.findUnique({ where: { outing_id_round_number_option_id: candidate } })) {
        throw new ConflictError("Location is not eligible in this round");
      }
      const key = { ...candidate, user_id: data.user_id };
      const vote = await tx.outing_votes.upsert({ where: { outing_id_round_number_option_id_user_id: key }, create: key, update: {} });
      await tx.outings.update({ where: { id: outing.id }, data: { updated_at: new Date() } });
      return vote;
    });
  }

  removeVote(outingId: string, userId: string, optionId?: string, expectedRound?: number): Promise<OutingVote> {
    return prisma.$transaction(async tx => {
      const outing = await lockOuting(tx, outingId);
      if (!outing) throw new NotFoundError("Outing");
      await assertEligibleVoter(outing, userId, tx);
      const round = await activeVotingRound(tx, outing, expectedRound);
      const where = { outing_id: outingId, round_number: round.round_number, user_id: userId, option_id: optionId };
      const vote = await tx.outing_votes.findFirstOrThrow({ where, orderBy: { option_id: "asc" } });
      await tx.outing_votes.deleteMany({ where });
      await tx.outings.update({ where: { id: outing.id }, data: { updated_at: new Date() } });
      return vote;
    });
  }

  clearVotes(outingId: string): Promise<number> {
    return prisma.$transaction(async tx => {
      const outing = await lockOuting(tx, outingId);
      if (!outing) throw new NotFoundError("Outing");
      const round = await activeVotingRound(tx, outing, 1);
      return (await tx.outing_votes.deleteMany({ where: { outing_id: outingId, round_number: round.round_number } })).count;
    });
  }

  findDraftById(id: string): Promise<OutingDraft | null> { return readDraft(prisma, id); }

  async listDraftsByUser(userId: string): Promise<OutingDraft[]> {
    const drafts = await prisma.outing_drafts.findMany({ where: { user_id: userId }, include: draftRelations, orderBy: { updated_at: "desc" } });
    return drafts.map(draftView);
  }

  createDraft(data: CreateOutingDraftInput): Promise<OutingDraft> {
    return prisma.$transaction(async tx => {
      if (data.id) await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${data.id},1))`;
      const existing = data.id ? await readDraft(tx, data.id) : null;
      if (existing) {
        if (existing.user_id !== data.user_id) throw new ForbiddenError();
        return existing;
      }
      return draftWrite(tx, data, null);
    });
  }

  updateDraft(id: string, data: UpdateOutingDraftInput, expected?: Date): Promise<OutingDraft> {
    return prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM outing_drafts WHERE id=${id}::uuid FOR UPDATE`;
      const current = await readDraft(tx, id);
      if (!current) throw new NotFoundError("Draft");
      if (expected && current.updated_at.getTime() !== expected.getTime()) throw new ConflictError("Draft changed; reload before saving");
      return draftWrite(tx, { ...data, user_id: current.user_id }, current);
    });
  }

  deleteDraft(id: string, expected?: Date): Promise<OutingDraft> {
    return prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM outing_drafts WHERE id=${id}::uuid FOR UPDATE`;
      const draft = await readDraft(tx, id);
      if (!draft) throw new NotFoundError("Draft");
      if (expected && draft.updated_at.getTime() !== expected.getTime()) throw new ConflictError("Draft changed; reload before deleting");
      await tx.outing_drafts.delete({ where: { id } });
      return draft;
    });
  }

  listSavedByUser(userId: string): Promise<SavedOuting[]> {
    return prisma.saved_outings.findMany({ where: { user_id: userId }, orderBy: { saved_at: "desc" } });
  }

  saveOuting(userId: string, outingId: string): Promise<SavedOuting> {
    return prisma.saved_outings.upsert({
      where: { user_id_outing_id: { user_id: userId, outing_id: outingId } },
      create: { user_id: userId, outing_id: outingId }, update: {},
    });
  }

  unsaveOuting(userId: string, outingId: string): Promise<SavedOuting> {
    return prisma.saved_outings.delete({ where: { user_id_outing_id: { user_id: userId, outing_id: outingId } } });
  }

  async listSavedPlacesByUser(userId: string) {
    const rows = await prisma.saved_places.findMany({ where: { user_id: userId }, orderBy: { saved_at: "desc" } });
    const venues = await new CatalogRepository().byIds(rows.map(row => row.place_id));
    const byId = new Map(venues.map(venue => [venue.id, venue]));
    return rows.map(row => ({ ...savedPlaceView(row), places: byId.get(row.place_id) ?? null }));
  }

  async savePlace(userId: string, placeId: string): Promise<SavedPlace> {
    return savedPlaceView(await prisma.saved_places.upsert({
      where: { user_id_place_id: { user_id: userId, place_id: placeId } },
      create: { user_id: userId, place_id: placeId }, update: {},
    }));
  }

  async unsavePlace(userId: string, placeId: string): Promise<SavedPlace> {
    return savedPlaceView(await prisma.saved_places.delete({ where: { user_id_place_id: { user_id: userId, place_id: placeId } } }));
  }
}
