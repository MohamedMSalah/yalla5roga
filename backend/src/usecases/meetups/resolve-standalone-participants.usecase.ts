
import type { Prisma } from "@prisma/client";
import { StandaloneMeetupRepository } from "../../repositories/meetups/standalone-meetup.repository.js";
import { projectPrivacy } from "../../repositories/users/location-privacy.repository.js";
import { summarizeMeetupReadiness, syncRegisteredMeetupParticipant } from "../../services/meetups/meetup-participant-resolver.js";
import { ContextStartingLocationResolver } from "../../services/users/context-starting-location-resolver.js";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import type { MeetupSession, StandaloneParticipant } from "../../types/meetups/meetup-session.js";

export class ResolveStandaloneParticipantsUseCase {
  constructor(
    private readonly repository = new StandaloneMeetupRepository(),
    private readonly locations = new ContextStartingLocationResolver(),
  ) {}

  async execute(tx: Prisma.TransactionClient, session: MeetupSession, synchronize = true) {
    const uid = session.created_by_user_id;
    const owner = await tx.users.findUniqueOrThrow({ where: { id: uid },
      select: { default_transport_mode: true, user_location_privacy_via_user_id: true },
    });
    const locations = await this.locations.resolveMany(tx, { kind: "meetup", id: session.id }, [{
      userId: uid, privacy: projectPrivacy(owner.user_location_privacy_via_user_id), excluded: false, accountMode: owner.default_transport_mode,
    }], new Date());
    const location = locations.get(uid)!;
    const point = location.location?.point;
    if (synchronize) await syncRegisteredMeetupParticipant(tx, session.id, uid, Boolean(point), location.transportation.mode);
    const participants: StandaloneParticipant[] = [{
      id: session.id, participant_type: "OWNER", display_name: null,
      approximate_area: location.location?.district ?? null,
      latitude: point?.latitude ?? null, longitude: point?.longitude ?? null,
      transportation_mode: location.transportation.mode,
    }, ...(await this.repository.list(tx, session.id)).map(participant => ({
      ...participant, participant_type: "MANUAL" as const,
    }))];
    const readiness = summarizeMeetupReadiness(participants.map(participant => ({
      display_name: participant.display_name ?? (participant.participant_type === "OWNER" ? "You" : "Guest"),
      is_self: participant.participant_type === "OWNER",
      status: participant.latitude === null ? "SETUP_REQUIRED" : "READY",
      district: participant.approximate_area,
    })));
    const routingParticipants: RoutingParticipant[] = participants.map(participant => ({
      id: participant.participant_type === "OWNER" ? uid : participant.id,
      scope: participant.participant_type === "OWNER" ? uid : session.id,
      origin: participant.latitude === null || participant.longitude === null ? null :
        { latitude: participant.latitude, longitude: participant.longitude },
      profile: participant.transportation_mode ? { mode: participant.transportation_mode } : null,
      routingAuthorized: location.routingAuthorized,
    }));
    return { participants, readiness, routingParticipants, inputs: [location.dependency, participants] };
  }
}
