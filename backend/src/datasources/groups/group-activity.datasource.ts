import type { Prisma } from "@prisma/client";
import type { GroupActivity } from "../../types/groups/group.types.js";

export const emptyGroupActivity: GroupActivity = {
  unread_messages_count: 0,
  unseen_outings_count: 0,
  unseen_voting_sessions_count: 0,
  activity_items: [],
};

/** One query per batch. Drive all three aggregates from current memberships. */
export async function readGroupActivity(
  db: Prisma.TransactionClient, userId: string, groupIds: string[],
): Promise<Map<string, GroupActivity>> {
  if (!groupIds.length) return new Map();
  const rows = await db.$queryRaw<Array<GroupActivity & { group_id: string }>>`
    WITH eligible AS (
      SELECT o.*, gm.joined_at, p.accepted_at, p.outing_seen_at,
             COALESCE(o.ends_at, o.scheduled_at + interval '6 hours') AS activity_end
      FROM group_members gm
      JOIN users u ON u.id = gm.user_id AND u.status = 'active'
      JOIN outings o ON o.group_id = gm.group_id
      JOIN outing_participants p ON p.outing_id = o.id AND p.user_id = gm.user_id
      WHERE gm.user_id = ${userId} AND gm.group_id = ANY(${groupIds}::uuid[])
        AND p.status = 'accepted'
    ), activity AS (
      SELECT o.group_id, o.id AS outing_id, o.title AS outing_title, messages.unread_messages_count,
             messages.latest_unread_message_id,
             (o.created_by <> ${userId} AND o.created_at > o.joined_at
               AND (o.outing_seen_at IS NULL OR o.outing_seen_at < o.joined_at)
               AND o.status IN ('draft','voting','confirmed')
               AND (o.activity_end IS NULL OR o.activity_end > statement_timestamp())) AS unseen_outing,
             o.activity_end AS outing_expires_at,
             CASE WHEN o.created_by <> ${userId} AND o.status = 'voting' AND r.status = 'active'
               AND r.created_at > o.joined_at AND r.starts_at <= statement_timestamp()
               AND r.ends_at > statement_timestamp()
               AND (o.activity_end IS NULL OR o.activity_end > statement_timestamp())
               AND (v.seen_at IS NULL OR v.seen_at < o.joined_at)
               THEN r.round_number END AS unseen_voting_round,
             LEAST(r.ends_at, o.activity_end) AS voting_expires_at
      FROM eligible o
      LEFT JOIN chat_reads c ON c.outing_id = o.id AND c.user_id = ${userId}
      LEFT JOIN outing_voting_rounds r ON r.outing_id = o.id AND r.round_number = o.current_round_number
      LEFT JOIN outing_voting_views v ON v.outing_id = r.outing_id AND v.round_number = r.round_number
        AND v.user_id = ${userId}
      CROSS JOIN LATERAL (
        SELECT count(*)::int AS unread_messages_count,
               max(m.sent_at) AS latest_unread_at
        FROM chat_messages m
        WHERE o.status IN ('draft','voting','confirmed')
          AND (o.activity_end IS NULL OR o.activity_end > statement_timestamp())
          AND m.outing_id = o.id AND m.deleted_at IS NULL AND m.sender_id <> ${userId}
          AND m.sent_at > GREATEST(o.joined_at, o.accepted_at)
          AND (m.sent_at, m.id) > (
            COALESCE(c.last_read_at, '-infinity'::timestamptz),
            COALESCE(c.last_read_message_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)
          )
      ) tally
      CROSS JOIN LATERAL (
        SELECT tally.unread_messages_count, (
          SELECT id FROM chat_messages m
          WHERE m.outing_id = o.id AND m.sent_at = tally.latest_unread_at
            AND m.deleted_at IS NULL AND m.sender_id <> ${userId}
          ORDER BY m.id DESC LIMIT 1
        ) AS latest_unread_message_id
      ) messages
    )
    SELECT group_id,
           sum(unread_messages_count)::int AS unread_messages_count,
           count(*) FILTER (WHERE unseen_outing)::int AS unseen_outings_count,
           count(unseen_voting_round)::int AS unseen_voting_sessions_count,
           jsonb_agg(to_jsonb(activity) - 'group_id' ORDER BY outing_id) AS activity_items
    FROM activity
    WHERE unread_messages_count > 0 OR unseen_outing OR unseen_voting_round IS NOT NULL
    GROUP BY group_id
  `;
  return new Map(rows.map(({ group_id, ...activity }) => [group_id, activity]));
}
