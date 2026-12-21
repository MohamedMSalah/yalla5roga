import type { MeetupTransitMode } from "../../types/meetups/transportation-recommendation.js";
import type { ReachableRegion, RoutingMeasurement, RoutingOutcome, RoutingPoint, RoutingProfile, RoutingProvider, RoutingUnavailable }
  from "../../types/routing/routing-provider.js";
import { ValhallaClient, ValhallaError, valhallaCosting } from "./valhalla-client.js";

const unreachable: RoutingUnavailable = { status: "UNREACHABLE" };

function failure(error: unknown): RoutingUnavailable {
  if (error instanceof ValhallaError) {
    switch (error.kind) {
      case "limit":
      case "unavailable": return { status: "TEMPORARILY_UNAVAILABLE" };
      case "unsupported": return { status: "UNSUPPORTED_TRANSPORTATION", reason: "OPERATION_UNSUPPORTED" };
      case "no_transit": return { status: "UNSUPPORTED_TRANSPORTATION", reason: "NO_TRANSIT_ITINERARY" };
      case "no_route": return unreachable;
    }
  }
  return { status: "ROUTING_ERROR" };
}

export class ValhallaRoutingProvider implements RoutingProvider {
  constructor(private readonly client: ValhallaClient, private readonly batchSize: number) {}

  async graph(signal: AbortSignal) {
    const { version, tileset_last_modified, available_actions } = await this.client.status(signal);
    const supports = (action: string) => available_actions.some(value => value.replace(/^\//, "") === action);
    return { graphVersion: `valhalla:${version}:${tileset_last_modified}`,
      supportsRoutes: supports("route"), supportsMatrices: supports("sources_to_targets"),
      supportsIsochrones: supports("isochrone") };
  }

  async transitTiles(signal: AbortSignal) {
    return (await this.client.status(signal, true)).has_transit_tiles ?? null;
  }

  async route(profile: RoutingProfile, origin: RoutingPoint, destination: RoutingPoint, signal: AbortSignal) {
    try {
      const value = await this.client.route(valhallaCosting[profile.mode], origin, destination, signal, profile);
      return { status: "REACHABLE", value } as const;
    } catch (error) {
      signal.throwIfAborted();
      return failure(error);
    }
  }

  async transitJourney(mode: MeetupTransitMode, origin: RoutingPoint, destination: RoutingPoint, signal: AbortSignal):
    Promise<RoutingOutcome<RoutingMeasurement>> {
    try {
      return { status: "REACHABLE", value: await this.client.transitJourney(mode, origin, destination, signal) };
    } catch (error) {
      signal.throwIfAborted();
      if (error instanceof ValhallaError && error.kind === "no_transit") return unreachable;
      return failure(error);
    }
  }

  matrixRestriction(profile: RoutingProfile) {
    if (profile.mode === "METRO") return "TRANSIT_MATRIX_UNSUPPORTED";
    if (profile.departure) return "DEPARTURE_TIME_UNSUPPORTED";
    return null;
  }

  async isochrone(profile: RoutingProfile, origin: RoutingPoint, contourMinutes: number,
    signal: AbortSignal): Promise<RoutingOutcome<ReachableRegion>> {
    const costing = valhallaCosting[profile.mode];
    const restriction = this.matrixRestriction(profile);
    if (costing === "multimodal" || restriction) {
      return { status: "UNSUPPORTED_TRANSPORTATION", reason: restriction ?? "OPERATION_UNSUPPORTED" };
    }
    try {
      const geometries = await this.client.isochrone(costing, origin, contourMinutes, signal, profile);
      return { status: "REACHABLE", value: { geometries } };
    } catch (error) {
      signal.throwIfAborted();
      if (error instanceof ValhallaError && error.kind === "no_route") {
        return { status: "UNREACHABLE", reason: "OUTSIDE_ROUTING_COVERAGE" };
      }
      return failure(error);
    }
  }

  async matrix(profile: RoutingProfile, origins: readonly RoutingPoint[], destinations: readonly RoutingPoint[],
    signal: AbortSignal): Promise<RoutingOutcome<RoutingMeasurement>[][]> {
    const output: RoutingOutcome<RoutingMeasurement>[][] = origins.map(() => []);
    const costing = valhallaCosting[profile.mode];
    const restriction = this.matrixRestriction(profile);
    if (costing === "multimodal" || restriction) {
      return origins.map(() => destinations.map(() =>
        ({ status: "UNSUPPORTED_TRANSPORTATION", reason: restriction ?? undefined })));
    }
    let recoveryBudget = 8;
    const evaluate = async (from: number, rows: number, to: number, cols: number): Promise<void> => {
      signal.throwIfAborted();
      try {
        const result = await this.client.matrixBatch(costing, origins.slice(from, from + rows),
          destinations.slice(to, to + cols), signal, profile);
        result.forEach((row, i) => row.forEach((value, j) => {
          output[from + i][to + j] = value === null ? unreachable : value === undefined ?
            { status: "ROUTING_ERROR", reason: "INCOMPLETE_MATRIX_CELL" } : { status: "REACHABLE", value };
        }));
      } catch (error) {
        signal.throwIfAborted();
        const split = error instanceof ValhallaError && (error.kind === "batch_error" || error.kind === "no_route");
        if (split && rows * cols > 1 && recoveryBudget >= 2) {
          recoveryBudget -= 2;
          if (rows >= cols) {
            const half = Math.floor(rows / 2);
            await evaluate(from, half, to, cols);
            await evaluate(from + half, rows - half, to, cols);
          } else {
            const half = Math.floor(cols / 2);
            await evaluate(from, rows, to, half);
            await evaluate(from, rows, to + half, cols - half);
          }
          return;
        }
        let outcome = split && rows * cols > 1 ? { status: "ROUTING_ERROR" } as const : failure(error);
        if (rows * cols === 1 && error instanceof ValhallaError && error.engineCode === 171) {
          outcome = { status: "UNREACHABLE", reason: "OUTSIDE_ROUTING_COVERAGE" };
        }
        for (let i = from; i < from + rows; i++) for (let j = to; j < to + cols; j++) output[i][j] = outcome;
      }
    };
    // Fit tall, narrow matrices (e.g. 20 origins and one place) in a single call.
    let rowsPerBatch = Math.min(Math.max(1, origins.length), Math.max(
      Math.floor(Math.sqrt(this.batchSize)), Math.floor(this.batchSize / Math.max(1, destinations.length))));
    // Minimize calls including the wider final strip. Keep the old shape on ties.
    const calls = (height: number) => {
      const full = Math.floor(origins.length / height);
      const tail = origins.length % height;
      const width = (rows: number) => Math.ceil(destinations.length / Math.floor(this.batchSize / rows));
      return full * width(height) + (tail ? width(tail) : 0);
    };
    for (let height = 1; height <= Math.min(origins.length, this.batchSize); height++) {
      if (calls(height) < calls(rowsPerBatch)) rowsPerBatch = height;
    }
    for (let from = 0; from < origins.length; from += rowsPerBatch) {
      const rows = Math.min(rowsPerBatch, origins.length - from);
      const colsPerBatch = Math.floor(this.batchSize / rows);
      for (let to = 0; to < destinations.length; to += colsPerBatch) {
        await evaluate(from, rows, to, Math.min(colsPerBatch, destinations.length - to));
      }
    }
    return output;
  }
}
