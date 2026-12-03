import type { RouteAlternative } from "./route-preview.js";
import type { TransportationMode } from "../users/transportation.types.js";

export type RoutingPoint = { latitude: number; longitude: number };
export type RoutingPosition = [longitude: number, latitude: number];
export type RoutingPolygon =
  | { type: "Polygon"; coordinates: RoutingPosition[][] }
  | { type: "MultiPolygon"; coordinates: RoutingPosition[][][] };

export type ReachableRegion = { geometries: RoutingPolygon[]; graphVersion?: string };

export function validRoutingPoint(point: RoutingPoint | null): point is RoutingPoint {
  return point !== null && Number.isFinite(point.latitude) && Math.abs(point.latitude) <= 90 &&
    Number.isFinite(point.longitude) && Math.abs(point.longitude) <= 180;
}
export type RoutingProfile = {
  mode: TransportationMode;
  // Options are selected by trusted backend callers. Valhalla's envelope stays in its adapter.
  costingOptions?: Readonly<Record<string, string | number | boolean>>;
  departure?: { localDateTime: string };
};

export type RoutingMeasurement = Pick<RouteAlternative, "distance_meters" | "duration_seconds">;
export type RoutingUnavailable = {
  status: "UNREACHABLE" | "UNSUPPORTED_TRANSPORTATION" | "TEMPORARILY_UNAVAILABLE" | "ROUTING_ERROR" |
    "ROUTING_CONSENT_REQUIRED" | "STARTING_LOCATION_REQUIRED" | "TRANSPORTATION_MODE_REQUIRED";
  reason?: string;
};
export type RoutingOutcome<T> = { status: "REACHABLE"; value: T } | RoutingUnavailable;

export type RoutingHealth = {
  graphVersion: string;
  transitTiles: boolean | null;
  supportsRoutes: boolean;
  supportsMatrices: boolean;
  supportsIsochrones: boolean;
};

export interface RoutingProvider {
  graph(signal: AbortSignal): Promise<Omit<RoutingHealth, "transitTiles">>;
  transitTiles(signal: AbortSignal): Promise<boolean | null>;
  matrixRestriction(profile: RoutingProfile): string | null;
  route(profile: RoutingProfile, origin: RoutingPoint, destination: RoutingPoint,
    signal: AbortSignal): Promise<RoutingOutcome<RouteAlternative>>;
  isochrone(profile: RoutingProfile, origin: RoutingPoint, contourMinutes: number,
    signal: AbortSignal): Promise<RoutingOutcome<ReachableRegion>>;
  matrix(profile: RoutingProfile, origins: readonly RoutingPoint[], destinations: readonly RoutingPoint[],
    signal: AbortSignal): Promise<RoutingOutcome<RoutingMeasurement>[][]>;
}

export const travelEstimateStatuses = [
  "REACHABLE", "UNREACHABLE", "UNSUPPORTED_TRANSPORTATION", "TEMPORARILY_UNAVAILABLE", "ROUTING_ERROR",
  "ROUTING_CONSENT_REQUIRED", "STARTING_LOCATION_REQUIRED", "TRANSPORTATION_MODE_REQUIRED",
] as const;

export interface TravelEstimate {
  participant_id: string;
  place_id: string;
  transportation_mode: TransportationMode | null;
  duration_seconds: number | null;
  distance_meters: number | null;
  status: typeof travelEstimateStatuses[number];
  reason_code: string | null;
  estimate_quality: "ESTIMATED" | null;
  calculated_at: string;
  routing_graph_version: string | null;
}

export interface RoutingParticipant {
  id: string;
  scope: string;
  origin: RoutingPoint | null;
  profile: RoutingProfile | null;
  routingAuthorized: boolean;
}

export type RoutingDestination = { id: string; point: RoutingPoint | null };
