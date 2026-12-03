import { prisma } from "../../config/database.js";
import { isDeletedAccount } from "../users/account-deletion-access.js";

type SubscriptionState = {
  input_version: number;
  status: "ACTIVE" | "COMPLETED" | "CANCELLED" | "EXPIRED";
  active: boolean;
  audience: string[];
  attempt: number | null;
  calculation_status: string | null;
  private_attempt: boolean;
};

export class MeetupSubscriptionAuthorizationPolicy {
  async current(sessionId: string, eventAttempt?: number): Promise<SubscriptionState | undefined> {
    // Take one database snapshot of access and version. This mirrors the REST scope
    // and keeps location consent separate from the right to see group readiness.
    const [state] = await prisma.$queryRaw<SubscriptionState[]>`
      SELECT s.input_version, upper(s.status::text) AS status,
        s.status = 'active' AND s.expires_at > statement_timestamp() AS active,
        CASE
          WHEN s.session_type = 'standalone' AND s.group_id IS NULL AND s.outing_id IS NULL
            THEN ARRAY(SELECT s.created_by_user_id WHERE v2_session_access(s.id,s.created_by_user_id))
          WHEN s.session_type = 'group' AND s.group_id IS NOT NULL AND
            (s.outing_id IS NULL OR EXISTS (SELECT 1 FROM outings o WHERE o.id = s.outing_id AND o.group_id = s.group_id))
            THEN ARRAY(SELECT m.user_id FROM group_members m WHERE m.group_id = s.group_id AND v2_session_access(s.id,m.user_id))
          ELSE ARRAY[]::varchar[]
        END AS audience,
        latest.attempt, upper(latest.status::text) AS calculation_status,
        EXISTS (
          SELECT 1 FROM meetup_calculations c
          JOIN meetup_discovery_batches b ON b.calculation_id = c.id
          WHERE c.meetup_session_id = s.id AND c.input_version = s.input_version
            AND c.attempt = ${eventAttempt ?? null}::integer
        ) AS private_attempt
      FROM meetup_sessions s
      LEFT JOIN LATERAL (
        SELECT c.attempt, c.status FROM meetup_calculations c
        WHERE c.meetup_session_id = s.id AND c.input_version = s.input_version
          AND NOT EXISTS (SELECT 1 FROM meetup_discovery_batches b WHERE b.calculation_id = c.id)
        ORDER BY c.attempt DESC LIMIT 1
      ) latest ON true
      WHERE s.id = ${sessionId}::uuid
    `;
    return state;
  }

  permits(state: SubscriptionState | undefined, uid: unknown): state is SubscriptionState {
    return typeof uid === "string" && !isDeletedAccount(uid) && (state?.audience.includes(uid) ?? false);
  }
}
