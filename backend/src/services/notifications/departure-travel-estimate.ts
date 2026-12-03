import { randomUUID } from "node:crypto";
import { getValhallaConfig } from "../../config/valhalla.js";
import type { RoutingPoint } from "../../types/routing/routing-provider.js";
import type { TrustedTravelEstimateInputs, TrustedTravelEstimateSource } from "../../types/routing/trusted-travel-estimate.js";
import { getTravelMatrixService } from "../routing/valhalla-route-preview.service.js";

export class DepartureTravelEstimate implements TrustedTravelEstimateSource {
  available() {
    return getValhallaConfig() !== null;
  }

  async find(inputs: TrustedTravelEstimateInputs, origin: RoutingPoint, destination: RoutingPoint) {
    const [estimate] = await getTravelMatrixService().estimate([{
      id: inputs.userId, scope: inputs.userId, origin,
      profile: { mode: inputs.transportationMode }, routingAuthorized: true,
    }], [{ id: inputs.outingId, point: destination }]);
    if (estimate?.status !== "REACHABLE" || estimate.duration_seconds === null) return null;
    const calculatedAt = new Date(estimate.calculated_at);
    return {
      ...inputs, calculatedAt, reference: randomUUID(), durationSeconds: Math.ceil(estimate.duration_seconds),
      expiresAt: new Date(calculatedAt.getTime() + 5 * 60_000),
    };
  }
}
