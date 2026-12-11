import { meetupRoadModes, meetupTransitModes, meetupTransportationModes,
  type MeetupTransportationMode, type TransportationOption,
} from "../../types/meetups/transportation-recommendation.js";
import type { RoutingDestination, RoutingMeasurement, RoutingOutcome, RoutingPoint, TravelEstimate } from "../../types/routing/routing-provider.js";
import { validRoutingPoint } from "../../types/routing/routing-provider.js";
import { RoutingCacheService, routingKey } from "../routing/routing-cache.service.js";
import { getTravelMatrixService, getValhallaTransitServices } from "../routing/valhalla-route-preview.service.js";

type Request = {
  scope: string;
  origin: RoutingPoint | null;
  authorized: boolean;
  destination: RoutingPoint;
  expiresAt: Date;
  signal?: AbortSignal;
};

type RoadRequest = {
  destination: RoutingDestination & { point: RoutingPoint };
  signal: AbortSignal;
  resolve: (rows: TravelEstimate[]) => void;
};

type UnavailableOption = Extract<TransportationOption, { isAvailable: false }>;
const unavailable = (mode: MeetupTransportationMode, availability: UnavailableOption["availability"]): UnavailableOption =>
  ({ mode, availability, isAvailable: false, durationSeconds: null, distanceMeters: null, isBest: false });

function option(mode: MeetupTransportationMode, outcome: RoutingOutcome<RoutingMeasurement>): TransportationOption {
  if (outcome.status === "REACHABLE") {
    const { duration_seconds: durationSeconds, distance_meters: distanceMeters } = outcome.value;
    if (Number.isFinite(durationSeconds) && durationSeconds >= 0 && Number.isFinite(distanceMeters) && distanceMeters >= 0) {
      return { mode, availability: "AVAILABLE", isAvailable: true, durationSeconds, distanceMeters, isBest: false };
    }
  }
  return unavailable(mode, outcome.status === "UNREACHABLE" ? "NO_ROUTE" :
    outcome.status === "UNSUPPORTED_TRANSPORTATION" ? "UNSUPPORTED" : "TEMPORARILY_UNAVAILABLE");
}

export class TransportationRecommendationService {
  private readonly roadBatches = new Map<string, RoadRequest[]>();

  private readonly transitCache = new RoutingCacheService<TransportationOption>(30_000, 256,
    value => value.isAvailable || value.availability === "NO_ROUTE");

  constructor(private readonly matrix = getTravelMatrixService,
    private readonly transit = getValhallaTransitServices) {}

  async recommend({ scope, origin, authorized, destination, expiresAt, signal }: Request): Promise<TransportationOption[]> {
    signal?.throwIfAborted();
    if (!validRoutingPoint(origin) || !authorized) {
      const status = validRoutingPoint(origin) ? "CONSENT_REQUIRED" : "STARTING_LOCATION_REQUIRED";
      return meetupTransportationModes.map(mode => unavailable(mode, status));
    }
    const routingTimeMs = Math.max(0, Math.min(12_000, expiresAt.getTime() - Date.now()));
    const deadline = AbortSignal.timeout(routingTimeMs);
    const work = signal ? AbortSignal.any([deadline, signal]) : deadline;
    const road = this.roadMeasurements(scope, origin, destination, work).then(rows => meetupRoadModes.map(mode => {
      const estimate = rows.find(row => row.transportation_mode === mode);
      if (!estimate) return unavailable(mode, "TEMPORARILY_UNAVAILABLE");
      const { status, duration_seconds, distance_meters } = estimate;
      return option(mode, status === "REACHABLE" && duration_seconds !== null && distance_meters !== null
        ? { status, value: { duration_seconds, distance_meters } }
        : { status: status === "REACHABLE" ? "ROUTING_ERROR" : status });
    })).catch(() => meetupRoadModes.map(mode => unavailable(mode, "TEMPORARILY_UNAVAILABLE")));

    const transit = this.transitOptions(scope, origin, destination, expiresAt, work)
      .catch(() => meetupTransitModes.map(mode => unavailable(mode, "TEMPORARILY_UNAVAILABLE")));
    const options = (await Promise.all([road, transit])).flat();
    signal?.throwIfAborted();
    options.sort((a, b) => (a.durationSeconds ?? Infinity) - (b.durationSeconds ?? Infinity) ||
      meetupTransportationModes.indexOf(a.mode) - meetupTransportationModes.indexOf(b.mode));
    const fastest = options[0];
    if (fastest?.isAvailable) options[0] = { ...fastest, isBest: true };
    return options;
  }

  private roadMeasurements(scope: string, origin: RoutingPoint, point: RoutingPoint, signal: AbortSignal) {
    const key = JSON.stringify([scope, origin]);
    return new Promise<TravelEstimate[]>(resolve => {
      const abort = () => finish([]);
      const finish = (rows: TravelEstimate[]) => {
        signal.removeEventListener("abort", abort);
        resolve(rows);
      };
      if (signal.aborted) return finish([]);
      signal.addEventListener("abort", abort, { once: true });
      // Destinations with changed coordinates must not share a matrix cell.
      const destination = { id: JSON.stringify([point.latitude, point.longitude]), point };
      const request = { destination, signal, resolve: finish };
      const queued = this.roadBatches.get(key);
      if (queued && queued.length < 8) {
        queued.push(request);
        return;
      }
      const batch = [request];
      this.roadBatches.set(key, batch);
      // Combine overlapping detail requests for this authorized origin and input
      // version. A single selection still uses only one destination per costing.
      setTimeout(() => {
        if (this.roadBatches.get(key) === batch) this.roadBatches.delete(key);
        void this.flushRoadBatch(scope, origin, batch);
      }, 20);
    });
  }

  private async flushRoadBatch(scope: string, origin: RoutingPoint, batch: RoadRequest[]) {
    const active = batch.filter(request => !request.signal.aborted);
    const destinations = [...new Map(active.map(request => [request.destination.id, request.destination])).values()];
    const controller = new AbortController();
    const abortWhenIdle = () => {
      if (active.every(request => request.signal.aborted)) controller.abort();
    };
    for (const request of active) request.signal.addEventListener("abort", abortWhenIdle, { once: true });
    let rows: TravelEstimate[] = [];
    try {
      if (destinations.length) {
        rows = await this.matrix().estimate(meetupRoadModes.map(mode => ({
          id: mode, scope, origin, profile: { mode }, routingAuthorized: true,
        })), destinations, controller.signal);
      }
    } catch {
      // Missing measurements leave the other providers' options intact.
    } finally {
      for (const request of active) request.signal.removeEventListener("abort", abortWhenIdle);
      for (const request of batch) {
        request.resolve(request.signal.aborted ? [] : rows.filter(row => row.place_id === request.destination.id));
      }
    }
  }

  private async transitOptions(scope: string, origin: RoutingPoint, destination: RoutingPoint, expiresAt: Date, signal: AbortSignal) {
    const services = this.transit();
    const graph = services && await services.health.check({ transit: true, signal }).catch(() => null);
    if (!services || !graph?.supportsRoutes || graph.transitTiles !== true) {
      return meetupTransitModes.map(mode => unavailable(mode, graph?.transitTiles === false ? "UNSUPPORTED" : "TEMPORARILY_UNAVAILABLE"));
    }

    return Promise.all(meetupTransitModes.map(async mode => {
      const key = routingKey(mode, scope, graph.graphVersion, { mode: "METRO" }, origin, destination);
      const estimates = await this.transitCache.resolve([key], async (_, shared) => {
        const outcome = await services.provider.transitJourney(mode, origin, destination, shared);
        const current = await services.health.check({ signal: shared });
        const value = current?.graphVersion === graph.graphVersion ? option(mode, outcome)
          : unavailable(mode, "TEMPORARILY_UNAVAILABLE");
        return new Map([[key, value]]);
      }, signal, expiresAt.getTime()).catch(() => null);
      return estimates?.get(key) ?? unavailable(mode, "TEMPORARILY_UNAVAILABLE");
    }));
  }
}
