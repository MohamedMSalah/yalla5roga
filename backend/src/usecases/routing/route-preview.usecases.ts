import type { Prisma } from "@prisma/client";
import { StartingLocationOverrideRepository } from "../../repositories/users/starting-location-override.repository.js";
import { compareRoutes } from "../../services/meetups/transportation-recommendation.service.js";
import type { RoutePreviewService } from "../../services/routing/route-preview.service.js";
import { getRoutePreviewService } from "../../services/routing/valhalla-route-preview.service.js";
import { isRoutePoint, type RoutePoint } from "../../types/routing/route-preview.js";
import type { StartingLocationContext } from "../../types/users/starting-location-override.js";
import { ConflictError } from "../../utils/errors.js";
import { GetEffectiveStartingLocationUseCase } from "../users/starting-location-override.usecases.js";

export class RoutePreviewAuthorizationPolicy {
  constructor(private readonly startingLocation = new GetEffectiveStartingLocationUseCase()) {}

  readOwnStartingLocation(tx: Prisma.TransactionClient, authenticatedUid: string, context: StartingLocationContext) {
    return this.startingLocation.read(tx, authenticatedUid, context);
  }
}

type AuthorizedInputs = Awaited<ReturnType<RoutePreviewAuthorizationPolicy["readOwnStartingLocation"]>>;

function destinationPoint(value: unknown): RoutePoint {
  if (!isRoutePoint(value)) throw new ConflictError("Destination coordinates are unavailable", "route_destination_unavailable");
  return value;
}

async function preview(service: RoutePreviewService, ownerId: string, context: StartingLocationContext,
    { effective, expiresAt, routingAuthorized }: AuthorizedInputs, destination: RoutePoint, signal?: AbortSignal) {
  if (expiresAt <= new Date()) throw new ConflictError("Route preview context has expired");
  const { location, status, input_version, override } = effective;
  const origin = location && isRoutePoint(location)
    ? { latitude: location.latitude, longitude: location.longitude, name: location.name, name_ar: location.name_ar }
    : null;
  const expires = override && override.expires_at < expiresAt ? override.expires_at : expiresAt;
  signal?.throwIfAborted();
  const comparison = await compareRoutes(service, { ownerId, expiresAt: expires, context, input_version, origin, destination, routingAuthorized, signal });
  if (expires <= new Date()) throw new ConflictError("Route preview inputs have expired");
  return {
    input_version, expires_at: expires.toISOString(), starting_location_status: status,
    origin, destination, ...comparison,
  };
}

export class GetMyOutingRouteUseCase {
  constructor(
    private readonly policy = new RoutePreviewAuthorizationPolicy(),
    private readonly repository = new StartingLocationOverrideRepository(),
    private readonly service?: RoutePreviewService,
  ) {}

  async execute(uid: string, outingId: string, signal?: AbortSignal) {
    const context: StartingLocationContext = { kind: "outing", id: outingId };
    const prepare = () => this.repository.transaction(async tx => {
      const own = await this.policy.readOwnStartingLocation(tx, uid, context);
      const outing = await tx.outings.findUniqueOrThrow({ where: { id: outingId }, select: {
        status: true, location_latitude: true, location_longitude: true, location_name: true,
        places_ref: { select: { name_ar: true } },
      } });
      if (outing.status !== "confirmed") {
        throw new ConflictError("The outing venue is not confirmed", "route_destination_unavailable");
      }
      return { own, destination: destinationPoint({
        latitude: outing.location_latitude,
        longitude: outing.location_longitude,
        name: outing.location_name,
        name_ar: outing.places_ref?.name_ar ?? null,
      }) };
    });
    const { own, destination } = await prepare();
    const result = await preview(this.service ?? getRoutePreviewService(), uid, context, own, destination, signal);
    if (own.routingAuthorized) {
      const current = await prepare();
      if (!current.own.routingAuthorized || current.own.effective.input_version !== own.effective.input_version ||
          JSON.stringify(current.own.dependency) !== JSON.stringify(own.dependency) ||
          JSON.stringify(current.destination) !== JSON.stringify(destination)) {
        throw new ConflictError("Refresh the outing to use its current travel inputs");
      }
    }
    return result;
  }
}
