import { randomUUID } from "node:crypto";
import type { transportation_mode } from "@prisma/client";
import { getValhallaConfig } from "../../config/valhalla.js";
import type { RoutingPoint } from "../../types/routing/routing-provider.js";
import type { TrustedTravelEstimateInputs, TrustedTravelEstimateSource } from "../../types/routing/trusted-travel-estimate.js";
import { compareRoutes } from "../meetups/transportation-recommendation.service.js";
import { getRoutePreviewService } from "../routing/valhalla-route-preview.service.js";

const persistedModes = new Set<string>([
  "CAR",
  "MOTORCYCLE",
  "METRO",
  "WALKING",
  "BICYCLE",
  "MOTOR_SCOOTER",
  "TAXI",
]);

export class DepartureTravelEstimate implements TrustedTravelEstimateSource {
  available() {
    return getValhallaConfig() !== null;
  }

  async find(inputs: TrustedTravelEstimateInputs, origin: RoutingPoint, destination: RoutingPoint) {
    const point = (value: RoutingPoint) => ({ ...value, name: null, name_ar: null });
    const comparison = await compareRoutes(getRoutePreviewService(), {
      ownerId: inputs.userId, context: { kind: "outing", id: inputs.outingId },
      input_version: 1, expiresAt: new Date(Date.now() + 12000),
      origin: point(origin), destination: point(destination), routingAuthorized: true,
    });
    const estimate = comparison.options.find(option => persistedModes.has(option.mode));
    if (!estimate) return null;
    const calculatedAt = new Date(estimate.calculated_at);
    return {
      ...inputs,
      transportationMode: estimate.mode as transportation_mode,
      calculatedAt,
      reference: randomUUID(),
      durationSeconds: Math.ceil(estimate.duration_seconds),
      expiresAt: new Date(calculatedAt.getTime() + 5 * 60_000),
    };
  }
}
