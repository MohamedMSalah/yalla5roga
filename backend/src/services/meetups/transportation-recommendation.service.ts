import type { RouteRequest, RouteResult, RoutingFailure } from "../../types/routing/route-preview.js";
import type { TransportationMode } from "../../types/users/transportation.types.js";
import { resolveRoutePreview, type RoutePreviewService } from "../routing/route-preview.service.js";

export const routeComparisonModes: readonly TransportationMode[] = [
  "CAR",
  "MOTORCYCLE",
  "TAXI",
  "MOTOR_SCOOTER",
  "BICYCLE",
  "WALKING",
];

type Inputs = Omit<RouteRequest, "mode" | "origin"> & { origin: RouteRequest["origin"] | null; routingAuthorized: boolean };

/** Compare identical owner-scoped inputs. Use the same route for geometry and measured cost. */
export async function compareRoutes(service: RoutePreviewService, inputs: Inputs) {
  if (!inputs.origin || !inputs.routingAuthorized) {
    const status = !inputs.origin ? "STARTING_LOCATION_REQUIRED" : "ROUTING_CONSENT_REQUIRED";
    return {
      mode: null,
      routing: { status, capabilities: null } satisfies RoutingFailure,
      options: [] as Array<RouteResult & { extra_seconds: number }>,
    };
  }
  const options: RouteResult[] = [];
  const failures: RoutingFailure[] = [];
  const timeout = AbortSignal.timeout(Math.min(12000, Math.max(0, inputs.expiresAt.getTime() - Date.now())));
  const signal = inputs.signal ? AbortSignal.any([inputs.signal, timeout]) : timeout;
  // Limit each comparison to two concurrent requests on the shared router.
  for (let index = 0; index < routeComparisonModes.length && !signal.aborted; index += 2) {
    const batch = await Promise.allSettled(routeComparisonModes.slice(index, index + 2).map(mode =>
      resolveRoutePreview(service, { ...inputs, mode, signal })));
    for (const outcome of batch) {
      if (outcome.status === "rejected") failures.push({ status: "ROUTING_UNAVAILABLE", capabilities: null });
      else if (outcome.value.status === "AVAILABLE") options.push(outcome.value);
      else failures.push(outcome.value);
    }
  }
  inputs.signal?.throwIfAborted();
  options.sort((a, b) => a.duration_seconds - b.duration_seconds || a.distance_meters - b.distance_meters);
  const best = options[0];
  const failure = failures.find(row => row.status === "ROUTING_UNAVAILABLE") ??
    failures.find(row => row.status === "NO_ROUTE") ??
    failures[0];
  return {
    mode: best?.mode ?? null,
    routing: best ?? failure ?? { status: "ROUTING_UNAVAILABLE", capabilities: null },
    options: options.map(row => ({
      ...row,
      extra_seconds: best ? Math.max(0, Math.round(row.duration_seconds - best.duration_seconds)) : 0,
    })),
  };
}
