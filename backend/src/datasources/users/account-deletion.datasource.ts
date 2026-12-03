import { randomInt } from "node:crypto";
import { Prisma } from "@prisma/client";
import { prisma } from "../../config/database.js";
import { accountDeletionKey } from "../../services/users/account-deletion-access.js";
import { NotFoundError } from "../../utils/errors.js";

export async function recordAccountDeletion(uid: string) {
  for (let attempt = 0; ; attempt++) {
    try {
      return await recordDeletionTransaction(uid);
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

async function recordDeletionTransaction(uid: string) {
  const accountKey = accountDeletionKey(uid);
  return prisma.$transaction(async tx => {
    const [user] = await tx.$queryRaw<Array<{ phone: string }>>`
      SELECT phone FROM users WHERE id=${uid} FOR UPDATE
    `;
    if (await tx.account_deletions.findUnique({ where: { account_key: accountKey }, select: { account_key: true } })) {
      return { accountKey, groups: [], outings: [] };
    }
    if (!user) throw new NotFoundError("User");
    const now = new Date();
    await tx.account_deletions.create({
      data: { account_key: accountKey, firebase_uid: uid, status: "requested", requested_at: now },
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
      } else if (await tx.outings.count({ where: { group_id: id } })) {
        retainedGroups.push(id);
      } else {
        await tx.notification_events.deleteMany({ where: { group_id: id } });
        await tx.groups.delete({ where: { id } });
      }
    }

    const ownedOutings = outings.map(({ id }) => id);
    await tx.outing_voting_rounds.updateMany({
      where: { outing_id: { in: ownedOutings }, status: "active" },
      data: { status: "cancelled", closed_at: now, close_reason: "cancelled" },
    });
    await tx.outings.updateMany({
      where: { id: { in: ownedOutings }, status: { in: ["draft", "voting", "confirmed"] } },
      data: { status: "cancelled", cancelled_at: now, create_request_key: null },
    });

    // The erasure trigger permits these tombstones without reopening historical chat.
    const messages = await tx.chat_messages.updateManyAndReturn({
      where: { sender_id: uid, deleted_at: null },
      data: { text: null, deleted_at: now }, select: { outing_id: true },
    });
    await tx.$executeRaw`
      UPDATE notifications SET title='Message removed',body='Message removed',
        data=(data-ARRAY['senderId','senderName','senderAvatar','sender_id']) ||
          jsonb_build_object('title','Message removed','body','Message removed')
      WHERE data->>'messageId' IN (SELECT id::text FROM chat_messages WHERE sender_id=${uid})
    `;
    await tx.$executeRaw`
      DELETE FROM notification_events
      WHERE payload->>'messageId' IN (SELECT id::text FROM chat_messages WHERE sender_id=${uid})
    `;

    const removedInvitations = await tx.group_invitations.findMany({
      where: {
        OR: [{ invitee_user_id: uid }, { invited_phone: user.phone },
          { invited_by_user_id: uid, status: "pending" }],
      },
      select: { id: true },
    });
    const invitationIds = removedInvitations.map(({ id }) => id);
    await tx.notification_events.deleteMany({
      where: { OR: [
        { recipient_user_id: uid }, { recipient_phone: user.phone }, { group_invitation_id: { in: invitationIds } },
      ] },
    });
    await tx.group_invitations.deleteMany({ where: { id: { in: invitationIds } } });
    if (invitationIds.length) {
      await tx.$executeRaw`
        UPDATE notifications SET action_required=false
        WHERE data->>'invitationId'=ANY(${invitationIds}::text[])
      `;
    }
    await tx.notification_events.updateMany({
      where: { outing_id: { in: ownedOutings }, status: { in: ["pending", "processing", "failed"] } },
      data: { status: "cancelled", lease_token: null, lease_expires_at: null },
    });

    await unlinkOwnedMedia(tx, uid, accountKey, now);
    await tx.meetup_sessions.deleteMany({ where: { created_by_user_id: uid } });
    await tx.meetup_discovery_searches.deleteMany({ where: { requester_id: uid } });
    await tx.meetup_location_requests.deleteMany({ where: { requested_by: uid } });
    await tx.meetup_participants.deleteMany({ where: { user_id: uid } });
    await tx.notifications.deleteMany({ where: { user_id: uid } });
    await tx.user_fcm_tokens.deleteMany({ where: { user_id: uid } });
    await tx.password_recoveries.deleteMany({ where: { user_id: uid } });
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
    await tx.place_reviews.deleteMany({ where: { user_id: uid } });
    await tx.place_review_reports.deleteMany({ where: { reporter_id: uid } });
    await tx.place_review_blocks.deleteMany({ where: { OR: [{ viewer_id: uid }, { author_id: uid }] } });
    await tx.chat_reads.deleteMany({ where: { user_id: uid } });
    await tx.departure_reminders.deleteMany({ where: { user_id: uid } });
    await tx.outing_attendance.deleteMany({ where: { user_id: uid } });
    await tx.outing_arrivals.deleteMany({ where: { user_id: uid } });
    await tx.outing_participants.updateMany({ where: { invited_by_user_id: uid }, data: { invited_by_user_id: null } });
    await tx.outing_votes.deleteMany({
      where: { user_id: uid, outing_voting_round_options_ref: { outing_voting_rounds_ref: { status: "active", ends_at: { gt: now } } } },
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
    // A V2 immutable history reference can keep an inaccessible system identity.
    // Its original phone, credentials, avatar, personal settings and preferences are erased.
    const retainedIdentity = Boolean(retainedGroups.length || ownedOutings.length ||
      await tx.outing_participants.count({ where: { user_id: uid } }) ||
      await tx.group_invitations.count({ where: { invited_by_user_id: uid } }));
    if (retainedIdentity) {
      const syntheticPhone = `+999${String(randomInt(1_000_000_000_000)).padStart(12, "0")}`;
      await tx.users.update({
        where: { id: uid }, data: {
          name: "Deleted account", phone: syntheticPhone, password_hash: null, profile_media_id: null,
          default_country_id: null, preferred_language: "en", default_transport_mode: null,
        },
      });
    } else {
      await tx.users.delete({ where: { id: uid } });
    }
    await tx.account_deletions.update({ where: { account_key: accountKey }, data: { database_deleted_at: new Date() } });
    return {
      accountKey,
      groups: [...new Set([...groups.map(({ id }) => id), ...memberships.map(({ group_id }) => group_id)])],
      outings: [...new Set([...ownedOutings, ...messages.map(({ outing_id }) => outing_id)])],
    };
  });
}
