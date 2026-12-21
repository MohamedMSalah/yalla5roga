import type { RoutingDestination, RoutingHealth, RoutingMeasurement, RoutingOutcome, RoutingParticipant,
  RoutingPoint, RoutingProfile, RoutingProvider, TravelEstimate } from "../../types/routing/routing-provider.js";
import { validRoutingPoint } from "../../types/routing/routing-provider.js";
import { profileKey, RoutingCacheService, routingKey } from "./routing-cache.service.js";
import type { RoutingHealthService } from "./routing-health.service.js";

type Measurement = { outcome: RoutingOutcome<RoutingMeasurement>; calculatedAt: string };
type Pair = { key: string; origin: RoutingPoint;
  destination: RoutingDestination & { point: RoutingPoint }; profile: RoutingProfile };
type MatrixRow = { origin: RoutingPoint; cells: Map<string, Pair[]> };

export class TravelMatrixService {
  private readonly cache: RoutingCacheService<Measurement>;

  constructor(private readonly provider: RoutingProvider | null, private readonly health: RoutingHealthService | null,
    ttlSeconds: number) {
    this.cache = new RoutingCacheService(ttlSeconds * 1000, 4096,
      ({ outcome }) => outcome.status === "REACHABLE" || outcome.status === "UNREACHABLE", "matrix");
  }

  canEstimate({ routingAuthorized, origin, profile }: RoutingParticipant) {
    return Boolean(this.provider && routingAuthorized && validRoutingPoint(origin) && profile &&
      !this.provider.matrixRestriction(profile));
  }

  async estimate(participants: readonly RoutingParticipant[], destinations: readonly RoutingDestination[],
    signal?: AbortSignal): Promise<TravelEstimate[]> {
    signal?.throwIfAborted();
    const needsGraph = destinations.some(destination => validRoutingPoint(destination.point)) &&
      participants.some(participant => this.canEstimate(participant));
    const deadline = AbortSignal.timeout(15_000);
    const workSignal = signal ? AbortSignal.any([signal, deadline]) : deadline;
    const graph = needsGraph ? await this.health?.check({ signal: workSignal }).catch(error => {
      if (!deadline.aborted) throw error;
      return null;
    }) : null;
    const graphVersion = graph?.graphVersion ?? null;
    const calculatedAt = new Date().toISOString();
    const groups = new Map<string, Pair[]>();
    const estimates: TravelEstimate[] = [];
    const positions = new Map<string, number[]>();
    for (const participant of participants) for (const destination of destinations) {
      const { origin, profile } = participant;
      const point = destination.point;
      const unavailable = this.unavailable(participant, destination, graph);
      estimates.push(this.normalize(participant, destination, {
        outcome: unavailable ?? { status: "TEMPORARILY_UNAVAILABLE" }, calculatedAt,
      }, graphVersion));
      if (!unavailable && origin && point && profile && graphVersion) {
        const group = profileKey(profile);
        const pairs = groups.get(group) ?? [];
        const key = routingKey("matrix", participant.scope, graphVersion, profile, origin, point);
        pairs.push({ key, origin, destination: { ...destination, point }, profile });
        groups.set(group, pairs);
        const indices = positions.get(key) ?? [];
        indices.push(estimates.length - 1);
        positions.set(key, indices);
      }
    }
    const resolveGroup = async (pairs: Pair[]) => {
      if (deadline.aborted) return;
      const unique = new Map(pairs.map(pair => [pair.key, pair]));
      const results = await this.cache.resolve([...unique.keys()], (keys, shared) =>
        this.load(keys.map(key => unique.get(key)!), graphVersion!, shared), workSignal).catch(error => {
        if (!deadline.aborted) throw error;
        return null;
      });
      for (const [key, result] of results ?? []) {
        for (const index of positions.get(key) ?? []) {
          // Keys are coordinate-based. Use the current request's identifiers when reusing a measurement.
          estimates[index] = { ...estimates[index],
            ...this.measurementFields(result, graphVersion) };
        }
      }
    };
    // Small pedestrian and bicycle matrices use a broad one-way search.
    // For intercity spans, keep both from occupying the two cores while
    // other profiles and foreground previews are still in flight. The span
    // only orders work. All cells retain their original costing and deadlines.
    const foreground: Pair[][] = [];
    const broad: Pair[][] = [];
    for (const pairs of groups.values()) {
      const mode = pairs[0].profile.mode;
      const long = (mode === "BICYCLE" || mode === "WALKING") && pairs.some(({ origin, destination }) =>
        Math.abs(origin.latitude - destination.point.latitude) >= 1 ||
        Math.abs(origin.longitude - destination.point.longitude) >= 1);
      (long ? broad : foreground).push(pairs);
    }
    await Promise.all(foreground.map(resolveGroup));
    for (const pairs of broad) await resolveGroup(pairs);
    signal?.throwIfAborted();
    return estimates;
  }

  private unavailable(participant: RoutingParticipant, destination: RoutingDestination, graph?: RoutingHealth | null):
    Exclude<RoutingOutcome<never>, { status: "REACHABLE" }> | null {
    if (!validRoutingPoint(participant.origin)) return { status: "STARTING_LOCATION_REQUIRED" };
    if (!participant.routingAuthorized) return { status: "ROUTING_CONSENT_REQUIRED" };
    if (!participant.profile) return { status: "TRANSPORTATION_MODE_REQUIRED" };
    const restriction = this.provider?.matrixRestriction(participant.profile);
    if (restriction) return { status: "UNSUPPORTED_TRANSPORTATION", reason: restriction };
    if (!validRoutingPoint(destination.point)) return { status: "ROUTING_ERROR", reason: "DESTINATION_COORDINATES_UNAVAILABLE" };
    if (!this.provider || !graph) return { status: "TEMPORARILY_UNAVAILABLE" };
    if (!graph.supportsMatrices) return { status: "TEMPORARILY_UNAVAILABLE", reason: "MATRIX_OPERATION_UNAVAILABLE" };
    return null;
  }

  private async load(pairs: readonly Pair[], graphVersion: string, signal: AbortSignal) {
    // Form rectangular batches only for missing cells. Identical origins and destinations can share a calculation.
    const byOrigin = new Map<string, MatrixRow>();
    for (const pair of pairs) {
      const source = JSON.stringify([pair.origin.latitude, pair.origin.longitude]);
      const row = byOrigin.get(source) ?? { origin: pair.origin, cells: new Map<string, Pair[]>() };
      byOrigin.set(source, row);
      const target = JSON.stringify([pair.destination.point.latitude, pair.destination.point.longitude]);
      const cell = row.cells.get(target) ?? [];
      cell.push(pair);
      row.cells.set(target, cell);
    }
    const rectangular = new Map<string, MatrixRow[]>();
    for (const row of byOrigin.values()) {
      const key = JSON.stringify([...row.cells.keys()].sort());
      const rows = rectangular.get(key) ?? [];
      rows.push(row);
      rectangular.set(key, rows);
    }
    const results = new Map<string, Measurement>();
    for (const rows of rectangular.values()) {
      const targets = [...rows[0].cells.entries()];
      const matrix = await this.provider!.matrix(pairs[0].profile, rows.map(row => row.origin),
        targets.map(([, cells]) => cells[0].destination.point), signal);
      const calculatedAt = new Date().toISOString();
      rows.forEach((row, i) => targets.forEach(([target], j) => {
        const outcome = matrix[i]?.[j] ?? { status: "ROUTING_ERROR" };
        for (const pair of row.cells.get(target)!) results.set(pair.key, { outcome, calculatedAt });
      }));
    }
    const hasReusableCells = [...results.values()].some(({ outcome }) =>
      outcome.status === "REACHABLE" || outcome.status === "UNREACHABLE");
    if (hasReusableCells && (await this.health!.check({ signal }))?.graphVersion !== graphVersion) {
      return new Map(pairs.map(pair => [pair.key, {
        outcome: { status: "TEMPORARILY_UNAVAILABLE", reason: "GRAPH_CHANGED_DURING_REQUEST" },
        calculatedAt: new Date().toISOString(),
      } satisfies Measurement]));
    }
    return results;
  }

  private normalize(participant: RoutingParticipant, destination: RoutingDestination, measurement: Measurement,
    graphVersion: string | null): TravelEstimate {
    return {
      participant_id: participant.id, place_id: destination.id, transportation_mode: participant.profile?.mode ?? null,
      ...this.measurementFields(measurement, graphVersion),
    };
  }

  private measurementFields({ outcome, calculatedAt }: Measurement, graphVersion: string | null) {
    return {
      duration_seconds: outcome.status === "REACHABLE" ? outcome.value.duration_seconds : null,
      distance_meters: outcome.status === "REACHABLE" ? outcome.value.distance_meters : null,
      status: outcome.status,
      reason_code: outcome.status === "REACHABLE" ? null : outcome.reason ?? null,
      estimate_quality: outcome.status === "REACHABLE" ? "ESTIMATED" as const : null,
      calculated_at: calculatedAt, routing_graph_version: graphVersion,
    };
  }
}
