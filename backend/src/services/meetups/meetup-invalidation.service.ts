import type { Prisma } from "@prisma/client";
import { meetupOptimizationPolicyVersion, type MeetupCalculation } from "../../types/meetups/meetup-result.js";

export class MeetupInvalidationService {
  isCurrent(calculation: MeetupCalculation, session: {
    id: string; status: string; input_version: number; expires_at: Date;
  }, fingerprint: string | null, now = new Date()) {
    const completed = ["ready", "partial", "no_matching_venues"].includes(calculation.status);
    return calculation.meetup_session_id === session.id && ["active", "ACTIVE"].includes(session.status) &&
      session.expires_at > now && calculation.status !== "stale" &&
      calculation.input_version === session.input_version && calculation.input_fingerprint === fingerprint &&
      calculation.optimization_policy_version === meetupOptimizationPolicyVersion &&
      calculation.expires_at !== null && calculation.expires_at > now &&
      (!completed || calculation.completed_at !== null);
  }

  async invalidate(tx: Prisma.TransactionClient, calculation: MeetupCalculation) {
    if (calculation.status === "stale") return;
    await tx.$executeRaw`
      UPDATE meetup_calculations SET status='stale', shared_area=NULL WHERE id=${calculation.id}::uuid
    `;
  }
}
