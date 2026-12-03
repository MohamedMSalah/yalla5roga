import type { Prisma, transportation_mode } from "@prisma/client";
import type { MeetupSession } from "../../types/meetups/meetup-session.js";
import { NotFoundError } from "../../utils/errors.js";

export type ManualParticipantInput = {
  latitude: number;
  longitude: number;
  display_name?: string | null;
  approximate_area?: string | null;
  transportation_mode?: transportation_mode | null;
};

export class StandaloneMeetupAuthorizationPolicy {
  requireOwner(session: MeetupSession, uid: string) {
    if (session.session_type !== "standalone" || session.group_id !== null ||
        session.outing_id !== null || session.created_by_user_id !== uid) {
      throw new NotFoundError("Quick Meetup");
    }
  }
}

export class StandaloneMeetupRepository {
  async list(tx: Prisma.TransactionClient, sessionId: string) {
    const rows = await tx.meetup_participants.findMany({
      where: { meetup_session_id: sessionId, participant_type: "manual", participation_status: "accepted" },
      orderBy: [{ created_at: "asc" }, { id: "asc" }],
      select: { id: true, display_name: true, manual_latitude: true, manual_longitude: true, transport_mode: true,
        location_status: true, location_expires_at: true },
    });
    const now = new Date();
    return rows.map(row => {
      const usable = row.location_status === "available" && row.location_expires_at !== null && row.location_expires_at > now;
      return { id: row.id, display_name: row.display_name, approximate_area: null,
        latitude: usable ? row.manual_latitude : null, longitude: usable ? row.manual_longitude : null,
        transportation_mode: row.transport_mode };
    });
  }

  count(tx: Prisma.TransactionClient, sessionId: string) {
    return tx.meetup_participants.count({ where: { meetup_session_id: sessionId, participant_type: "manual", participation_status: "accepted" } });
  }

  async add(tx: Prisma.TransactionClient, sessionId: string, input: ManualParticipantInput) {
    const session = await tx.meetup_sessions.findUniqueOrThrow({ where: { id: sessionId }, select: { expires_at: true } });
    await tx.meetup_participants.create({ data: { meetup_session_id: sessionId,
      participant_type: "manual", participation_status: "accepted", location_status: "available",
      display_name: input.display_name, manual_latitude: input.latitude, manual_longitude: input.longitude,
      transport_mode: input.transportation_mode, location_expires_at: session.expires_at,
    } });
  }

  async update(tx: Prisma.TransactionClient, sessionId: string, id: string, input: Partial<ManualParticipantInput>) {
    const { count } = await tx.meetup_participants.updateMany({
      where: { id, meetup_session_id: sessionId, participant_type: "manual", participation_status: "accepted" },
      data: { display_name: input.display_name, manual_latitude: input.latitude,
        manual_longitude: input.longitude, transport_mode: input.transportation_mode },
    });
    if (!count) throw new NotFoundError("Manual participant");
  }

  async remove(tx: Prisma.TransactionClient, sessionId: string, id: string) {
    const { count } = await tx.meetup_participants.updateMany({
      where: { id, meetup_session_id: sessionId, participant_type: "manual", participation_status: "accepted" },
      data: { participation_status: "removed", location_status: "unavailable", manual_latitude: null, manual_longitude: null },
    });
    if (!count) throw new NotFoundError("Manual participant");
  }

  async clear(tx: Prisma.TransactionClient, sessionId: string) {
    await tx.meetup_participants.updateMany({
      where: { meetup_session_id: sessionId, participant_type: "manual", participation_status: "accepted" },
      data: { participation_status: "removed", location_status: "expired", manual_latitude: null, manual_longitude: null },
    });
  }
}
