import type { Prisma } from "@prisma/client";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import { MeetupPreferencesRepository } from "../../repositories/meetups/meetup-preferences.repository.js";
import { MeetupSessionAuthorizationPolicy, MeetupSessionRepository } from "../../repositories/meetups/meetup-session.repository.js";
import { MeetupInputVersionService, MeetupParticipantResolver } from "../../services/meetups/meetup-participant-resolver.js";
import { awaitingCalculation, wireCalculationStatus, wireSessionStatus, type CalculationStatus, type MeetupLocationParticipant, type MeetupCalculationCoordinator, type MeetupOptimization, type MeetupReadinessSummary, type MeetupSession } from "../../types/meetups/meetup-session.js";
import { ConflictError, NotFoundError } from "../../utils/errors.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";
import { catalogCalculationStatus } from "../../types/meetups/meetup-result.js";

function sessionView(session: MeetupSession, uid: string, preferences: MeetupPreferences, readiness: MeetupReadinessSummary | null,
  optimization: MeetupOptimization, calculation: CalculationStatus) {
  return {
    id: session.id, session_type: "GROUP", group_id: session.group_id, outing_id: session.outing_id,
    status: wireSessionStatus[session.status], calculation_status: calculation, input_version: session.input_version,
    expires_at: session.expires_at, optimization, preferences,
    can_manage: session.status === "active" && session.created_by_user_id === uid, readiness,
  };
}

export class MeetupSessionWorkflow {
  constructor(
    readonly repository = new MeetupSessionRepository(),
    readonly policy = new MeetupSessionAuthorizationPolicy(),
    private readonly participants = new MeetupParticipantResolver(),
    private readonly versions = new MeetupInputVersionService(),
    private readonly coordinator: MeetupCalculationCoordinator = awaitingCalculation,
    readonly preferences = new MeetupPreferencesRepository(),
    private readonly events = new MeetupEventPublisher(),
  ) {}

  async resolve(tx: Prisma.TransactionClient, session: MeetupSession, uid: string, currentPreferences?: MeetupPreferences,
    captureLocationParticipants?: (participants: MeetupLocationParticipant[]) => void) {
    const preferences = currentPreferences ?? await this.preferences.get(tx, session);
    const optimization = await this.preferences.optimization(tx, session.id);
    if (session.status !== "active") return sessionView(session, uid, preferences, null, optimization, "STALE");
    const { readiness, inputs, locationParticipants } = await this.participants.resolve(tx, session, uid);
    captureLocationParticipants?.(locationParticipants);
    const digest = this.versions.digest(session.id, preferences, inputs);
    session = await this.repository.get(tx, session.id);
    const changed = digest !== session.input_fingerprint;
    const version = session.input_version + Number(changed && session.input_fingerprint !== null);
    const { intended, usable } = readiness;
    if (changed) {
      session = await tx.meetup_sessions.update({ where: { id: session.id },
        data: { input_fingerprint: digest, input_version: version } });
      await this.events.enqueue(tx, { sessionId: session.id, inputVersion: version, changeType: "READINESS_CHANGED" });
    }
    const latest = await tx.meetup_calculations.findFirst({
      where: { meetup_session_id: session.id, input_version: version, expires_at: { gt: new Date() },
        meetup_discovery_batches_via_calculation_id: { none: {} } },
      orderBy: { attempt: "desc" },
    });
    const calculation = latest ? catalogCalculationStatus(latest) : wireCalculationStatus[
      await this.coordinator.prepare(tx, session.id, version, { intended, usable }, preferences)
    ];
    return sessionView(session, uid, preferences, readiness, optimization, calculation);
  }

  async withSession<T>(uid: string, id: string, run: (tx: Prisma.TransactionClient, session: MeetupSession) => Promise<T>,
    options: { activeOnly?: boolean; managerOnly?: boolean } = {}) {
    const outcome = await this.repository.transaction(async tx => {
      let session = await this.repository.get(tx, id);
      // Smart Meetup is group-only. Historical private sessions remain stored but
      // are not reachable through the application API.
      if (!session.group_id || session.session_type !== "group") throw new NotFoundError("Group Smart Meetup");
      await this.policy.requireAccess(tx, session, uid);
      if (options.managerOnly) this.policy.requireManager(session, uid);
      if (session.status === "active" && session.expires_at <= new Date()) {
        session = await this.close(tx, session, "expired");
      }
      if (session.status === "active" && session.outing_id && await this.repository.closedOuting(tx, session.outing_id)) {
        session = await this.close(tx, session, "cancelled");
      }
      if (options.activeOnly && session.status !== "active") return { closed: true } as const;
      return { closed: false, result: await run(tx, session) } as const;
    });
    if (outcome.closed) throw new ConflictError("Meetup is closed");
    return outcome.result;
  }

  // Re-resolve immediately before routing. Never send a stale origin or treat
  // authorization for geographic ranking as consent for the private router.
  routingParticipants(uid: string, sessionId: string, version: number, fingerprint: string | null) {
    return this.withSession(uid, sessionId, async (tx, session): Promise<RoutingParticipant[]> => {
      if (!fingerprint || version !== session.input_version || fingerprint !== session.input_fingerprint) return [];
      const { inputs, locationParticipants } = await this.participants.resolve(tx, session, uid);
      const preferences = await this.preferences.get(tx, session);
      if (this.versions.digest(session.id, preferences, inputs) !== fingerprint) return [];
      const permitted = await tx.$queryRaw<{ user_id: string; authorization_revision: string }[]>`
        SELECT p.user_id, pr.authorization_revision FROM meetup_participants p
        JOIN user_location_privacy pr ON pr.user_id=p.user_id
        WHERE p.meetup_session_id=${session.id}::uuid AND v2_routing_allowed(p.id)`;
      const revisions = new Map(permitted.map(row => [row.user_id, row.authorization_revision]));
      return locationParticipants.flatMap(({ id, routingMode, origin, locationAuthorized }) => {
        const revision = revisions.get(id);
        if (!revision || !locationAuthorized || !routingMode || !origin) return [];
        return [{ id, origin, profile: { mode: routingMode }, routingAuthorized: true,
          scope: JSON.stringify([id, sessionId, version, revision]) }];
      });
    }, { activeOnly: true });
  }

  async close(tx: Prisma.TransactionClient, session: MeetupSession, status: "cancelled" | "expired") {
    const closed = await tx.meetup_sessions.update({ where: { id: session.id },
      data: { status, input_fingerprint: null },
    });
    await tx.starting_location_overrides.deleteMany({ where: { meetup_session_id: session.id } });
    await this.events.enqueue(tx, { sessionId: session.id, inputVersion: closed.input_version,
      changeType: status === "expired" ? "SESSION_EXPIRED" : "SESSION_UPDATED" });
    return closed;
  }
}

export class InitializeGroupMeetupUseCase {
  constructor(private readonly flow: MeetupSessionWorkflow) {}
  execute(uid: string, groupId: string, outingId: string | null) {
    return this.flow.repository.transaction(async tx => {
      await this.flow.policy.requireMember(tx, groupId, uid);
      const session = await this.flow.repository.initialize(tx, groupId, outingId, uid);
      return this.flow.resolve(tx, session, uid);
    });
  }
}

export class GetMeetupSessionUseCase {
  constructor(private readonly flow: MeetupSessionWorkflow) {}
  execute(uid: string, id: string) {
    return this.flow.withSession(uid, id, (tx, session) => this.flow.resolve(tx, session, uid));
  }
}

export class GetMeetupReadinessUseCase {
  constructor(private readonly get: GetMeetupSessionUseCase) {}
  async execute(uid: string, id: string) {
    const { readiness } = await this.get.execute(uid, id);
    if (!readiness) throw new ConflictError("Meetup is closed");
    return readiness;
  }
}

export class CancelMeetupSessionUseCase {
  constructor(private readonly flow: MeetupSessionWorkflow) {}
  execute(uid: string, id: string) {
    return this.flow.withSession(uid, id, async (tx, session) => {
      if (session.status === "active") {
        session = await this.flow.close(tx, session, "cancelled");
      }
      return this.flow.resolve(tx, session, uid);
    }, { managerOnly: true });
  }
}
