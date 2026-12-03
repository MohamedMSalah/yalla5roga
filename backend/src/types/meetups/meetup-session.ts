import type { meetup_sessions, meetup_calculations_status, Prisma, transportation_mode } from "@prisma/client";
import type { MeetupPreferences } from "./meetup-preferences.js";

export type MeetupSession = meetup_sessions;
export const meetupOptimizations = ["BALANCED", "SHORTEST_TOTAL_TIME", "SHORTEST_DISTANCE", "MAXIMUM_FAIRNESS"] as const;
export type MeetupOptimization = typeof meetupOptimizations[number];
export const wireSessionStatus = {
  active: "ACTIVE", completed: "COMPLETED", cancelled: "CANCELLED", expired: "EXPIRED",
} as const satisfies Record<MeetupSession["status"], string>;
export const wireCalculationStatus = {
  queued: "QUEUED", calculating: "CALCULATING", ready: "READY", partial: "PARTIAL",
  stale: "STALE", failed: "FAILED", no_matching_venues: "NO_MATCHING_VENUES",
  routing_unavailable: "ROUTING_UNAVAILABLE", insufficient_data: "INSUFFICIENT_DATA",
} as const satisfies Record<meetup_calculations_status, string>;
export type CalculationStatus = typeof wireCalculationStatus[meetup_calculations_status];
export type StandaloneParticipant = {
  id: string;
  participant_type: "OWNER" | "MANUAL";
  display_name: string | null;
  approximate_area: string | null;
  latitude: number | null;
  longitude: number | null;
  transportation_mode: transportation_mode | null;
};
export type ParticipantReadiness = {
  display_name: string;
  is_self: boolean;
  status: "READY" | "SETUP_REQUIRED";
  district: string | null;
  request_target_user_id?: string;
};

export interface MeetupReadinessSummary {
  intended: number;
  usable: number;
  requiring_setup: number;
  status: "READY" | "PARTIAL" | "INSUFFICIENT_DATA";
  participants: ParticipantReadiness[];
}

/** Implementations enqueue idempotently by session and input version in this transaction.
 * Workers must re-resolve location authorization before calculation and publication.
 */
export interface MeetupCalculationCoordinator {
  prepare(tx: Prisma.TransactionClient, sessionId: string, version: number,
    readiness: Pick<MeetupReadinessSummary, "intended" | "usable">,
    preferences: MeetupPreferences): Promise<meetup_calculations_status>;
}

export const routingUnavailable: MeetupCalculationCoordinator = {
  async prepare() { return "routing_unavailable"; },
};
