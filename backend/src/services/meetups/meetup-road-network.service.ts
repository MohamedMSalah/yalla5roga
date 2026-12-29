import type { RouteAlternative } from "../../types/routing/route-preview.js";
import type { RoutingPoint } from "../../types/routing/routing-provider.js";
import type { ParticipantReadiness } from "../../types/meetups/meetup-session.js";
import { RoutingCacheService } from "../routing/routing-cache.service.js";
import type { ValhallaClient, ValhallaExpansionEdge } from "../routing/valhalla-client.js";
import { getValhallaClient } from "../routing/valhalla-route-preview.service.js";

export type RoadBranchTier = "primary" | "secondary";

export type MeetupRoadOrigin = {
  originKey: string;
  latitude: number;
  longitude: number;
  visibility: "SELF" | "EXACT" | "APPROXIMATE";
};

export type MeetupRoadSegment = {
  id: string;
  originKey: string;
  parentId: string | null;
  tier: RoadBranchTier;
  depth: number;
  shared: boolean;
  startProgress: number;
  endProgress: number;
  coordinates: [number, number][];
};

export type MeetupRoadNetwork = {
  available: boolean;
  inputVersion: number;
  convergenceCenter: { latitude: number; longitude: number } | null;
  origins: MeetupRoadOrigin[];
  segments: MeetupRoadSegment[];
};

const MAX_ORIGINS = 8;
const MAX_BRANCH_EDGES_PER_ORIGIN = 85;
const CONVERGENCE_MIN_DISTANCE_METERS = 120;
const PER_ORIGIN_TIMEOUT_MS = 2500;
const EXPANSION_CONTOUR_MINUTES = 2;
const EXPANSION_CONCURRENCY = 2;
const CACHE_TTL_MS = 60_000;
const CACHE_MAX_ENTRIES = 32;

const cacheKeyCoord = (n: number) => n.toFixed(4);
const segQuant = (n: number) => n.toFixed(5);

export function validLatLon(lat: number, lon: number): boolean {
  return Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 85.051129 && Math.abs(lon) <= 180;
}

export function haversineMeters(a: RoutingPoint, b: RoutingPoint): number {
  const rad = Math.PI / 180;
  const dLat = (b.latitude - a.latitude) * rad;
  const dLon = (b.longitude - a.longitude) * rad;
  const lat1 = a.latitude * rad;
  const lat2 = b.latitude * rad;
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) ** 2;
  return 2 * 6_371_000 * Math.asin(Math.min(1, Math.sqrt(h)));
}

/**
 * Projects ONLY already-authorized, visible origins allowed on the map.
 * Never exposes a HIDDEN peer's origin. Uses stable index keys matching
 * Flutter's `MeetupReachabilityOverlay.visibleGroupAreas(session, stable: true)`.
 */
export function selectVisibleRoadOrigins(
  readinessParticipants: readonly ParticipantReadiness[],
  selfOrigin: RoutingPoint | null,
): MeetupRoadOrigin[] {
  const origins: MeetupRoadOrigin[] = [];
  const selfReady = readinessParticipants.some(p => p.is_self && p.status === "READY");
  if (selfReady && selfOrigin && validLatLon(selfOrigin.latitude, selfOrigin.longitude)) {
    origins.push({
      originKey: "self",
      latitude: selfOrigin.latitude,
      longitude: selfOrigin.longitude,
      visibility: "SELF",
    });
  }
  const peers = readinessParticipants.filter(p => !p.is_self);
  for (let index = 0; index < peers.length && origins.length < MAX_ORIGINS; index++) {
    const peer = peers[index]!;
    if (peer.status !== "READY") continue;
    const visibility = peer.visibility;
    const pt = peer.starting_point;
    if ((visibility !== "EXACT" && visibility !== "APPROXIMATE") || !pt) continue;
    if (!validLatLon(pt.latitude, pt.longitude)) continue;
    origins.push({
      originKey: `group-member-${index}`,
      latitude: pt.latitude,
      longitude: pt.longitude,
      visibility,
    });
  }
  return origins;
}

export function canonicalSegmentKey(coords: readonly [number, number][]): string {
  const first = coords[0]!;
  const last = coords.at(-1)!;
  const a = `${segQuant(first[0])},${segQuant(first[1])}`;
  const b = `${segQuant(last[0])},${segQuant(last[1])}`;
  return a <= b ? `${a}|${b}` : `${b}|${a}`;
}

function polylineLengthMeters(coords: readonly [number, number][]): number {
  let total = 0;
  for (let i = 1; i < coords.length; i++) {
    total += haversineMeters(
      { latitude: coords[i - 1]![1], longitude: coords[i - 1]![0] },
      { latitude: coords[i]![1], longitude: coords[i]![0] },
    );
  }
  return total;
}

/**
 * Splits a decoded Valhalla route LineString into connected primary segments
 * whose `startProgress..endProgress` span [0.0, 0.55] proportionally by distance.
 */
export function buildPrimaryRouteSegments(
  originKey: string,
  route: Pick<RouteAlternative, "geometry">,
  maxProgress = 0.55,
): MeetupRoadSegment[] {
  const coords = route.geometry.coordinates.filter(
    (c): c is [number, number] =>
      Array.isArray(c) && c.length >= 2 && validLatLon(c[1]!, c[0]!),
  );
  if (coords.length < 2) return [];
  const totalLen = polylineLengthMeters(coords);
  if (totalLen <= 0) return [];

  // Group into compact connected polylines (~120m+ chunks or at most 28 segments)
  const targetChunk = Math.max(totalLen / 28, 120);
  const segments: MeetupRoadSegment[] = [];
  let chunk: [number, number][] = [coords[0]!];
  let chunkStartDist = 0;
  let runningDist = 0;
  let chunkDist = 0;
  let parentId: string | null = null;

  const flush = (endDist: number) => {
    if (chunk.length < 2) return;
    const id = `${originKey}:p:${segments.length}`;
    segments.push({
      id,
      originKey,
      parentId,
      tier: "primary",
      depth: 0,
      shared: false,
      startProgress: Number(((chunkStartDist / totalLen) * maxProgress).toFixed(4)),
      endProgress: Number((Math.min(1, endDist / totalLen) * maxProgress).toFixed(4)),
      coordinates: chunk.map(p => [p[0], p[1]]),
    });
    parentId = id;
  };

  for (let i = 1; i < coords.length; i++) {
    const prev = coords[i - 1]!;
    const curr = coords[i]!;
    const step = haversineMeters(
      { latitude: prev[1], longitude: prev[0] },
      { latitude: curr[1], longitude: curr[0] },
    );
    if (step === 0) continue;
    chunk.push(curr);
    runningDist += step;
    chunkDist += step;
    if (chunkDist >= targetChunk && i < coords.length - 1) {
      flush(runningDist);
      chunk = [curr];
      chunkStartDist = runningDist;
      chunkDist = 0;
    }
  }
  flush(totalLen);
  return segments;
}

/**
 * Builds a 100% connected BFS road tree from Valhalla `/expansion` edges.
 * Discards disconnected/orphan edges whose `pred_edge_id` chain cannot reach a root.
 */
export function buildConnectedBranchSegments(
  originKey: string,
  edges: readonly ValhallaExpansionEdge[],
  maxEdges = MAX_BRANCH_EDGES_PER_ORIGIN,
): MeetupRoadSegment[] {
  if (!edges.length || maxEdges <= 0) return [];
  const byEdgeId = new Map<number, ValhallaExpansionEdge>();
  const childrenByPred = new Map<number, ValhallaExpansionEdge[]>();

  for (const edge of edges) {
    const { edge_id: edgeId } = edge.properties;
    const coords = edge.geometry.coordinates;
    if (!Array.isArray(coords) || coords.length < 2) continue;
    if (!coords.every(c => validLatLon(c[1]!, c[0]!))) continue;
    if (byEdgeId.has(edgeId)) continue;
    byEdgeId.set(edgeId, edge);
  }
  if (!byEdgeId.size) return [];

  const roots: ValhallaExpansionEdge[] = [];
  for (const edge of byEdgeId.values()) {
    const predId = edge.properties.pred_edge_id;
    if (!byEdgeId.has(predId) || predId === edge.properties.edge_id) {
      roots.push(edge);
    } else {
      const list = childrenByPred.get(predId) ?? [];
      list.push(edge);
      childrenByPred.set(predId, list);
    }
  }
  if (!roots.length) return [];

  // Only seed from the lowest-cost root cluster (real origin start edge(s))
  roots.sort((a, b) => a.properties.cost - b.properties.cost || a.properties.edge_id - b.properties.edge_id);
  const minCost = roots[0]!.properties.cost;
  const seedRoots = roots.filter(r => r.properties.cost <= minCost + 1e-6);

  type Node = { edge: ValhallaExpansionEdge; depth: number; parentId: string | null };
  const queue: Node[] = seedRoots.map(edge => ({ edge, depth: 0, parentId: null }));
  const visited = new Set<number>(seedRoots.map(r => r.properties.edge_id));
  const selected: Array<{ edge: ValhallaExpansionEdge; depth: number; parentEdgeId: number | null }> = [];

  // Expand ordered by graph cost (min-first scan keeps bounded size tiny and fast)
  while (queue.length && selected.length < maxEdges) {
    queue.sort((a, b) =>
      a.edge.properties.cost - b.edge.properties.cost ||
      a.depth - b.depth ||
      a.edge.properties.edge_id - b.edge.properties.edge_id,
    );
    const current = queue.shift()!;
    const edgeId = current.edge.properties.edge_id;
    const parentEdgeId = current.parentId === null ? null : current.edge.properties.pred_edge_id;
    selected.push({ edge: current.edge, depth: current.depth, parentEdgeId });
    const children = childrenByPred.get(edgeId) ?? [];
    for (const child of children) {
      const cid = child.properties.edge_id;
      if (visited.has(cid)) continue;
      visited.add(cid);
      queue.push({ edge: child, depth: current.depth + 1, parentId: String(edgeId) });
    }
  }

  if (!selected.length) return [];
  const maxCost = Math.max(1, ...selected.map(item => item.edge.properties.cost));
  const idByEdgeId = new Map<number, string>();
  const out: MeetupRoadSegment[] = [];
  const seenKeys = new Set<string>();

  for (const item of selected) {
    const coords = item.edge.geometry.coordinates.map(p => [p[0], p[1]] as [number, number]);
    const key = canonicalSegmentKey(coords);
    if (seenKeys.has(key)) continue;
    seenKeys.add(key);

    const parentSegId = item.parentEdgeId !== null ? (idByEdgeId.get(item.parentEdgeId) ?? null) : null;
    // Skip any edge whose parent was dropped by per-origin dedupe to guarantee tree connectivity
    if (item.parentEdgeId !== null && parentSegId === null) continue;

    const id = `${originKey}:b:${out.length}`;
    idByEdgeId.set(item.edge.properties.edge_id, id);
    const costRatio = Math.min(1, Math.max(0, item.edge.properties.cost / maxCost));
    const start = Number((0.08 + costRatio * 0.62).toFixed(4));
    const span = item.depth <= 1 ? 0.14 : 0.12;
    const end = Number(Math.min(0.92, start + span).toFixed(4));
    out.push({
      id,
      originKey,
      parentId: parentSegId,
      tier: item.depth === 0 ? "primary" : "secondary",
      depth: item.depth,
      shared: false,
      startProgress: start,
      endProgress: Math.max(start + 0.04, end),
      coordinates: coords,
    });
  }
  return out;
}

/**
 * Deduplicates overlapping segments across origins while marking segments
 * traversed by >= 2 distinct origins as `shared: true`.
 */
export function mergeAndMarkSharedSegments(segments: readonly MeetupRoadSegment[]): MeetupRoadSegment[] {
  const byKey = new Map<string, { segment: MeetupRoadSegment; origins: Set<string> }>();
  const order: string[] = [];
  for (const segment of segments) {
    if (segment.coordinates.length < 2) continue;
    const key = canonicalSegmentKey(segment.coordinates);
    const existing = byKey.get(key);
    if (!existing) {
      byKey.set(key, { segment: { ...segment }, origins: new Set([segment.originKey]) });
      order.push(key);
    } else {
      existing.origins.add(segment.originKey);
      // Upgrade tier to primary or mark shared if traversed by a different member
      if (existing.origins.size > 1) {
        existing.segment.shared = true;
      }
      if (segment.tier === "primary") {
        existing.segment.tier = "primary";
      }
      if (segment.startProgress < existing.segment.startProgress) {
        existing.segment.startProgress = segment.startProgress;
        existing.segment.endProgress = Math.max(existing.segment.endProgress, segment.endProgress);
      }
    }
  }
  return order.map(key => byKey.get(key)!.segment);
}

export function resolveConvergenceCenter(
  origins: readonly MeetupRoadOrigin[],
  preferredTarget?: RoutingPoint | null,
): { latitude: number; longitude: number } | null {
  if (preferredTarget && validLatLon(preferredTarget.latitude, preferredTarget.longitude)) {
    return { latitude: preferredTarget.latitude, longitude: preferredTarget.longitude };
  }
  if (origins.length >= 2) {
    const lat = origins.reduce((acc, o) => acc + o.latitude, 0) / origins.length;
    const lon = origins.reduce((acc, o) => acc + o.longitude, 0) / origins.length;
    if (validLatLon(lat, lon)) return { latitude: lat, longitude: lon };
  }
  return null;
}

export class MeetupRoadNetworkService {
  private readonly cache = new RoutingCacheService<MeetupRoadNetwork>(
    CACHE_TTL_MS,
    CACHE_MAX_ENTRIES,
    value => value.available && value.segments.length > 0,
    "meetup_road_network",
  );

  constructor(private readonly client: () => ValhallaClient | null = getValhallaClient) {}

  async compute(params: {
    inputVersion: number;
    origins: readonly MeetupRoadOrigin[];
    preferredTarget?: RoutingPoint | null;
    signal: AbortSignal;
  }): Promise<MeetupRoadNetwork> {
    const { inputVersion, origins, preferredTarget, signal } = params;
    const empty: MeetupRoadNetwork = {
      available: false,
      inputVersion,
      convergenceCenter: null,
      origins: [...origins],
      segments: [],
    };
    const valhalla = this.client();
    if (!valhalla || !origins.length) return empty;
    signal.throwIfAborted();

    const convergenceCenter = resolveConvergenceCenter(origins, preferredTarget);
    const cacheKey = JSON.stringify([
      inputVersion,
      origins.map(o => [o.originKey, cacheKeyCoord(o.latitude), cacheKeyCoord(o.longitude)]),
      convergenceCenter ? [cacheKeyCoord(convergenceCenter.latitude), cacheKeyCoord(convergenceCenter.longitude)] : null,
    ]);

    const resolved = await this.cache.resolve(
      [cacheKey],
      async (_keys, sharedSignal) => {
        const value = await this.fetchNetwork(valhalla, inputVersion, origins, convergenceCenter, sharedSignal);
        return new Map([[cacheKey, value]]);
      },
      signal,
    );
    return resolved.get(cacheKey) ?? empty;
  }

  private async fetchNetwork(
    valhalla: ValhallaClient,
    inputVersion: number,
    origins: readonly MeetupRoadOrigin[],
    convergenceCenter: { latitude: number; longitude: number } | null,
    signal: AbortSignal,
  ): Promise<MeetupRoadNetwork> {
    const collected: MeetupRoadSegment[] = [];
    let next = 0;

    const worker = async () => {
      while (next < origins.length) {
        signal.throwIfAborted();
        const origin = origins[next++]!;
        const originSignal = AbortSignal.any([signal, AbortSignal.timeout(PER_ORIGIN_TIMEOUT_MS)]);
        const point: RoutingPoint = { latitude: origin.latitude, longitude: origin.longitude };

        const [expansion, primaryRoute] = await Promise.all([
          valhalla
            .expandOrigin(point, { mode: "CAR" }, originSignal, EXPANSION_CONTOUR_MINUTES)
            .catch(() => null),
          convergenceCenter && haversineMeters(point, convergenceCenter) >= CONVERGENCE_MIN_DISTANCE_METERS
            ? valhalla.route("auto", point, convergenceCenter, originSignal).catch(() => null)
            : Promise.resolve(null),
        ]);
        signal.throwIfAborted();

        if (primaryRoute) {
          collected.push(...buildPrimaryRouteSegments(origin.originKey, primaryRoute));
        }
        if (expansion && expansion.length > 0) {
          collected.push(...buildConnectedBranchSegments(origin.originKey, expansion));
        }
      }
    };

    await Promise.all(
      Array.from({ length: Math.min(EXPANSION_CONCURRENCY, origins.length) }, worker),
    );
    signal.throwIfAborted();

    const segments = mergeAndMarkSharedSegments(collected);
    return {
      available: segments.length > 0,
      inputVersion,
      convergenceCenter,
      origins: [...origins],
      segments,
    };
  }
}
