import type { Prisma } from "@prisma/client";
import { MeetupPreferencesRepository } from "../../repositories/meetups/meetup-preferences.repository.js";
import { MeetupSessionAuthorizationPolicy, MeetupSessionRepository } from "../../repositories/meetups/meetup-session.repository.js";
import { StandaloneMeetupAuthorizationPolicy, StandaloneMeetupRepository } from "../../repositories/meetups/standalone-meetup.repository.js";
import { MeetupInputVersionService, MeetupParticipantResolver } from "../../services/meetups/meetup-participant-resolver.js";
import { routingUnavailable, wireCalculationStatus, wireSessionStatus, type CalculationStatus, type MeetupCalculationCoordinator, type MeetupOptimization, type MeetupReadinessSummary, type MeetupSession, type StandaloneParticipant } from "../../types/meetups/meetup-session.js";
import { ConflictError } from "../../utils/errors.js";
import type { RoutingParticipant } from "../../types/routing/routing-provider.js";
import type { MeetupPreferences } from "../../types/meetups/meetup-preferences.js";
import { ResolveStandaloneParticipantsUseCase } from "./resolve-standalone-participants.usecase.js";
import { MeetupEventPublisher } from "../../services/meetups/meetup-event-publisher.js";
import { catalogCalculationStatus } from "../../types/meetups/meetup-result.js";

const configuredManualLimit = Number(process.env.MEETUP_MANUAL_PARTICIPANT_LIMIT);
export const manualParticipantLimit = Number.isInteger(configuredManualLimit) &&
  configuredManualLimit >= 1 && configuredManualLimit <= 30 ? configuredManualLimit : 12;

function sessionView(session: MeetupSession, uid: string, preferences: MeetupPreferences, readiness: MeetupReadinessSummary | null,
  optimization: MeetupOptimization, calculation: CalculationStatus, standalone: StandaloneParticipant[] = []) {
  return {
    id: session.id, session_type: session.session_type === "standalone" ? "STANDALONE" : "GROUP", group_id: session.group_id, outing_id: session.outing_id,
    status: wireSessionStatus[session.status], calculation_status: calculation, input_version: session.input_version,
    expires_at: session.expires_at, optimization, preferences,
    can_manage: session.status === "active" && session.created_by_user_id === uid, readiness,
    ...(session.session_type === "standalone" && {
      standalone_participants: standalone, manual_participant_limit: manualParticipantLimit,
    }),
  };
}

export class MeetupSessionWorkflow {
  constructor(
    readonly repository = new MeetupSessionRepository(),
    readonly policy = new MeetupSessionAuthorizationPolicy(),
    private readonly participants = new MeetupParticipantResolver(),
    private readonly versions = new MeetupInputVersionService(),
    private readonly coordinator: MeetupCalculationCoordinator = routingUnavailable,
    readonly standalone = new StandaloneMeetupRepository(),
    readonly standalonePolicy = new StandaloneMeetupAuthorizationPolicy(),
    private readonly standaloneResolver = new ResolveStandaloneParticipantsUseCase(standalone),
    readonly preferences = new MeetupPreferencesRepository(),
    private readonly events = new MeetupEventPublisher(),
  ) {}

  async resolve(tx: Prisma.TransactionClient, session: MeetupSession, uid: string, currentPreferences?: MeetupPreferences,
    captureRoutingParticipants?: (participants: RoutingParticipant[]) => void) {
    const preferences = currentPreferences ?? await this.preferences.get(tx, session);
    const optimization = await this.preferences.optimization(tx, session.id);
    if (session.status !== "active") return sessionView(session, uid, preferences, null, optimization, "STALE");
    const standalone = session.session_type === "standalone"
      ? await this.standaloneResolver.execute(tx, session) : null;
    const { readiness, inputs, routingParticipants } = standalone ?? await this.participants.resolve(tx, session, uid);
    if (captureRoutingParticipants) {
      const canRoute = routingParticipants.some(person => person.routingAuthorized);
      const allowed = canRoute ? await tx.$queryRaw<Array<{ id: string }>>`
        SELECT coalesce(p.user_id,p.id::text) AS id
        FROM meetup_participants p LEFT JOIN user_location_privacy pr ON pr.user_id=p.user_id
        WHERE p.meetup_session_id=${session.id}::uuid AND v2_routing_allowed(p.id)
          AND (p.user_id IS NULL OR pr.authorization_revision IS NOT NULL)
      ` : [];
      const authorized = new Set(allowed.map(person => person.id));
      captureRoutingParticipants(routingParticipants.map(person => (
        person.routingAuthorized && !authorized.has(person.id) ? { ...person, routingAuthorized: false } : person
      )));
    }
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
    return sessionView(session, uid, preferences, readiness, optimization, calculation, standalone?.participants);
  }

  async withSession<T>(uid: string, id: string, run: (tx: Prisma.TransactionClient, session: MeetupSession) => Promise<T>,
    options: { standaloneOnly?: boolean; activeOnly?: boolean; managerOnly?: boolean } = {}) {
    const outcome = await this.repository.transaction(async tx => {
      let session = await this.repository.get(tx, id);
      if (options.standaloneOnly || session.session_type === "standalone") {
        this.standalonePolicy.requireOwner(session, uid);
      }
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

  async close(tx: Prisma.TransactionClient, session: MeetupSession, status: "cancelled" | "expired") {
    const standalone = session.session_type === "standalone";
    const closed = await tx.meetup_sessions.update({ where: { id: session.id },
      data: { status, input_fingerprint: null },
    });
    await tx.starting_location_overrides.deleteMany({ where: { meetup_session_id: session.id } });
    if (standalone) await this.standalone.clear(tx, session.id);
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
