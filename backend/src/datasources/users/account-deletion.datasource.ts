import { createHash } from "node:crypto";
import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { accountDeletionKey } from "../../services/users/account-deletion-access.js";
import { ForbiddenError, NotFoundError } from "../../utils/errors.js";

type DeletionProof = { phone: string } | { passwordHash: string };

export async function recordAccountDeletion(uid: string, proof: DeletionProof) {
  for (let attempt = 0; ; attempt++) {
    try {
      return await recordDeletionTransaction(uid, proof);
    } catch (error) {
      if (attempt >= 2 || !(error instanceof Prisma.PrismaClientKnownRequestError) ||
        !(error.code === "P2034" || error.code === "P2002" || error.code === "P2010" && error.meta?.code === "40P01")) throw error;
    }
  }
}

async function unlinkOwnedMedia(tx: Prisma.TransactionClient, uid: string, accountKey: string, now: Date) {
  await tx.$queryRaw`SELECT id FROM media_assets WHERE owner_user_id=${uid} ORDER BY id FOR UPDATE`;
  const assets = await tx.media_assets.findMany({
    where: { owner_user_id: uid },
    include: { _count: { select: { place_images_via_media_asset_id: true, brand_assets_via_media_asset_id: true } } },
  });
  const purge = assets.filter(asset =>
    asset._count.place_images_via_media_asset_id === 0 && asset._count.brand_assets_via_media_asset_id === 0);
  const purgeIds = purge.map(asset => asset.id);
  await tx.media_assets.updateMany({
    where: { owner_user_id: uid, id: { notIn: purgeIds } }, data: { owner_user_id: null },
  });
  if (!purgeIds.length) return;
  await tx.account_deletion_media.createMany({
    data: purge.flatMap(asset => asset.bucket && asset.object_key ? [{
      account_key: accountKey, bucket: asset.bucket, object_key: asset.object_key, status: "pending",
      purge_after: new Date(Math.max(asset.upload_expires_at?.getTime() ?? 0, now.getTime() + 900_000)),
    }] : []),
  });
  await tx.users.updateMany({ where: { profile_media_id: { in: purgeIds } }, data: { profile_media_id: null } });
  await tx.groups.updateMany({ where: { profile_media_id: { in: purgeIds } }, data: { profile_media_id: null } });
  await tx.outings.updateMany({ where: { cover_media_id: { in: purgeIds } }, data: { cover_media_id: null } });
  await tx.outing_vote_options.updateMany({ where: { cover_media_id: { in: purgeIds } }, data: { cover_media_id: null } });
  await tx.media_assets.deleteMany({ where: { id: { in: purgeIds } } });
}

async function recordDeletionTransaction(uid: string, proof: DeletionProof) {
  const accountKey = accountDeletionKey(uid);
  return prisma.$transaction(async tx => {
    const [user] = await tx.$queryRaw<Array<{ phone: string | null; password_hash: string | null; status: string }>>`
      SELECT phone, password_hash, status FROM users WHERE id=${uid} FOR UPDATE
    `;
    if (await tx.account_deletions.findUnique({ where: { account_key: accountKey }, select: { account_key: true } })) {
      return { accountKey, groups: [], outings: [], inbox: [] };
    }
    if (!user) throw new NotFoundError("User");
    if (!user.phone || user.status !== "active" ||
        ("phone" in proof ? proof.phone !== user.phone : proof.passwordHash !== user.password_hash)) {
      throw new ForbiddenError("Reauthentication required", "ACCOUNT_DELETION_REAUTH_REQUIRED");
    }
    const phone = user.phone;
    const now = new Date();
    await tx.account_deletions.create({
      data: { account_key: accountKey, user_id: uid, firebase_uid: uid, status: "requested", requested_at: now },
    });
    await tx.users.update({ where: { id: uid }, data: { status: "deletion_pending" } });

    const memberships = await tx.group_members.findMany({
      where: { user_id: uid }, select: { group_id: true },
    });
    const groups = await tx.$queryRaw<Array<{ id: string }>>`
      SELECT id FROM groups WHERE owner_id=${uid} ORDER BY id FOR UPDATE
    `;
    const outings = await tx.$queryRaw<Array<{ id: string }>>`
      SELECT id FROM outings WHERE created_by=${uid} ORDER BY id FOR UPDATE
    `;
    const retainedGroups: string[] = [];
    for (const { id } of groups) {
      const successor = await tx.group_members.findFirst({
        where: { group_id: id, user_id: { not: uid }, users_ref: { status: "active" } },
        orderBy: [{ joined_at: "asc" }, { user_id: "asc" }], select: { user_id: true },
      });
      if (successor) {
        await tx.groups.update({ where: { id }, data: { owner_id: successor.user_id } });
      } else if (
        await tx.outings.count({ where: { group_id: id } }) ||
        await tx.group_invitations.count({ where: { group_id: id, status: { not: "pending" } } })
      ) {
        retainedGroups.push(id);
      } else {
        await tx.notification_events.deleteMany({ where: { group_id: id } });
        await tx.groups.delete({ where: { id } });
      }
    }

    // A standalone event cannot stay published after losing its last guest.
    const orphanedEvents = await tx.$queryRaw<Array<{ id: string }>>`
      SELECT o.id FROM outings o
      JOIN outing_participants p ON p.outing_id=o.id AND p.user_id=${uid}
      WHERE o.group_id IS NULL AND o.outing_type='special_event'
        AND o.status IN ('voting', 'confirmed') AND o.created_by<>${uid}
        AND p.participation_source='explicit_invitation' AND p.status IN ('pending', 'accepted')
        AND NOT EXISTS (
          SELECT FROM outing_participants other
          WHERE other.outing_id=o.id AND other.user_id<>${uid}
            AND other.participation_source='explicit_invitation' AND other.status IN ('pending', 'accepted')
        )
      ORDER BY o.id FOR UPDATE OF o
    `;
    const ownedOutings = outings.map(({ id }) => id);
    const cancelledOutings = [...ownedOutings, ...orphanedEvents.map(({ id }) => id)];
    const participations = await tx.outing_participants.findMany({
      where: { user_id: uid }, select: { outing_id: true },
    });
    await tx.outing_voting_rounds.updateMany({
      where: { outing_id: { in: cancelledOutings }, status: "active" },
      data: { status: "cancelled", closed_at: now, close_reason: "cancelled" },
    });
    await tx.outings.updateMany({
      where: { id: { in: cancelledOutings }, status: { in: ["draft", "voting", "confirmed"] } },
      data: { status: "cancelled", cancelled_at: now, create_request_key: null },
    });

    // The erasure trigger permits these tombstones without reopening historical chat.
    const messages = await tx.chat_messages.updateManyAndReturn({
      where: { sender_id: uid, deleted_at: null },
      data: { text: null, deleted_at: now }, select: { outing_id: true },
    });
    await tx.$queryRaw`SELECT set_config('yalla.account_erasure_subject', ${uid}, true)`;
    const mentions = await tx.$queryRaw<Array<{ id: string; outing_id: string }>>`
      UPDATE chat_messages
      SET text=regexp_replace(text, v2_chat_account_mention_pattern(${uid}), 'Deleted account', 'g')
      WHERE deleted_at IS NULL AND sender_id<>${uid} AND text LIKE '%<@%'
        AND text ~ v2_chat_account_mention_pattern(${uid})
      RETURNING id, outing_id
    `;
    const mentionedMessageIds = mentions.map(row => row.id);
    const redactedChatInbox = await tx.$queryRaw<Array<{ user_id: string }>>`
      UPDATE notifications SET title='Message removed',body='Message removed',
        data=(data-ARRAY['senderId','senderName','senderAvatar','sender_id']) ||
          jsonb_build_object('title','Message removed','body','Message removed')
      WHERE data->>'messageId' IN (SELECT id::text FROM chat_messages WHERE sender_id=${uid})
      RETURNING user_id
    `;
    await tx.$executeRaw`
      DELETE FROM notification_events
      WHERE payload->>'messageId' IN (SELECT id::text FROM chat_messages WHERE sender_id=${uid})
        OR payload->>'messageId'=ANY(${mentionedMessageIds}::text[])
    `;

    const removedInvitations = await tx.group_invitations.findMany({
      where: {
        OR: [{ invitee_user_id: uid }, { invited_phone: phone },
          { invited_by_user_id: uid, status: "pending" }],
      },
      select: { id: true },
    });
    const invitationIds = removedInvitations.map(({ id }) => id);
    const inviterHistory = await tx.group_invitations.findMany({
      where: { invited_by_user_id: uid }, select: { id: true },
    });
    const affectedInvites = [...new Set([...invitationIds, ...inviterHistory.map(({ id }) => id)])];
    const inviteKeys = ["group_invite", "group_invite_declined", "member_joined", "membership_activated"];
    // Shared inbox and outbox rows contain denormalized names and old invite
    // previews. Match source IDs (including legacy event keys), never names.
    const redactedInbox = await tx.$queryRaw<Array<{ user_id: string }>>`
      DELETE FROM notifications
      WHERE user_id=${uid} OR data->>'invitationId'=ANY(${affectedInvites}::text[])
        OR data->>'messageId'=ANY(${mentionedMessageIds}::text[])
        OR (split_part(event_key, ':', 1)=ANY(${inviteKeys}::text[])
            AND split_part(event_key, ':', 2)=ANY(${affectedInvites}::text[]))
        OR (split_part(event_key, ':', 1) IN ('member_joined', 'member_left')
            AND split_part(event_key, ':', 3)=${uid})
      RETURNING user_id
    `;
    await tx.$executeRaw`
      DELETE FROM notification_events
      WHERE recipient_user_id=${uid} OR recipient_phone=${phone}
        OR group_invitation_id=ANY(${affectedInvites}::uuid[])
        OR payload->>'invitationId'=ANY(${affectedInvites}::text[])
        OR (event_key LIKE 'outbox:%' AND split_part(event_key, ':', 2)=ANY(${inviteKeys}::text[])
            AND split_part(event_key, ':', 3)=ANY(${affectedInvites}::text[]))
        OR (event_key LIKE 'outbox:%' AND split_part(event_key, ':', 2) IN ('member_joined', 'member_left')
            AND split_part(event_key, ':', 4)=${uid})
    `;
    await tx.group_invitations.deleteMany({ where: { id: { in: invitationIds } } });
    await tx.notification_events.updateMany({
      where: { outing_id: { in: cancelledOutings }, status: { in: ["pending", "processing", "failed"] } },
      data: { status: "cancelled", lease_token: null, lease_expires_at: null },
    });

    await tx.place_reviews.deleteMany({ where: { user_id: uid } });
    await unlinkOwnedMedia(tx, uid, accountKey, now);
    const meetupSessions = await tx.meetup_sessions.findMany({
      where: { OR: [
        { meetup_participants_via_meetup_session_id: { some: { user_id: uid } } },
        { starting_location_overrides_via_meetup_session_id: { some: { user_id: uid } } },
      ] },
      select: { id: true },
    });
    const affectedSessions = meetupSessions.map(({ id }) => id);
    // Aggregates and configuration snapshots can encode the departing
    // user's location even if the participant row itself has been removed.
    await tx.meetup_discovery_searches.deleteMany({
      where: { OR: [{ requester_id: uid }, { meetup_session_id: { in: affectedSessions } }] },
    });
    await tx.meetup_calculations.deleteMany({ where: { meetup_session_id: { in: affectedSessions } } });
    await tx.meetup_sessions.deleteMany({ where: { created_by_user_id: uid } });
    await tx.meetup_location_requests.deleteMany({ where: { requested_by: uid } });
    await tx.meetup_participants.deleteMany({ where: { user_id: uid } });
    await tx.notification_sync_changes.deleteMany({ where: { user_id: uid } });
    await tx.notification_sync_heads.deleteMany({ where: { user_id: uid } });
    await tx.user_fcm_tokens.deleteMany({ where: { user_id: uid } });
    await tx.password_recoveries.deleteMany({ where: { user_id: uid } });
    await tx.password_recovery_limits.deleteMany({ where: { key: { in:
      [["phone-hour", phone], ["phone-cooldown", phone], ["account-delete", uid]]
        .map(([prefix, value]) => createHash("sha256").update(`${prefix}:${value}`).digest("hex")),
    } } });
    await tx.user_notification_preferences.deleteMany({ where: { user_id: uid } });
    await tx.user_location_privacy.deleteMany({ where: { user_id: uid } });
    await tx.group_location_privacy_overrides.deleteMany({ where: { user_id: uid } });
    await tx.starting_location_overrides.deleteMany({ where: { user_id: uid } });
    await tx.default_starting_locations.deleteMany({ where: { user_id: uid } });
    await tx.saved_locations.deleteMany({ where: { user_id: uid } });
    await tx.saved_places.deleteMany({ where: { user_id: uid } });
    await tx.saved_outings.deleteMany({ where: { user_id: uid } });
    await tx.outing_drafts.deleteMany({ where: { user_id: uid } });
    await tx.outing_draft_guests.deleteMany({ where: { user_id: uid } });
    await tx.outing_voting_views.deleteMany({ where: { user_id: uid } });
    await tx.place_review_reports.deleteMany({ where: { reporter_id: uid } });
    await tx.place_review_blocks.deleteMany({ where: { OR: [{ viewer_id: uid }, { author_id: uid }] } });
    await tx.chat_reads.deleteMany({ where: { user_id: uid } });
    await tx.departure_reminders.deleteMany({ where: { user_id: uid } });
    await tx.outing_attendance.deleteMany({ where: { user_id: uid } });
    await tx.outing_arrivals.deleteMany({ where: { user_id: uid } });
    await tx.outing_participants.updateMany({ where: { invited_by_user_id: uid }, data: { invited_by_user_id: null } });
    // The V2 status transition trigger removes open ballots under the round lock.
    await tx.outing_participants.updateMany({
      where: { user_id: uid, outing_seen_at: { not: null } }, data: { outing_seen_at: null },
    });
    await tx.group_members.deleteMany({ where: { user_id: uid, group_id: { notIn: retainedGroups } } });
    await tx.outing_participants.updateMany({
      where: { user_id: uid, participation_source: { not: "creator" }, status: { in: ["pending", "accepted"] } },
      data: { status: "revoked" },
    });
    await tx.outing_participants.deleteMany({
      where: {
        user_id: uid, participation_source: { not: "creator" },
        chat_messages_via_outing_id_sender_id: { none: {} },
        outing_votes_via_outing_id_user_id: { none: {} },
      },
    });
    // Retain the existing unique phone reservation until provider cleanup
    // completes, even when the account has no retained relationships.
    await tx.users.update({
      where: { id: uid }, data: {
        name: "Deleted account", password_hash: null, profile_media_id: null,
        default_country_id: null, preferred_language: "en", default_transport_mode: null,
        location_onboarding_completed: false,
      },
    });
    await tx.account_deletions.update({ where: { account_key: accountKey }, data: { database_deleted_at: new Date() } });
    return {
      accountKey,
      groups: [...new Set([...groups.map(({ id }) => id), ...memberships.map(({ group_id }) => group_id)])],
      outings: [...new Set([...cancelledOutings, ...participations.map(({ outing_id }) => outing_id),
        ...messages.map(({ outing_id }) => outing_id)])],
      inbox: [...new Set([...redactedInbox, ...redactedChatInbox].map(({ user_id }) => user_id))].filter(id => id !== uid),
    };
  }, { timeout: 30_000 });
}
