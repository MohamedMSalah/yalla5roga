
import { createHash } from "node:crypto";
import type { Prisma, transportation_mode } from "@prisma/client";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import type { MeetupReadinessSummary, MeetupSession, ParticipantReadiness } from "../../types/meetups/meetup-session.js";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import { canRequestLocation } from "./location-request-authorization.policy.js";
import { isDeletedAccount } from "../users/account-deletion-access.js";
import { ContextStartingLocationResolver } from "../users/context-starting-location-resolver.js";
import { projectPrivacy } from "../../repositories/users/location-privacy.repository.js";

export async function syncRegisteredMeetupParticipant(tx: Prisma.TransactionClient, sessionId: string,
  uid: string, hasLocation: boolean, mode: transportation_mode | null) {
  const where = { meetup_session_id_user_id: { meetup_session_id: sessionId, user_id: uid } };
  const row = await tx.meetup_participants.findUnique({ where });
  const data = {
    participation_status: "accepted", location_status: hasLocation ? "available" : "consent_required",
    transport_mode: mode,
  } satisfies Prisma.meetup_participantsUncheckedUpdateInput;
  if (!row) await tx.meetup_participants.create({
    data: { ...data, meetup_session_id: sessionId, participant_type: "registered_user", user_id: uid },
  });
  else if (row.participation_status !== data.participation_status || row.location_status !== data.location_status ||
    row.transport_mode !== mode) await tx.meetup_participants.update({ where, data });
}

export function summarizeMeetupReadiness(participants: ParticipantReadiness[]): MeetupReadinessSummary {
  const intended = participants.length;
  const usable = participants.filter(member => member.status === "READY").length;
  return { intended, usable, requiring_setup: intended - usable,
    status: usable === 0 ? "INSUFFICIENT_DATA" : usable === intended ? "READY" : "PARTIAL", participants };
}

export class MeetupInputVersionService {
  digest(sessionId: string, preferences: MeetupPreferences, inputs: unknown[]) {
    return createHash("sha256").update(JSON.stringify([sessionId, preferences, inputs])).digest("hex");
  }
}

export class MeetupParticipantResolver {
  constructor(private readonly locations = new ContextStartingLocationResolver()) {}

  async resolve(tx: Prisma.TransactionClient, session: MeetupSession, requester: string, requesterOnly = false) {
    const groupId = session.group_id!;
    const members = await tx.group_members.findMany({
      where: { group_id: groupId, ...(requesterOnly && { user_id: requester }), users_ref: { status: "active" } }, orderBy: { user_id: "asc" },
      select: { user_id: true, joined_at: true, users_ref: { select: {
        name: true, default_transport_mode: true, user_location_privacy_via_user_id: true,
        group_members_via_user_id: { where: { group_id: groupId }, select: {
          group_location_privacy_overrides_via_group_id_user_id: { select: { visibility_override: true, routing_usage_override: true } },
        } },
      } } },
    });
    const eligible = session.outing_id === null ? members : await this.outingMembers(tx, session.outing_id, members);
    const locations = await this.locations.resolveMany(tx, { kind: "meetup", id: session.id },
      eligible.map(({ user_id, users_ref: user }) => {
        const privacy = projectPrivacy(user.user_location_privacy_via_user_id);
        const group = user.group_members_via_user_id[0]?.group_location_privacy_overrides_via_group_id_user_id[0];
        const groupPrivacy = privacy && group?.visibility_override === "hidden" ? { ...privacy, location_visibility: "HIDDEN" } as const : privacy;
        return { userId: user_id, privacy: groupPrivacy, excluded: group?.routing_usage_override === false,
          accountMode: user.default_transport_mode };
      }), new Date(),
    );
    const inputs = [];
    const routingParticipants: RoutingParticipant[] = [];
    const participants: ParticipantReadiness[] = [];
    for (const { users_ref: users, user_id, joined_at } of eligible) {
      const location = locations.get(user_id)!;
      inputs.push([user_id, joined_at, location.dependency]);
      const mode = location.transportation.mode;
      if (!requesterOnly) await syncRegisteredMeetupParticipant(tx, session.id, user_id, Boolean(location.location), mode);
      routingParticipants.push({ id: user_id, scope: user_id, origin: location.location?.point ?? null,
        profile: mode ? { mode } : null, routingAuthorized: location.routingAuthorized });
      participants.push({
        display_name: users.name.replace(/[\p{Cc}\u202a-\u202e\u2066-\u2069]/gu, "").trim() || "Member",
        is_self: user_id === requester,
        status: location.location ? "READY" : "SETUP_REQUIRED", district: location.district,
        ...(user_id !== requester && !isDeletedAccount(user_id) && canRequestLocation(location.status) && { request_target_user_id: user_id }),
      });
    }
    return { inputs, routingParticipants, readiness: summarizeMeetupReadiness(participants) };
  }

  private async outingMembers<T extends { user_id: string }>(tx: Prisma.TransactionClient, outingId: string, members: T[]): Promise<T[]> {
    const rows = await tx.$queryRaw<Array<{ user_id: string }>>`
      SELECT user_id FROM outing_participants WHERE outing_id=${outingId}::uuid
        AND v2_can_participate(outing_id,user_id)
    `;
    const ids = new Set(rows.map(row => row.user_id));
    return members.filter(member => ids.has(member.user_id));
  }
}
