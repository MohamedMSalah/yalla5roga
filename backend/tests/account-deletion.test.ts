import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { io as connect } from "socket.io-client";
import { withApi, responseAssertion, type OpenApi } from "./support/http-fixture.js";
import { prisma } from "../src/config/database.js";
import { processAccountDeletions } from "../src/jobs/account-deletion.job.js";
import { attachRealtime } from "../src/realtime/socket-server.js";
import { bindChatEmitter } from "../src/realtime/chat-emitter.js";
import { recordAccountDeletion } from "../src/datasources/users/account-deletion.datasource.js";
import { accountDeletionKey, deletedAccountPlaceholder } from "../src/services/users/account-deletion-access.js";
import { MediaService } from "../src/services/media/media.service.js";
import { GroupDatasource } from "../src/datasources/groups/group.datasource.js";
import { hashPassword } from "../src/services/auth/password.js";

const { default: app } = await import("../src/app.js");

test("account deletion preserves shared history, transfers groups, and retries independent provider cleanup", {
  skip: !isolatedDatabase, timeout: 30_000,
}, async t => {
  const uid = `deletion-${randomUUID()}`;
  const other = `survivor-${randomUUID()}`;
  const phone = `+2010${randomInt(10000000, 99999999)}`;
  const otherPhone = `+2011${randomInt(10000000, 99999999)}`;
  const firebase = initializeApp({ projectId: "demo-yalla-delete" });
  const auth = getAuth(firebase);
  t.mock.method(auth, "verifyIdToken", async (token: string) => ({
    uid: token === "owner" ? uid : other,
    exp: Math.floor(Date.now() / 1000) + 60,
    firebase: { sign_in_provider: "custom" },
  }));
  const groups: string[] = [];
  const outings: string[] = [];
  try {
    await prisma.users.createMany({ data: [
      { id: uid, name: "Fixture deleted", phone, password_hash: await hashPassword("synthetic-account-password") },
      { id: other, name: "Fixture retained", phone: otherPhone },
    ] });
    const groupRepository = new GroupDatasource();
    const [shared, solo, empty] = await Promise.all(["Shared", "History", "Empty"].map(name =>
      groupRepository.create({ name, created_by: uid })));
    groups.push(shared.id, solo.id, empty.id);
    await prisma.group_members.create({ data: { group_id: shared.id, user_id: other } });
    const createOuting = (groupId: string, title: string) => prisma.$transaction(async tx => {
      const planned = await tx.outings.create({ data: {
        group_id: groupId, created_by: uid, title, outing_type: "group", occasion: "none",
        scheduled_at: new Date(Date.now() + 3600_000), status: "confirmed",
        location_name: "Synthetic venue", location_latitude: 30.05, location_longitude: 31.23,
      } });
      await tx.outing_participants.createMany({ data: [
        { outing_id: planned.id, user_id: uid, participation_source: "creator", status: "accepted" },
        ...(groupId === shared.id ? [{ outing_id: planned.id, user_id: other, participation_source: "group_membership" as const, status: "accepted" as const }] : []),
      ] });
      return planned;
    });
    const sharedOuting = await createOuting(shared.id, "Shared fixture");
    const historyOuting = await createOuting(solo.id, "History fixture");
    outings.push(sharedOuting.id, historyOuting.id);
    const deletedMessage = await prisma.chat_messages.create({
      data: { outing_id: sharedOuting.id, sender_id: uid, text: "Remove my message", client_message_id: randomUUID() },
    });
    const retainedMessage = await prisma.chat_messages.create({
      data: { outing_id: sharedOuting.id, sender_id: other, text: "Keep my message", client_message_id: randomUUID() },
    });
    const archivedMessage = await prisma.chat_messages.create({
      data: { outing_id: historyOuting.id, sender_id: uid, text: "Remove archived message", client_message_id: randomUUID() },
    });
    await prisma.outings.update({ where: { id: historyOuting.id }, data: { status: "past" } });
    await assert.rejects(prisma.chat_messages.update({
      where: { id: archivedMessage.id }, data: { text: null, deleted_at: new Date() },
    }));
    const sharedInbox = await prisma.notifications.create({ data: {
      user_id: other, event_key: `chat_message:${deletedMessage.id}:${other}`, type: "chat", body: "Remove my message",
      data: { messageId: deletedMessage.id, senderId: uid, senderName: "Fixture deleted", body: "Remove my message" },
    } });
    await prisma.outing_attendance.createMany({ data: [
      { outing_id: sharedOuting.id, user_id: uid, status: "going" },
      { outing_id: sharedOuting.id, user_id: other, status: "maybe" },
    ] });
    const invitation = await prisma.group_invitations.create({
      data: {
        group_id: shared.id, invited_by_user_id: other, invited_phone: phone, invitee_user_id: uid, status: "accepted",
        expires_at: new Date(Date.now() + 3600_000),
      },
    });
    const retainedInvite = await prisma.group_invitations.create({
      data: {
        group_id: shared.id, invited_by_user_id: uid, invited_phone: otherPhone, invitee_user_id: other, status: "accepted",
        expires_at: new Date(Date.now() + 3600_000),
      },
    });
    await prisma.notification_events.create({
      data: { event_key: `test:group_invite:${invitation.id}`, event_type: "group_invite", recipient_user_id: uid,
        group_invitation_id: invitation.id, payload: {}, channel: "push", status: "pending", next_attempt_at: new Date() },
    });
    const objectKey = `profiles/fixture/${randomUUID()}.png`;
    const asset = await prisma.media_assets.create({
      data: {
        object_key: objectKey, bucket: "mock-bucket", mime_type: "image/png", file_size: 1,
        purpose: "profile", owner_user_id: uid, status: "ready", storage_type: "r2", visibility: "private",
      },
    });
    await prisma.users.update({ where: { id: uid }, data: { profile_media_id: asset.id } });

    await withApi(app, async (base, server) => {
      const io = attachRealtime(server);
      const client = connect(base, { transports: ["websocket"], reconnection: false, auth: { token: "owner" } });
      const http = (path: string, token: string, method = "DELETE") =>
        fetch(base + path, { method, headers: { Authorization: `Bearer ${token}` } });
      try {
        await once(client, "connect");
        assert.equal((await http(`/api/users/${uid}`, "other")).status, 403);
        const disconnected = once(client, "disconnect");
        const response = await http("/api/users/cuser", "owner");
        assert.equal(response.status, 202);
        const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
        responseAssertion(spec, spec.paths["/api/users/cuser"]!.delete!, 202, "application/json", await response.json());
        await disconnected;
        assert.equal((await http("/api/users/cuser", "owner", "GET")).status, 401);
        assert.equal((await http("/api/users/cuser", "other", "GET")).status, 200);
        const retainedOuting = await http(`/api/outings/${sharedOuting.id}`, "other", "GET");
        assert.equal(retainedOuting.status, 200);
        const retainedBody = await retainedOuting.json();
        assert.equal(retainedBody.data.created_by, deletedAccountPlaceholder);
      } finally {
        client.disconnect();
        await io.close();
        bindChatEmitter(null);
      }
    });

    const { accountKey } = await recordAccountDeletion(uid);
    const identity = await prisma.users.findUniqueOrThrow({ where: { id: uid } });
    assert.equal(identity.status, "deletion_pending");
    assert.notEqual(identity.phone, phone);
    assert.equal(identity.password_hash, null);
    await assert.rejects(prisma.users.create({ data: { id: uid, name: "Replay", phone } }));
    assert.equal((await groupRepository.findMember(shared.id, other))?.role, "owner");
    assert.equal((await prisma.groups.findUniqueOrThrow({ where: { id: solo.id } })).owner_id, uid);
    assert.equal(await prisma.groups.findUnique({ where: { id: empty.id } }), null);
    assert.equal((await prisma.outings.findUniqueOrThrow({ where: { id: sharedOuting.id } })).status, "cancelled");
    assert.equal((await prisma.outings.findUniqueOrThrow({ where: { id: historyOuting.id } })).status, "past");
    const redacted = await prisma.chat_messages.findUniqueOrThrow({ where: { id: deletedMessage.id } });
    assert.equal(redacted.text, null);
    assert.ok(redacted.deleted_at);
    const erasedArchive = await prisma.chat_messages.findUniqueOrThrow({ where: { id: archivedMessage.id } });
    assert.equal(erasedArchive.text, null);
    assert.ok(erasedArchive.deleted_at);
    assert.equal((await prisma.chat_messages.findUniqueOrThrow({ where: { id: retainedMessage.id } })).text, "Keep my message");
    const redactedInbox = await prisma.notifications.findUniqueOrThrow({ where: { id: sharedInbox.id } });
    assert.equal(redactedInbox.body, "Message removed");
    assert.equal(JSON.stringify(redactedInbox.data).includes(uid), false);
    assert.equal(await prisma.outing_attendance.count({ where: { outing_id: sharedOuting.id } }), 1);
    assert.equal(await prisma.group_invitations.findUnique({ where: { id: invitation.id } }), null);
    assert.equal((await prisma.group_invitations.findUniqueOrThrow({ where: { id: retainedInvite.id } })).invited_by_user_id,
      uid);
    assert.equal(await prisma.notification_events.count({ where: { recipient_user_id: uid } }), 0);
    assert.equal(await prisma.media_assets.findUnique({ where: { id: asset.id } }), null);
    const queued = await prisma.account_deletion_media.findFirstOrThrow({ where: { account_key: accountKey } });
    assert.ok(queued.purge_after.getTime() > Date.now());
    const media = new MediaService();
    const purge = t.mock.method(media, "purgeObject", async () => {});
    await assert.rejects(processAccountDeletions({
      disable: async () => { throw new Error("Firebase offline"); },
      delete: async () => assert.fail("Identity cannot be deleted before disabling"),
    }, media));
    assert.equal(purge.mock.callCount(), 0);
    assert.equal((await prisma.account_deletions.findUniqueOrThrow({ where: { account_key: accountKey } })).firebase_uid, uid);
    const retryNow = async () => {
      await prisma.account_deletions.update({ where: { account_key: accountKey }, data: { retry_after: new Date(0) } });
      await prisma.account_deletion_media.updateMany({ where: { account_key: accountKey }, data: { purge_after: new Date(0) } });
    };
    const disable = t.mock.fn(async () => {});
    await prisma.account_deletions.update({ where: { account_key: accountKey }, data: { retry_after: new Date(0) } });
    await processAccountDeletions({
      disable, delete: async () => assert.fail("Outstanding custom tokens may be valid"),
    }, media);
    assert.equal(disable.mock.callCount(), 1);
    assert.ok((await prisma.account_deletions.findUniqueOrThrow({ where: { account_key: accountKey } })).firebase_disabled_at);
    await prisma.account_deletions.update({ where: { account_key: accountKey }, data: { requested_at: new Date(0) } });
    await retryNow();
    purge.mock.mockImplementationOnce(async () => { throw new Error("R2 offline"); });
    const removeIdentity = {
      disable: async () => assert.fail("Firebase identity already disabled"),
      delete: async () => { throw Object.assign(new Error("Already removed"), { code: "auth/user-not-found" }); },
    };
    await assert.rejects(processAccountDeletions(removeIdentity, media));
    const pending = await prisma.account_deletions.findUniqueOrThrow({ where: { account_key: accountKey } });
    assert.equal(pending.firebase_uid, null);
    assert.equal(pending.completed_at, null);
    await retryNow();
    await processAccountDeletions({
      disable: removeIdentity.disable, delete: async () => assert.fail("Firebase cleanup already completed"),
    }, media);
    assert.equal(purge.mock.callCount(), 2);
    assert.equal(await prisma.account_deletion_media.count({ where: { account_key: accountKey } }), 0);
    assert.ok((await prisma.account_deletions.findUniqueOrThrow({ where: { account_key: accountKey } })).completed_at);
  } finally {
    await prisma.notification_events.deleteMany({ where: { recipient_user_id: uid } });
    await prisma.outings.deleteMany({ where: { id: { in: outings } } });
    await prisma.groups.deleteMany({ where: { id: { in: groups } } });
    await prisma.users.deleteMany({ where: { id: { in: [uid, other] } } });
    await prisma.account_deletions.deleteMany({ where: { account_key: accountDeletionKey(uid) } });
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});
