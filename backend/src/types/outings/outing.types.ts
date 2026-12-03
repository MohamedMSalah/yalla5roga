import type {
  outing_drafts,
  outing_occasion,
  outing_type,
  outing_attendance_status,
  outing_participants_status,
  outing_vote_options,
  outing_voting_rounds_close_reason,
  outing_votes,
  outings_status,
  outings,
  Prisma,
  saved_outings,
  saved_places,
} from "@prisma/client";

/** Compatibility projection of the outing, destination and current ballot. */
export type Outing = Pick<outings, "id" | "group_id" | "created_by" | "title" | "occasion" |
  "status" | "scheduled_at" | "ends_at" | "location_name" | "location_address" |
  "location_category_id" | "location_latitude" | "location_longitude" | "winning_option_id" |
  "resolved_at" | "create_request_key" | "created_at" | "updated_at" | "travel_input_version"> & {
    type: OutingType;
    resolution_method: "direct" | "votes" | "random" | "creator" | null;
    location_place_id: string | null;
    location_area: string | null;
    image_url: string;
    current_voting_round: number;
    vote_ends_at: Date | null;
    vote_closed_at: Date | null;
    vote_close_reason: VoteCloseReason | null;
    vote_deadline_hours: number | null;
  };
export type OutingStatus = outings_status;
export type OutingOccasion = outing_occasion;
export type OutingType = outing_type;
export type OutingVibe = "food" | "activity" | "outdoor" | "movie";
export type AttendanceStatus = outing_attendance_status;
export type VoteCloseReason = outing_voting_rounds_close_reason | "tie_break";
export type OutingScope = Pick<Outing, "id" | "created_by" | "group_id">;
export type OutingAttendance = {
  outing_id: string;
  user_id: string;
  status: AttendanceStatus;
  updated_at: Date;
};
/** Read projection: missing persisted RSVP means no_response, never Maybe. */
export type OutingAttendanceRosterEntry = {
  outing_id: string;
  user_id: string;
  status: AttendanceStatus | "no_response";
  updated_at: Date | null;
  users: { name: string; image_url: string | null };
};
export type OutingGuest = {
  outing_id: string;
  user_id: string;
  status: outing_participants_status;
  invited_at: Date;
  users?: { name: string; image_url: string | null };
};
export type OutingVoteOption = Pick<outing_vote_options, "id" | "outing_id" | "place_id" | "category_id" |
  "latitude" | "longitude" | "sort_order" | "created_at"> & {
  label: string; area: string; address: string | null; image_url: string; vibe: OutingVibe;
};
export type OutingVote = outing_votes;
export type OutingDraft = Pick<outing_drafts, "id" | "user_id" | "group_id" | "title" | "occasion" | "created_at" | "updated_at"> & {
  image_url: string;
  special_event: boolean;
  vibe: OutingVibe;
  scheduled_date: Date | null;
  scheduled_hour: number | null;
  scheduled_minute: number | null;
  location_name: string | null;
  location_area: string | null;
  location_latitude: number | null;
  location_longitude: number | null;
  let_vote: boolean;
  vote_deadline_hours: number | null;
  guest_ids: string[];
  selected_places: Prisma.JsonValue[];
};
export type SavedOuting = saved_outings;
export type SavedPlace = Pick<saved_places, "user_id" | "place_id" | "saved_at"> & {
  preferred_transportation_mode: saved_places["preferred_transport_mode"];
  places?: Awaited<ReturnType<import("../../repositories/places/catalog.repository.js").CatalogRepository["byIds"]>>[number] | null;
};

export type MeetupOutingSelection = {
  session_id: string;
  calculation_id: string;
  place_ids: string[];
};

export type CreateOutingInput = {
  title: string;
  image_url?: string;
  create_request_key?: string;
  smart_meetup_selection?: MeetupOutingSelection;
  initial_vote_options?: Omit<CreateVoteOptionInput, "outing_id">[];
  guest_phones?: string[];
  guest_user_ids?: string[];
  guest_phones_whatsapp_opt_in?: boolean;
  group_id?: string | null;
  created_by: string;
  status?: OutingStatus;
  type?: OutingType;
  occasion?: OutingOccasion;
  scheduled_at?: Date | null;
  /** Optional end time; the completion job falls back to scheduled_at + 6h. */
  ends_at?: Date | null;
  location_category_id?: string | null;
  location_address?: string | null;
  location_place_id?: string | null;
  location_name?: string | null;
  location_area?: string | null;
  location_latitude?: number | null;
  location_longitude?: number | null;
  vote_deadline_hours?: number | null;
  vote_ends_at?: Date | null;
};

export type UpdateOutingInput = Partial<
  Omit<CreateOutingInput, "created_by" | "guest_phones" | "guest_user_ids" | "guest_phones_whatsapp_opt_in" | "create_request_key" | "initial_vote_options" | "smart_meetup_selection">
> & {
  vote_closed_at?: Date | null;
  vote_close_reason?: VoteCloseReason | null;
  winning_option_id?: string | null;
};

export type UpsertAttendanceInput = {
  outing_id: string;
  user_id: string;
  status: AttendanceStatus;
};

export type AddGuestInput = {
  outing_id: string;
  user_id: string;
  /** Invitation state; pending until accept. Defaults to pending on invite. */
  status?: "pending" | "accepted" | "declined" | "expired" | "revoked";
};

export type CreateVoteOptionInput = {
  outing_id: string;
  place_id?: string | null;
  label: string;
  area?: string;
  category_id?: string;
  address?: string;
  image_url?: string;
  vibe?: OutingVibe;
  latitude?: number | null;
  longitude?: number | null;
  sort_order?: number;
};

export type CastVoteInput = {
  round_number?: number;
  outing_id: string;
  user_id: string;
  option_id: string;
};

export type CreateOutingDraftInput = {
  id?: string;
  user_id: string;
  title?: string;
  image_url?: string;
  group_id?: string | null;
  occasion?: OutingOccasion;
  special_event?: boolean;
  vibe?: OutingVibe;
  scheduled_date?: Date | null;
  scheduled_hour?: number | null;
  scheduled_minute?: number | null;
  location_name?: string | null;
  location_area?: string | null;
  location_latitude?: number | null;
  location_longitude?: number | null;
  let_vote?: boolean;
  vote_deadline_hours?: number | null;
  guest_ids?: Prisma.InputJsonValue;
  selected_places?: Prisma.InputJsonValue;
};

export type UpdateOutingDraftInput = Partial<
  Omit<CreateOutingDraftInput, "user_id" | "id">
>;
