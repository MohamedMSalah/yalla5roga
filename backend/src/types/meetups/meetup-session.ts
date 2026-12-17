import type { meetup_sessions, meetup_calculations_status, Prisma } from "@prisma/client";
import type { MeetupPreferences } from "./meetup-preferences.js";
import type { LocationVisibility, StartingPoint } from "../users/location-privacy.types.js";

export type MeetupLocationPoint = { latitude: number; longitude: number };

export type MeetupLocationParticipant = {
  id: string;
  origin: MeetupLocationPoint | null;
  locationAuthorized: boolean;
  routingMode?: import("../users/transportation.types.js").TransportationMode | null;
};

export type MeetupSession = meetup_sessions;
export const meetupOptimizations = ["BALANCED", "SHORTEST_DISTANCE", "MAXIMUM_FAIRNESS"] as const;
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
export type ParticipantReadiness = {
  display_name: string;
  is_self: boolean;
  status: "READY" | "SETUP_REQUIRED";
  district: string | null;
  request_target_user_id?: string;
  visibility?: LocationVisibility;
  starting_point?: (StartingPoint & { accuracy_meters: number | null }) | null;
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

export const awaitingCalculation: MeetupCalculationCoordinator = {
  async prepare() { return "queued"; },
};
