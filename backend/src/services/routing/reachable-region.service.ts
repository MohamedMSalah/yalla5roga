import { valhallaMaxRoundPositions } from "../../config/valhalla.js";
import {
  validRoutingPoint, type ReachableRegion, type RoutingOutcome, type RoutingParticipant, type RoutingProvider,
} from "../../types/routing/routing-provider.js";
import { RoutingCacheService, routingKey } from "./routing-cache.service.js";
import type { RoutingHealthService } from "./routing-health.service.js";

type Outcome = RoutingOutcome<ReachableRegion>;

const routingUnavailable = { status: "TEMPORARILY_UNAVAILABLE" } as const;
const geometryLimit = { status: "ROUTING_ERROR", reason: "REACHABLE_GEOMETRY_LIMIT" } as const;

export class ReachableRegionService {
  // Keep only small exact polygons in process. Never simplify boundaries or cache failures.
  private readonly contours = new RoutingCacheService<Outcome>(30_000, 8, outcome => {
    if (outcome.status !== "REACHABLE" || !outcome.value.geometries.length) return false;
    let points = 0;
    for (const geometry of outcome.value.geometries) {
      const polygons = geometry.type === "Polygon" ? [geometry.coordinates] : geometry.coordinates;
      for (const rings of polygons) for (const ring of rings) {
        points += ring.length;
        if (points > 12_000) return false;
      }
    }
    return true;
  }, "isochrone");

  constructor(private readonly provider: RoutingProvider | null, private readonly health: RoutingHealthService | null,
    private readonly concurrency = 2) {}

  async calculate(participants: readonly RoutingParticipant[], contourMinutes: number,
    signal: AbortSignal): Promise<Outcome[]> {
    signal.throwIfAborted();
    const provider = this.provider;
    const failures = participants.map((participant): Outcome | null => {
      if (!participant.routingAuthorized) return { status: "ROUTING_CONSENT_REQUIRED" };
      if (!validRoutingPoint(participant.origin)) return { status: "STARTING_LOCATION_REQUIRED" };
      if (!participant.profile) return { status: "TRANSPORTATION_MODE_REQUIRED" };
      const restriction = participant.profile.mode === "METRO" ? "TRANSIT_MATRIX_UNSUPPORTED" :
        provider?.matrixRestriction(participant.profile);
      if (restriction) return { status: "UNSUPPORTED_TRANSPORTATION", reason: restriction };
      return null;
    });
    if (!provider || !this.health || failures.every(Boolean)) return failures.map(row => row ?? routingUnavailable);

    const graph = await this.health.check({ signal });
    if (!graph?.supportsIsochrones || !graph.supportsMatrices) return failures.map(row => row ?? {
      ...routingUnavailable, ...(graph && { reason: "RECOMMENDATION_ROUTING_OPERATIONS_UNAVAILABLE" }),
    });

    // Also coalesce exact duplicates beyond the LRU admission size for this round only.
    const round = new Map<string, Promise<Outcome>>();
    const read = async (index: number): Promise<Outcome> => {
      const { scope, profile, origin } = participants[index];
      const invalid = failures[index];
      if (invalid || !profile || !origin) return invalid ?? routingUnavailable;
      const key = routingKey(`isochrone:${contourMinutes}`, scope, graph.graphVersion, profile, origin);
      const load = async (_keys: string[], shared: AbortSignal) =>
        new Map([[key, await provider.isochrone(profile, origin, contourMinutes, shared)]]);
      const pending = round.get(key) ?? this.contours.resolve([key], load, signal)
        .then(values => values.get(key) ?? routingUnavailable);
      round.set(key, pending);
      return pending;
    };

    const outcomes: Outcome[] = new Array(participants.length);
    let next = 0;
    let positions = 0;
    const worker = async () => {
      while (next < participants.length && positions <= valhallaMaxRoundPositions) {
        const index = next++;
        const result = await read(index);
        if (result.status === "REACHABLE") {
          for (const geometry of result.value.geometries) {
            const polygons = geometry.type === "Polygon" ? [geometry.coordinates] : geometry.coordinates;
            for (const rings of polygons) for (const ring of rings) positions += ring.length;
          }
        }
        if (positions <= valhallaMaxRoundPositions) outcomes[index] = result;
      }
    };
    await Promise.all(Array.from({ length: Math.min(this.concurrency, participants.length) }, worker));
    if (positions > valhallaMaxRoundPositions) return failures.map(row => row ?? geometryLimit);
    signal.throwIfAborted();
    const graphUnchanged = outcomes.some(row => row.status === "REACHABLE") &&
      (await this.health.check({ signal }))?.graphVersion === graph.graphVersion;
    return outcomes.map(outcome => {
      if (outcome.status !== "REACHABLE") return outcome;
      if (!graphUnchanged) return { ...routingUnavailable, reason: "GRAPH_CHANGED_DURING_REQUEST" };
      return { status: "REACHABLE", value: { ...structuredClone(outcome.value), graphVersion: graph.graphVersion } };
    });
  }
}
