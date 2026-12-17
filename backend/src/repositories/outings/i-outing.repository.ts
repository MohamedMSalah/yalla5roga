import type { Prisma } from "@prisma/client";
import type {
  AddGuestInput,
  CastVoteInput,
  CreateOutingDraftInput,
  CreateOutingInput,
  CreateVoteOptionInput,
  Outing,
  OutingAttendance,
  OutingDraft,
  OutingGuest,
  OutingVote,
  OutingVoteOption,
  SavedOuting,
  SavedPlace,
  UpdateOutingDraftInput,
  UpdateOutingInput,
  UpsertAttendanceInput,
} from "../../types/outings/outing.types.js";

export interface IOutingRepository {
  findById(id: string): Promise<Outing | null>;
  findMany(): Promise<Outing[]>;
  findByGroupId(groupId: string, userId?: string): Promise<Outing[]>;
  findByUserId(userId: string, db?: Prisma.TransactionClient): Promise<Outing[]>;
  create(data: CreateOutingInput): Promise<Outing>;
  update(id: string, data: UpdateOutingInput): Promise<Outing>;
  delete(id: string): Promise<Outing>;

  listAttendance(outingId: string): Promise<OutingAttendance[]>;
  upsertAttendance(data: UpsertAttendanceInput): Promise<OutingAttendance>;

  listGuests(outingId: string): Promise<OutingGuest[]>;
  addGuest(data: AddGuestInput): Promise<OutingGuest>;
  removeGuest(outingId: string, userId: string): Promise<OutingGuest>;

  listVoteOptions(outingId: string): Promise<OutingVoteOption[]>;
  createVoteOption(data: CreateVoteOptionInput): Promise<OutingVoteOption>;
  findVoteOptionById(id: string): Promise<OutingVoteOption | null>;
  deleteVoteOption(id: string): Promise<OutingVoteOption>;
  listVotes(outingId: string): Promise<OutingVote[]>;
  castVote(data: CastVoteInput): Promise<OutingVote>;
  removeVote(outingId: string, userId: string, optionId?: string, expectedRound?: number): Promise<OutingVote>;
  clearVotes(outingId: string): Promise<number>;

  findDraftById(id: string): Promise<OutingDraft | null>;
  listDraftsByUser(userId: string): Promise<OutingDraft[]>;
  createDraft(data: CreateOutingDraftInput): Promise<OutingDraft>;
  updateDraft(id: string, data: UpdateOutingDraftInput, expected?: Date): Promise<OutingDraft>;
  deleteDraft(id: string, expected?: Date): Promise<OutingDraft>;

  listSavedByUser(userId: string): Promise<SavedOuting[]>;
  saveOuting(userId: string, outingId: string): Promise<SavedOuting>;
  unsaveOuting(userId: string, outingId: string): Promise<SavedOuting>;

  listSavedPlacesByUser(userId: string): Promise<SavedPlace[]>;
  savePlace(userId: string, placeId: string): Promise<SavedPlace>;
  unsavePlace(userId: string, placeId: string): Promise<SavedPlace>;
}
