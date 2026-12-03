import { getValhallaConfig } from "../../config/valhalla.js";
import { validRoutingPoint, type RoutingParticipant, type RoutingPoint, type RoutingProfile } from "../../types/routing/routing-provider.js";
import { RoutingCacheService, routingKey } from "./routing-cache.service.js";
import { ValhallaClient, type ValhallaExpansionEdge } from "./valhalla-client.js";

export const roadExpansionBounds = { origins: 6, edgesPerOrigin: 72, edgesPerBatch: 6, pointsPerEdge: 32 } as const;
type Position = [number, number];
type DisplayEdge = { id: number; coordinates: Position[] };
type DisplayNetwork = { slot: number; batches: DisplayEdge[][] };
type DisplayOrigin = { slot: number; point: RoutingPoint; profile: RoutingProfile };
type RoadEdge = { key: string; coordinates: Position[] };
type ExpansionEngine = Pick<ValhallaClient, "expandOrigin" | "status">;
const noPredecessor = 0x3fffffffffff; // Valhalla 3.9.3's invalid GraphId.

const distanceSquared = (a: Position, b: Position) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2;
const same = (a: Position, b: Position) => a[0] === b[0] && a[1] === b[1];

async function expansionGraph(engine: ExpansionEngine, signal: AbortSignal) {
  const { version, tileset_last_modified, available_actions } = await engine.status(signal);
  return available_actions.some(action => action === "expansion" || action === "/expansion")
    ? `${version}:${tileset_last_modified}` : null;
}

// The old readiness consent exposes at most a district to other members. There
// is no consent to show a road near their routing point. Quick Meetup guests
// are explicit entries managed by the sole reader of the session.
export function visualizationOrigins(participants: readonly RoutingParticipant[], requester: string, standalone: boolean) {
  const visible = standalone ? participants : participants.filter(person => person.id === requester);
  return visible.slice(0, roadExpansionBounds.origins).flatMap((person, slot): DisplayOrigin[] => {
    const { origin, profile, routingAuthorized } = person;
    if (!routingAuthorized || !validRoutingPoint(origin) || !profile || profile.mode === "METRO") return [];
    // Derive the input before making any network request. Neither the original
    // point nor private participant IDs enter the visualization pipeline.
    const approximate = (value: number) => Math.round(value * 1000) / 1000;
    return [{ slot, profile, point: { latitude: approximate(origin.latitude), longitude: approximate(origin.longitude) } }];
  });
}

function distanceToLine(point: Position, line: Position[]) {
  let nearest = Infinity;
  for (let i = 1; i < line.length; i++) {
    const from = line[i - 1], to = line[i];
    const size = distanceSquared(from, to);
    if (!size) continue;
    const t = Math.max(0, Math.min(1,
      ((point[0] - from[0]) * (to[0] - from[0]) + (point[1] - from[1]) * (to[1] - from[1])) / size));
    nearest = Math.min(nearest, distanceSquared(point, [from[0] + t * (to[0] - from[0]), from[1] + t * (to[1] - from[1])]));
  }
  return nearest;
}

function simplify(line: Position[]) {
  const result = [line[0]];
  for (let i = 1; i < line.length - 1; i++) {
    if (distanceSquared(result.at(-1)!, line[i]) >= 0.000015 ** 2) result.push(line[i]);
  }
  if (!same(line.at(-1)!, result.at(-1)!)) result.push(line.at(-1)!);
  return result;
}

function shapeKey(line: Position[]) {
  const forward = JSON.stringify(line);
  const backward = JSON.stringify(line.slice().reverse());
  return forward < backward ? forward : backward;
}

export function connectedRoadReplay(features: ValhallaExpansionEdge[], point: RoutingPoint): RoadEdge[] {
  const edges = new Map(features.map(feature => [feature.properties.edge_id, feature]));
  const children = new Map<number, ValhallaExpansionEdge[]>();
  const origin: Position = [point.longitude, point.latitude];
  const roots: { edge: ValhallaExpansionEdge; distance: number }[] = [];
  for (const edge of edges.values()) {
    const { pred_edge_id } = edge.properties;
    if (pred_edge_id === noPredecessor) {
      const distance = distanceToLine(origin, edge.geometry.coordinates);
      if (distance <= 0.002 ** 2) roots.push({ edge, distance });
    } else if (edges.has(pred_edge_id)) {
      const list = children.get(pred_edge_id) ?? [];
      list.push(edge);
      children.set(pred_edge_id, list);
    }
  }
  roots.sort((a, b) => a.distance - b.distance || a.edge.properties.cost - b.edge.properties.cost);
  const root = roots[0]?.edge;
  if (!root) return [];

  const rootLine = root.geometry.coordinates;
  const rootKey = shapeKey(rootLine);
  const frontier = [{ edge: root, line: rootLine }];
  const visited = new Set([root.properties.edge_id]);
  const output: RoadEdge[] = [];
  const shapes = new Set<string>();
  const attach = (edge: ValhallaExpansionEdge, from: Position[]) => {
    const id = edge.properties.edge_id;
    if (visited.has(id)) return;
    const line = edge.geometry.coordinates;
    const touches = (point: Position) => same(point, from[0]) || same(point, from.at(-1)!);
    if (!touches(line[0]) && !touches(line.at(-1)!)) return;
    visited.add(id);
    frontier.push({ edge, line: touches(line[0]) ? line : line.slice().reverse() });
  };
  // Correlation can seed both directions of the same road or several edges at
  // the snapped intersection. Do not seed disconnected alternatives.
  for (const { edge } of roots.slice(1)) {
    const line = edge.geometry.coordinates;
    if (shapeKey(line) === rootKey || [rootLine[0], rootLine.at(-1)!].some(node =>
      distanceSquared(node, origin) <= roots[0].distance + 0.00002 ** 2 &&
      (same(node, line[0]) || same(node, line.at(-1)!)))) attach(edge, rootLine);
  }

  // Use Valhalla's predecessor links and settled cost to replay the connected
  // prefix. Reached/settled dedupe can change the serializer's original order.
  while (frontier.length && output.length < roadExpansionBounds.edgesPerOrigin) {
    frontier.sort((a, b) => b.edge.properties.cost - a.edge.properties.cost ||
      b.edge.properties.edge_id - a.edge.properties.edge_id);
    const { edge, line } = frontier.pop()!;
    const key = shapeKey(line);
    if (!shapes.has(key)) {
      const coordinates = simplify(line);
      if (coordinates.length < 2 || coordinates.length > roadExpansionBounds.pointsPerEdge) continue;
      shapes.add(key);
      output.push({ key, coordinates });
    }
    for (const child of children.get(edge.properties.edge_id) ?? []) attach(child, line);
  }
  return output;
}

export class RoadNetworkExpansionService {
  private readonly cache: RoutingCacheService<RoadEdge[]>;
  private running = false;

  constructor(private readonly engine: ExpansionEngine | null, ttlMs: number,
    private readonly maxOutputBytes = 96 * 1024) {
    this.cache = new RoutingCacheService(ttlMs, 48, edges => edges.length > 0);
  }

  get enabled() { return this.engine !== null; }

  async expand(scopeKey: string, origins: DisplayOrigin[], cancelled: AbortSignal) {
    const networks: DisplayNetwork[] = [];
    const signal = AbortSignal.any([cancelled, AbortSignal.timeout(3500)]);
    const engine = this.engine;
    if (!engine || this.running || cancelled.aborted || !origins.length) return { networks };
    this.running = true;
    const ids = new Map<string, number>();
    let bytes = 32;
    try {
      const graph = await expansionGraph(engine, signal);
      if (!graph) return { networks };
      for (const { slot, point, profile } of origins) {
        if (signal.aborted) break;
        const key = routingKey("expansion", scopeKey, graph, profile, point, point);
        const cached = await this.cache.resolve([key], async (_, shared) => {
          const features = await engine.expandOrigin(point, profile, shared);
          const currentGraph = await expansionGraph(engine, shared);
          return new Map([[key, currentGraph === graph ? connectedRoadReplay(features, point) : []]]);
        }, signal).catch(() => null);
        const edges = cached?.get(key) ?? [];
        const batches: DisplayEdge[][] = [];
        bytes += 32;
        for (const [index, edge] of edges.entries()) {
          const id = ids.get(edge.key) ?? ids.size;
          const item = { id, coordinates: edge.coordinates };
          bytes += Buffer.byteLength(JSON.stringify(item)) + 4;
          if (bytes > this.maxOutputBytes) break;
          ids.set(edge.key, id);
          if (index % roadExpansionBounds.edgesPerBatch === 0) batches.push([]);
          batches.at(-1)!.push(item);
        }
        if (batches.length) networks.push({ slot, batches });
      }
      return { networks: cancelled.aborted ? [] : networks };
    } catch {
      return { networks: [] };
    } finally {
      this.running = false;
    }
  }
}

let service: RoadNetworkExpansionService | undefined;
export function getRoadNetworkExpansionService() {
  if (service) return service;
  const config = getValhallaConfig();
  if (!config?.expansionBaseUrl) return service = new RoadNetworkExpansionService(null, 0);
  const client = new ValhallaClient({ ...config, baseUrl: config.expansionBaseUrl,
    timeoutMs: Math.min(2500, config.timeoutMs), maxConcurrentRequests: 1 });
  return service = new RoadNetworkExpansionService(client, config.cacheTtlSeconds * 1000);
}
