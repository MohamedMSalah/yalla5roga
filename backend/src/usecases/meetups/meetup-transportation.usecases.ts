import { isDeepStrictEqual } from "node:util";
import { TransportationRecommendationService } from "../../services/meetups/transportation-recommendation.service.js";
import { GetEffectiveStartingLocationUseCase } from "../users/starting-location-override.usecases.js";
import { validRoutingPoint } from "../../types/routing/routing-provider.js";
import { ConflictError, NotFoundError } from "../../utils/errors.js";
import type { GetMeetupResultsUseCase } from "./meetup-result.usecases.js";

export class GetMeetupTransportationUseCase {
  constructor(private readonly results: GetMeetupResultsUseCase,
    private readonly transportation = new TransportationRecommendationService(),
    private readonly locations = new GetEffectiveStartingLocationUseCase()) {}

  async execute(uid: string, sessionId: string, calculationId: string, placeId: string, inputVersion: number, signal: AbortSignal) {
    const stale = () => new ConflictError("Refresh the Smart Meetup recommendations", "stale_meetup_result");
    const prepare = () => this.results.flow.withSession(uid, sessionId, async (tx, session) => {
      const own = await this.locations.read(tx, uid, { kind: "meetup", id: sessionId }, true);
      const result = await this.results.read(tx, session, uid, { calculationId });
      if (own.effective.input_version !== inputVersion || result.inputVersion !== inputVersion || result.calculation?.id !== calculationId ||
          !result.calculation.expiresAt || !["READY", "PARTIAL"].includes(result.status)) return null;
      const place = result.recommendations.find(row => row.placeId === placeId)?.place;
      if (!place) throw new NotFoundError("Meetup recommendation");
      const point = { latitude: place.latitude, longitude: place.longitude };
      if (!validRoutingPoint(point)) return null;
      const [permission] = own.routingAuthorized ? await tx.$queryRaw<Array<{ allowed: boolean }>>`
        SELECT EXISTS (SELECT FROM meetup_participants p JOIN user_location_privacy pr ON pr.user_id=p.user_id
          WHERE p.meetup_session_id=${sessionId}::uuid AND p.user_id=${uid}
            AND pr.authorization_revision IS NOT NULL AND v2_routing_allowed(p.id)) AS allowed
      ` : [];
      const location = own.effective.location;
      return { origin: location && { latitude: location.latitude, longitude: location.longitude },
        authorized: permission?.allowed === true, point,
        expiresAt: new Date(Math.min(result.calculation.expiresAt.getTime(), own.expiresAt.getTime(),
          own.effective.override?.expires_at.getTime() ?? Infinity)) };
    }, { activeOnly: true });

    signal.throwIfAborted();
    const prepared = await prepare();
    if (!prepared) throw stale();
    const options = await this.transportation.recommend({
      ...prepared, scope: JSON.stringify([uid, sessionId, inputVersion]),
      destination: { id: placeId, point: prepared.point }, signal,
    });
    // Never return cached or in-flight results after access or inputs change.
    if (prepared.authorized && !isDeepStrictEqual(await prepare(), prepared)) throw stale();
    signal.throwIfAborted();
    return { placeId, inputVersion, options };
  }
}
