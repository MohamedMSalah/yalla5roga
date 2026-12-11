import type { Prisma } from "@prisma/client";
import { meetupOptimizationPolicyVersion } from "../../types/meetups/meetup-result.js";
import type { MeetupReadinessSummary } from "../../types/meetups/meetup-session.js";
import type { SharedAreaGeometry } from "./meetup-spatial.repository.js";

export class MeetupCalculationRepository {
  async isAvailable(tx: Prisma.TransactionClient, id: string) {
    const [result] = await tx.$queryRaw<Array<{ available: boolean }>>`
      SELECT EXISTS(SELECT FROM current_meetup_calculations WHERE id=${id}::uuid) AS available
    `;
    return result?.available === true;
  }

  async sharedGeometry(tx: Prisma.TransactionClient, id: string) {
    const [row] = await tx.$queryRaw<Array<{ geometry: SharedAreaGeometry | null }>>`
      SELECT ST_AsGeoJSON(shared_area,17,0)::jsonb AS geometry
      FROM meetup_calculations WHERE id=${id}::uuid AND status NOT IN ('stale','failed')
        AND expires_at>statement_timestamp()
    `;
    return row?.geometry ?? null;
  }

  async saveSharedGeometry(tx: Prisma.TransactionClient, id: string, geometry: SharedAreaGeometry) {
    await tx.$executeRaw`
      UPDATE meetup_calculations SET shared_area=ST_Multi(ST_GeomFromGeoJSON(${JSON.stringify(geometry)}))
      WHERE id=${id}::uuid AND status='calculating'
    `;
  }
  latest(tx: Prisma.TransactionClient, meetupSessionId: string) {
    return tx.meetup_calculations.findFirst({
      where: { meetup_session_id: meetupSessionId, meetup_discovery_batches_via_calculation_id: { none: {} } },
      orderBy: [{ input_version: "desc" }, { attempt: "desc" }],
    });
  }

  get(tx: Prisma.TransactionClient, meetupSessionId: string, id: string) {
    return tx.meetup_calculations.findFirst({ where: { id, meetup_session_id: meetupSessionId },
      include: { meetup_discovery_batches_via_calculation_id: {
        include: { meetup_discovery_searches_ref: true }, take: 1,
      } } });
  }

  getAttempt(tx: Prisma.TransactionClient, sessionId: string, inputVersion: number, attempt: number) {
    return tx.meetup_calculations.findFirst({
      where: { meetup_session_id: sessionId, input_version: inputVersion, attempt: { gte: attempt },
        meetup_discovery_batches_via_calculation_id: { none: {} } },
      orderBy: { attempt: "asc" },
    });
  }

  async nextAttempt(tx: Prisma.TransactionClient, sessionId: string, inputVersion: number) {
    const latest = await tx.meetup_calculations.findFirst({
      where: { meetup_session_id: sessionId, input_version: inputVersion },
      orderBy: { attempt: "desc" }, select: { attempt: true },
    });
    return (latest?.attempt ?? 0) + 1;
  }

  create(tx: Prisma.TransactionClient, sessionId: string, inputVersion: number, fingerprint: string,
    attempt: number, readiness: Omit<MeetupReadinessSummary, "participants">, expiresAt: Date, id?: string) {
    return tx.meetup_calculations.create({ data: {
      meetup_session_id: sessionId, input_version: inputVersion, input_fingerprint: fingerprint, attempt,
      status: "calculating", started_at: new Date(),
      optimization_policy_version: meetupOptimizationPolicyVersion,
      intended_participant_count: readiness.intended, included_participant_count: readiness.usable,
      unavailable_participant_count: readiness.requiring_setup,
      expires_at: expiresAt, id,
    } });
  }
}
