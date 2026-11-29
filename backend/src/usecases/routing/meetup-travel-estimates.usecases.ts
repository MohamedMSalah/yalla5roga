import { GetMeetupResultsUseCase } from "../meetups/meetup-result.usecases.js";
import { MeetupSessionWorkflow } from "../meetups/meetup-session.usecases.js";
import { getTravelMatrixService } from "../../services/routing/valhalla-route-preview.service.js";
import { isRoutePoint } from "../../types/routing/route-preview.js";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import { ConflictError } from "../../utils/errors.js";

export class GetMyMeetupTravelEstimatesUseCase {
  constructor(private readonly results = new GetMeetupResultsUseCase(new MeetupSessionWorkflow()),
    private readonly matrix = getTravelMatrixService) {}

  private async prepare(uid: string, sessionId: string, calculationId: string, inputVersion: number) {
    return this.results.flow.withSession(uid, sessionId, async (tx, session) => {
      let participants: RoutingParticipant[] = [];
      const result = await this.results.read(tx, session, uid, {
        calculationId,
        captureRoutingParticipants: rows => { participants = rows; },
      });
      const { calculation, recommendations, status } = result;
      if (result.inputVersion !== inputVersion || calculation?.id !== calculationId ||
          !calculation.expiresAt || calculation.expiresAt <= new Date() ||
          (status !== "READY" && status !== "PARTIAL")) return null;
      const own = participants.find(participant => participant.id === uid);
      if (!own) return null;
      const destinations = recommendations.map(({ placeId, place }) => {
        const point = { latitude: place.latitude, longitude: place.longitude, name: null, name_ar: null };
        return { id: placeId, point: isRoutePoint(point) ? { latitude: point.latitude, longitude: point.longitude } : null };
      });
      return { own, participants, destinations, expiresAt: calculation.expiresAt };
    }, { activeOnly: true });
  }

  async execute(uid: string, sessionId: string, calculationId: string, inputVersion: number, signal?: AbortSignal) {
    const stale = () => new ConflictError("Refresh the Smart Meetup recommendations", "stale_meetup_result");
    const prepared = await this.prepare(uid, sessionId, calculationId, inputVersion);
    if (!prepared) throw stale();
    signal?.throwIfAborted();
    // A caller who cannot request their own estimate does not initiate routing for other participants.
    const matrix = this.matrix();
    const cohort = matrix.canEstimate(prepared.own) ? prepared.participants : [prepared.own];
    const estimates = await matrix.estimate(cohort, prepared.destinations, signal);
    const current = await this.prepare(uid, sessionId, calculationId, inputVersion);
    if (!current || JSON.stringify(current.destinations) !== JSON.stringify(prepared.destinations)) throw stale();
    signal?.throwIfAborted();
    return {
      calculation_id: calculationId, input_version: inputVersion, expires_at: current.expiresAt.toISOString(),
      estimates: estimates.filter(estimate => estimate.participant_id === uid),
    };
  }
}
