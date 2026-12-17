import { stage as monitor } from "../../monitoring/issues.js";
import { requestContext } from "../../monitoring/context.js";
import { activeIds } from "../../monitoring/tracing.js";
import type { MeetupTransitMode } from "../../types/meetups/transportation-recommendation.js";
import { z } from "zod";
import { setTimeout as delay } from "node:timers/promises";
import { valhallaMaxIsochroneMinutes, type ValhallaConfig } from "../../config/valhalla.js";
import { routeGeometrySchema, type RouteAlternative } from "../../types/routing/route-preview.js";
import type { RoutingPolygon, RoutingProfile, RoutingPoint as Point } from "../../types/routing/routing-provider.js";
import type { TransportationMode } from "../../types/users/transportation.types.js";

export const valhallaCosting = {
  CAR: "auto",
  MOTORCYCLE: "motorcycle",
  METRO: "multimodal",
  WALKING: "pedestrian",
  BICYCLE: "bicycle",
  MOTOR_SCOOTER: "motor_scooter",
  TAXI: "taxi",
} as const satisfies Record<TransportationMode, string | null>;

type Costing = (typeof valhallaCosting)[TransportationMode];
type RoadCosting = Exclude<Costing, "multimodal">;
type Settings = Omit<RoutingProfile, "mode">;
type Journey = Pick<RouteAlternative, "distance_meters" | "duration_seconds">;
type Action = "route" | "sources_to_targets" | "expansion" | "isochrone" | "status";
type ErrorKind = "limit" | "unavailable" | "invalid_response" | "no_route" | "batch_error" | "unsupported" | "no_transit";

export class ValhallaError extends Error {
  constructor(readonly kind: ErrorKind, readonly engineCode?: number) { super(kind); }
}

const measurement = z.number().nonnegative();
const kilometers = measurement.max(Number.MAX_SAFE_INTEGER / 1000);
const tripResponse = z.object({ trip: z.object({
  status: z.literal(0),
  units: z.literal("kilometers"),
  summary: z.object({ length: kilometers, time: measurement }),
  legs: z.tuple([z.object({ shape: z.string().min(1), maneuvers: z.array(z.object({ travel_mode: z.string(), travel_type: z.string() })).optional() })]),
}) });
const matrixResponse = z.object({
  units: z.literal("kilometers"),
  sources_to_targets: z.object({
    distances: z.array(z.unknown()),
    durations: z.array(z.unknown()),
  }),
});
const contourPosition = z.tuple([z.number().min(-180).max(180), z.number().min(-90).max(90)]);
const contourRing = z.array(contourPosition).min(4).refine(ring => {
  const [first, last] = [ring[0], ring.at(-1)!];
  return first[0] === last[0] && first[1] === last[1];
});
const contourPolygon = z.array(contourRing).min(1);
const contourGeometry = z.discriminatedUnion("type", [
  z.object({ type: z.literal("Polygon"), coordinates: contourPolygon }),
  z.object({ type: z.literal("MultiPolygon"), coordinates: z.array(contourPolygon).min(1) }),
]);
const isochroneResponse = z.object({
  type: z.literal("FeatureCollection"),
  features: z.array(z.object({ type: z.literal("Feature"), geometry: contourGeometry,
    properties: z.object({ metric: z.literal("time"), contour: z.int().positive() }),
  })),
});
const failureResponse = z.object({ error_code: z.number() });
const expansionResponse = z.object({
  type: z.literal("FeatureCollection"),
  features: z.array(z.object({
    type: z.literal("Feature"),
    geometry: routeGeometrySchema,
    properties: z.object({ distance: measurement, duration: measurement }),
  })),
});
const isochroneEdges = z.object({
  type: z.literal("FeatureCollection"),
  features: z.array(z.object({
    type: z.literal("Feature"),
    geometry: routeGeometrySchema,
    properties: z.object({ edge_id: z.int().nonnegative(), pred_edge_id: z.int().nonnegative(), cost: measurement }),
  })),
});
export type ValhallaExpansionEdge = z.infer<typeof isochroneEdges>["features"][number];
const locate = ({ latitude, longitude }: Point) => ({ lat: latitude, lon: longitude });
const statusResponse = z.object({
  version: z.string().regex(/^3\.9\.3(?:[-+].+)?$/),
  tileset_last_modified: z.number().int().positive(),
  available_actions: z.array(z.string()),
  has_transit_tiles: z.boolean().optional(),
});
const toSettings = (costing: Costing, settings?: Settings) => ({
  ...(settings?.costingOptions && { costing_options: { [costing]: settings.costingOptions } }),
  ...(settings?.departure && { date_time: { type: 1, value: settings.departure.localDateTime } }),
});
const normalPayloadMaxBytes = 2 * 1024 * 1024;
const isochronePayloadMaxBytes = 4 * 1024 * 1024;

function decodeShape(shape: string) {
  let offset = 0;
  function delta() {
    let encoded = 0;
    for (let factor = 1; factor <= 32 ** 5 && offset < shape.length; factor *= 32) {
      const byte = shape.charCodeAt(offset++) - 63;
      if (byte < 0 || byte > 63) break;
      encoded += (byte & 31) * factor;
      if (byte < 32) return encoded % 2 ? -(encoded + 1) / 2 : encoded / 2;
    }
    throw new ValhallaError("invalid_response");
  }
  const points: [number, number][] = [];
  let latitude = 0;
  let longitude = 0;
  while (offset < shape.length) {
    latitude += delta();
    longitude += delta();
    points.push([longitude / 1e6, latitude / 1e6]);
  }
  return routeGeometrySchema.parse({ type: "LineString", coordinates: points });
}

export class ValhallaClient {
  private running = 0;
  private readonly waiting = new Set<() => void>();

  constructor(private readonly config: ValhallaConfig, private readonly fetcher = fetch) {}

  async status(signal: AbortSignal, verbose = false) {
    return statusResponse.parse(await this.request("status", verbose ? { verbose: true } : undefined, signal));
  }

  async route(costing: Costing, origin: Point, destination: Point, signal?: AbortSignal,
    settings?: Settings): Promise<RouteAlternative> {
    const transit = costing === "multimodal";
    const payload = await this.request("route", {
      locations: [locate(origin), locate(destination)], costing, units: "kilometers",
      directions_type: transit ? "maneuvers" : "none",
      ...(transit && { date_time: { type: 0 } }), ...toSettings(costing, settings),
    }, signal);
    const { trip } = tripResponse.parse(payload);
    if (transit && !trip.legs[0].maneuvers?.some(step => step.travel_mode === "transit" && step.travel_type === "metro")) {
      throw new ValhallaError("no_transit");
    }
    return {
      duration_seconds: trip.summary.time,
      distance_meters: Math.round(trip.summary.length * 1000),
      geometry: decodeShape(trip.legs[0].shape),
    };
  }

  async transitJourney(mode: MeetupTransitMode, origin: Point, destination: Point, signal: AbortSignal): Promise<Journey> {
    const metro = mode === "METRO";
    const payload = await this.request("route", {
      locations: [locate(origin), locate(destination)], costing: "multimodal", units: "kilometers",
      directions_type: "maneuvers", date_time: { type: 0 },
      ...(metro && { costing_options: { transit: { use_bus: 0, use_rail: 1 } } }),
    }, signal);
    const { trip } = tripResponse.parse(payload);
    const transit = trip.legs[0].maneuvers?.filter(step => step.travel_mode === "transit") ?? [];
    if (!transit.length || (metro && !transit.every(step => step.travel_type === "metro"))) {
      throw new ValhallaError("no_transit");
    }
    return { duration_seconds: trip.summary.time, distance_meters: Math.round(trip.summary.length * 1000) };
  }

  async matrixBatch(costing: RoadCosting, sources: readonly Point[], targets: readonly Point[],
    signal?: AbortSignal, settings?: Settings): Promise<(Journey | null | undefined)[][]> {
    const payload = await this.request("sources_to_targets", {
      sources: sources.map(locate), targets: targets.map(locate), costing, units: "kilometers", verbose: false,
      ...toSettings(costing, settings),
    }, signal);
    const { sources_to_targets: { distances, durations } } = matrixResponse.parse(payload);
    if ([distances, durations].some(grid => grid.length > sources.length ||
        grid.some(row => Array.isArray(row) && row.length > targets.length))) throw new ValhallaError("invalid_response");
    return sources.map((_, sourceIndex) => {
      const distanceRow = distances[sourceIndex];
      const durationRow = durations[sourceIndex];
      return targets.map((_, targetIndex) => {
        const distance = Array.isArray(distanceRow) ? distanceRow[targetIndex] : undefined;
        const duration = Array.isArray(durationRow) ? durationRow[targetIndex] : undefined;
        if (distance === null && duration === null) return null;
        const parsedDistance = kilometers.safeParse(distance);
        const parsedDuration = measurement.safeParse(duration);
        if (!parsedDistance.success || !parsedDuration.success) return undefined;
        return { distance_meters: Math.round(parsedDistance.data * 1000), duration_seconds: parsedDuration.data };
      });
    });
  }

  async isochrone(costing: RoadCosting, origin: Point, minutes: number, signal: AbortSignal,
    settings?: Settings): Promise<RoutingPolygon[]> {
    if (!Number.isInteger(minutes) || minutes < 1 || minutes > valhallaMaxIsochroneMinutes) {
      throw new ValhallaError("limit");
    }
    const payload = await this.request("isochrone", {
      locations: [locate(origin)], costing, contours: [{ time: minutes }], polygons: true,
      denoise: 0, generalize: 0, show_locations: false, ...toSettings(costing, settings),
    }, signal, isochronePayloadMaxBytes);
    const parsed = isochroneResponse.safeParse(payload);
    if (!parsed.success || parsed.data.features.some(feature => feature.properties.contour !== minutes)) {
      throw new ValhallaError("invalid_response");
    }
    return parsed.data.features.map(feature => feature.geometry);
  }

  async expandRoute(costing: RoadCosting, origin: Point, destination: Point) {
    if (!this.config.expansionEnabled) throw new ValhallaError("unavailable");
    const payload = await this.request("expansion", {
      action: "route", costing, locations: [locate(origin), locate(destination)],
      dedupe: true, expansion_properties: ["distance", "duration"],
    }, undefined, this.config.expansionMaxPayloadBytes);
    const { features } = z.object({ features: z.array(z.unknown()) }).parse(payload);
    if (features.length > this.config.expansionMaxEdges) throw new ValhallaError("limit");
    return expansionResponse.parse(payload);
  }

  async expandOrigin(origin: Point, profile: RoutingProfile, signal: AbortSignal) {
    const costing = valhallaCosting[profile.mode];
    if (costing === "multimodal") throw new ValhallaError("unsupported");
    const payload = await this.request("expansion", {
      action: "isochrone", costing, locations: [{ ...locate(origin), radius: 100, search_cutoff: 200,
        minimum_reachability: 0 }], contours: [{ time: 1 }], dedupe: true,
      expansion_properties: ["edge_id", "pred_edge_id", "cost"],
      ...toSettings(costing, { costingOptions: profile.costingOptions }),
    }, signal, this.config.expansionMaxPayloadBytes, 1);
    const { features } = z.object({ features: z.array(z.unknown()) }).parse(payload);
    if (features.length > this.config.expansionMaxEdges) throw new ValhallaError("limit");
    return isochroneEdges.parse(payload).features;
  }

  private async request(action: Action, payload?: object, signal?: AbortSignal,
    maxBytes = normalPayloadMaxBytes, maxAttempts = 2): Promise<unknown> {
    signal?.throwIfAborted();
    const timeout = AbortSignal.timeout(action === "isochrone" ? this.config.isochroneTimeoutMs ?? this.config.timeoutMs :
      this.config.timeoutMs);
    const requestSignal = signal ? AbortSignal.any([signal, timeout]) : timeout;
    await monitor("valhalla.acquire", () => this.acquire(requestSignal), 0, requestSignal).catch(error => {
      signal?.throwIfAborted();
      if (error instanceof ValhallaError) throw error;
      throw new ValhallaError("unavailable");
    });
    try {
      for (let attempt = 0; ; attempt++) {
        try {
          requestSignal.throwIfAborted();
          return await monitor("valhalla." + action, () => this.fetchResponse(action, payload, requestSignal, maxBytes), attempt, requestSignal);
        } catch (error) {
          signal?.throwIfAborted();
          const unavailable = error instanceof ValhallaError ? error.kind === "unavailable" : !(error instanceof SyntaxError);
          if (!unavailable || requestSignal.aborted || attempt + 1 >= maxAttempts) {
            if (error instanceof ValhallaError) throw error;
            throw new ValhallaError(unavailable ? "unavailable" : "invalid_response");
          }
          await delay(50, undefined, { signal: requestSignal }).catch(() => {
            signal?.throwIfAborted();
            throw new ValhallaError("unavailable");
          });
        }
      }
    } finally {
      const next = this.waiting.values().next().value;
      if (next) next();
      else this.running--;
    }
  }

  private async acquire(signal: AbortSignal): Promise<void> {
    if (this.running < this.config.maxConcurrentRequests) {
      this.running++;
      return;
    }
    if (this.waiting.size >= this.config.maxConcurrentRequests * 4) throw new ValhallaError("limit");
    await new Promise<void>((resolve, reject) => {
      const enter = () => {
        this.waiting.delete(enter);
        signal.removeEventListener("abort", cancel);
        resolve();
      };
      const cancel = () => {
        this.waiting.delete(enter);
        reject(signal.reason);
      };
      this.waiting.add(enter);
      signal.addEventListener("abort", cancel, { once: true });
      if (signal.aborted) cancel();
    });
  }

  private async fetchResponse(action: Action, payload: object | undefined, signal: AbortSignal, maxBytes: number) {
    const ctx = requestContext.getStore();
    const ids = {...ctx,...activeIds()};
    const response = await this.fetcher(`${this.config.baseUrl}/${action}`, {
      method: payload ? "POST" : "GET", redirect: "error", signal,
      headers: { ...(ctx ? {"X-Request-ID": ctx.requestId} : {}),
        ...(ids.traceId && ids.spanId ? {traceparent: "00-" + ids.traceId + "-" + ids.spanId + "-00"} : {}),
        "Content-Type": "application/json", Accept: "application/json" },
      body: payload ? JSON.stringify(payload) : undefined,
    });
    if (response.status === 429 || response.status >= 500) {
      await response.body?.cancel().catch(() => {});
      throw new ValhallaError("unavailable");
    }
    if (!response.body) throw new ValhallaError("invalid_response");
    const reader = response.body.getReader();
    try {
      if (Number(response.headers.get("content-length")) > maxBytes) throw new ValhallaError("limit");
      const chunks: Uint8Array[] = [];
      let bytes = 0;
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        bytes += value.length;
        if (bytes > maxBytes) throw new ValhallaError("limit");
        chunks.push(value);
      }
      const data: unknown = JSON.parse(Buffer.concat(chunks, bytes).toString("utf8"));
      if (response.ok) return data;
      const code = failureResponse.safeParse(data).data?.error_code;
      if (code === 125 || code === 140) throw new ValhallaError("unsupported", code);
      if (code === 170 || code === 442) throw new ValhallaError("no_route", code);
      if (action === "isochrone" && code === 171) throw new ValhallaError("no_route", code);
      if ([150, 151, 152].includes(code ?? 0) && action === "isochrone") throw new ValhallaError("limit", code);
      if (code === 150 || code === 154 || code === 171) throw new ValhallaError("batch_error", code);
      throw new ValhallaError("invalid_response", code);
    } finally {
      await reader.cancel().catch(() => {});
      reader.releaseLock();
    }
  }
}
