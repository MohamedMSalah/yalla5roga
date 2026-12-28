import type { RouteRequest, RouteResult, RoutingFailure } from "../../types/routing/route-preview.js";
import type { RoutingHealth, RoutingOutcome, RoutingProvider } from "../../types/routing/routing-provider.js";
import { routingCapabilities, type TransportationMode } from "../../types/users/transportation.types.js";
import type { RoutePreviewService } from "./route-preview.service.js";
import { RoutingCacheService, routingKey } from "./routing-cache.service.js";
import type { RoutingHealthService } from "./routing-health.service.js";

type Preview = RoutingOutcome<Pick<RouteResult, "geometry" | "duration_seconds" | "distance_meters" | "calculated_at">>;

export class RouteService implements RoutePreviewService {
  readonly available = true;
  private readonly cache: RoutingCacheService<Preview>;

  constructor(private readonly provider: RoutingProvider, private readonly health: RoutingHealthService, ttlSeconds: number) {
    this.cache = new RoutingCacheService(ttlSeconds * 1000, 64,
      outcome => outcome.status === "REACHABLE" && outcome.value.geometry.coordinates.length <= 5_000);
  }

  capabilities(mode: TransportationMode, graph?: RoutingHealth | null) {
    const transit = mode === "METRO";
    const routes = graph?.supportsRoutes === true && (!transit || graph.transitTiles === true);
    const matrixRestriction = this.provider.matrixRestriction({ mode });
    const matrices = graph?.supportsMatrices === true && matrixRestriction === null;
    const isochrones = graph?.supportsIsochrones === true && !transit;
    return {
      mode, can_store_preference: false, supports_routes: routes, supports_matrices: matrices,
      supports_distance: routes || matrices, supports_duration: routes || matrices,
      supports_alternatives: false, supports_isochrones: isochrones, supports_departure_time: false,
      unavailability_reason_code: graph === null ? "ROUTING_TEMPORARILY_UNAVAILABLE" :
        transit && graph?.transitTiles === false ? "TRANSIT_DATA_UNAVAILABLE" :
        transit && graph?.transitTiles == null ? "TRANSIT_DATA_UNVERIFIED" :
        transit ? matrixRestriction :
        routes || matrices || isochrones ? null : "ROUTING_OPERATION_UNAVAILABLE",
    };
  }

  async configuredCapabilities(signal?: AbortSignal) {
    const graph = await this.health.check({ transit: true, signal });
    return routingCapabilities.map(({ mode }) => this.capabilities(mode, graph));
  }

  async preview({ ownerId, expiresAt, origin, destination, mode, signal }: RouteRequest):
    Promise<RouteResult | RoutingFailure> {
    const graph = await this.health.check({ transit: mode === "METRO", signal });
    const capabilities = this.capabilities(mode, graph);
    if (!graph?.supportsRoutes || (mode === "METRO" && graph.transitTiles === null)) {
      return { status: "ROUTING_UNAVAILABLE", capabilities };
    }
    if (!capabilities.supports_routes) return { status: "MODE_UNSUPPORTED", capabilities };
    const profile = { mode };
    const key = routingKey("route", ownerId, graph.graphVersion, profile, origin, destination);
    const load = async (shared: AbortSignal): Promise<Preview> => {
      const routed = await this.provider.route(profile, origin, destination, shared);
      if ((routed.status === "REACHABLE" || routed.status === "UNREACHABLE") &&
          (await this.health.check({ signal: shared }))?.graphVersion !== graph.graphVersion) {
        return { status: "TEMPORARILY_UNAVAILABLE", reason: "GRAPH_CHANGED_DURING_REQUEST" };
      }
      return routed.status === "REACHABLE"
        ? { status: "REACHABLE", value: { ...routed.value, calculated_at: new Date().toISOString() } } : routed;
    };
    // The engine evaluates transit at the current time when no explicit departure was supplied.
    const outcome = mode === "METRO"
      ? await load(signal ?? new AbortController().signal)
      : (await this.cache.resolve([key], async (_, shared) => new Map([[key, await load(shared)]]),
        signal, expiresAt.getTime())).get(key)!;
    if (outcome.status === "REACHABLE") return {
      ...outcome.value, status: "AVAILABLE", mode, capabilities, estimate_quality: "ESTIMATED",
      routing_graph_version: graph.graphVersion,
    };
    const status = outcome.status === "UNREACHABLE" ? "NO_ROUTE" :
      outcome.status === "UNSUPPORTED_TRANSPORTATION" ? "MODE_UNSUPPORTED" :
      outcome.status === "TEMPORARILY_UNAVAILABLE" ? "ROUTING_UNAVAILABLE" : "INVALID_ROUTE";
    return { status, capabilities: outcome.reason ? { ...capabilities, unavailability_reason_code: outcome.reason } : capabilities };
  }
}
