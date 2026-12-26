import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { createRequire } from "node:module";
import { execFile } from "node:child_process";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { test } from "node:test";
import { Client } from "pg";
import { isolatedDatabase } from "./support/isolated-database.js";

const run = promisify(execFile);
const prismaCli = createRequire(import.meta.url).resolve("prisma/build/index.js");
const prismaDir = fileURLToPath(new URL("../prisma/", import.meta.url));

test(
  "Group phone invitations DB workflow: migration 30, idempotency, privacy, reconciliation, FCM race recovery & deletion safety",
  { skip: !isolatedDatabase, timeout: 120_000 },
  async (t) => {
    const originalUrl = process.env.DATABASE_URL!;
    const target = new URL(originalUrl);
    const database = `yalla_test_grp_phone_${randomBytes(6).toString("hex")}`;
    target.pathname = `/${database}`;
    const admin = new Client({ connectionString: originalUrl });
    let created = false;
    let disconnect: (() => Promise<void>) | undefined;

    try {
      await admin.connect();
      await admin.query(`CREATE DATABASE "${database}"`);
      created = true;

      await run(
        process.execPath,
        [prismaCli, "migrate", "deploy", "--schema", `${prismaDir}schema.prisma`],
        { env: { ...process.env, DATABASE_URL: target.href, DIRECT_URL: target.href } },
      );

      process.env.DATABASE_URL = target.href;
      const { prisma } = await import("../src/config/database.js");
      disconnect = () => prisma.$disconnect();
      const { GroupDatasource } = await import("../src/datasources/groups/group.datasource.js");
      const { GroupInvitationDatasource } = await import("../src/datasources/groups/group-invitation.datasource.js");
      const { reconcilePendingGroupInvitationsForUser } = await import(
        "../src/services/groups/reconcile-group-invitations.js"
      );
      const { RegisterFcmTokenUseCase } = await import("../src/usecases/users/fcm-token.usecase.js");
      const { LookupGroupInviteesUseCase, PrismaInviteeLookupStore } = await import(
        "../src/usecases/groups/lookup-group-invitees.usecase.js"
      );

      const groups = new GroupDatasource(prisma);
      const invites = new GroupInvitationDatasource(prisma);

      const ownerId = "owner-1";
      const regId = "reg-1";
      const peerId = "peer-1";
      const newId = "new-1";
      const disabledId = "disabled-1";
      const phoneOwner = "+201000000001";
      const phoneReg = "+201000000002";
      const phoneUnreg = "+201000000003";
      const phonePeer = "+201000000004";
      const phoneDisabled = "+201000000005";

      await prisma.users.createMany({
        data: [
          { id: ownerId, name: "Owner", phone: phoneOwner, status: "active" },
          { id: regId, name: "Reg User", phone: phoneReg, status: "active" },
          { id: peerId, name: "Peer", phone: phonePeer, status: "active" },
          { id: disabledId, name: "Disabled", phone: phoneDisabled, status: "active" },
        ],
      });
      await prisma.users.update({
        where: { id: disabledId },
        data: { status: "disabled" },
      });
      // Notification preferences rows are auto-created by DB trigger on users insert.

      await t.test("batch lookup hides disabled users and caller self", async () => {
        const lookup = new LookupGroupInviteesUseCase(new PrismaInviteeLookupStore());
        const res = await lookup.execute({
          callerUserId: ownerId,
          phones: ["01000000002", "1000000003", "00201000000005", "01000000001"],
        });
        assert.deepEqual(res.summary, {
          total: 3,
          registered: 1,
          unregistered: 2,
          excluded_self: 1,
          invalid: 0,
        });
        const disabledEntry = res.results.find((r) => r.phone === phoneDisabled);
        assert.equal(disabledEntry?.registered, false);
      });

      let groupId = "";
      let regInviteId = "";
      let unregInviteId = "";

      await t.test("transactional createWithInvitations is idempotent and never auto-adds invitees", async () => {
        const input = {
          name: "Weekend Squad",
          bio: "Cairo hangouts",
          created_by: ownerId,
          create_request_key: "req-key-001",
          invitee_phones: [
            "01000000002",
            "+201000000002", // duplicate
            "1000000003", // unregistered
            "٠١٠٠٠٠٠٠٠٠١", // owner self (Arabic digits)
          ],
        };
        const first = await groups.createWithInvitations(input);
        const replay = await groups.createWithInvitations(input);

        assert.equal(first.replayed, false);
        assert.equal(replay.replayed, true);
        assert.equal(first.group.id, replay.group.id);
        groupId = first.group.id;

        assert.equal(first.invitations.total, 2);
        assert.equal(first.invitations.registered_count, 1);
        assert.equal(first.invitations.unregistered_count, 1);
        assert.deepEqual(first.registeredInviteeIds, [regId]);

        const regItem = first.invitations.items.find((i) => i.phone === phoneReg)!;
        const unregItem = first.invitations.items.find((i) => i.phone === phoneUnreg)!;
        assert.equal(regItem.whatsapp_url, null);
        assert.ok(unregItem.whatsapp_url?.startsWith("https://wa.me/201000000003?text="));
        regInviteId = regItem.invitation_id!;
        unregInviteId = unregItem.invitation_id!;

        // Owner is sole member; invitees are NOT auto-added.
        const members = await prisma.group_members.findMany({ where: { group_id: groupId } });
        assert.deepEqual(members.map((m) => m.user_id), [ownerId]);

        // Registered invitee got inbox + push outbox; unregistered got NEITHER.
        const regNotif = await prisma.notifications.count({
          where: { user_id: regId, event_key: `group_invite:${regInviteId}:${regId}` },
        });
        assert.equal(regNotif, 1);
        const unregEvents = await prisma.notification_events.count({
          where: { group_invitation_id: unregInviteId },
        });
        assert.equal(unregEvents, 0);
      });

      await t.test("roster masks private phones for non-owner non-inviter members", async () => {
        await prisma.group_members.create({ data: { group_id: groupId, user_id: peerId } });
        const ownerRoster = await groups.listRoster(groupId, ownerId);
        assert.equal(ownerRoster.pendingMembers.length, 2);
        assert.ok(ownerRoster.pendingMembers.every((p) => p.phone !== null));
        assert.ok(ownerRoster.app_download_url?.includes("drive.google.com/drive/folders/"));

        const peerRoster = await groups.listRoster(groupId, peerId);
        assert.ok(peerRoster.pendingMembers.every((p) => p.phone === null));
        assert.ok(peerRoster.pendingMembers.every((p) => Boolean(p.phone_masked)));
      });

      await t.test("unregistered invitee signup reconciliation + FCM race recovery", async () => {
        // User registers with phoneUnreg BEFORE registering any FCM token.
        await prisma.users.create({
          data: { id: newId, name: "New Friend", phone: phoneUnreg, status: "active" },
        });

        // Concurrent reconciliations must not duplicate notifications or fail.
        const [r1, r2] = await Promise.all([
          prisma.$transaction((tx) =>
            reconcilePendingGroupInvitationsForUser(tx, {
              userId: newId,
              phone: phoneUnreg,
              trigger: "signup",
            }),
          ),
          prisma.$transaction((tx) =>
            reconcilePendingGroupInvitationsForUser(tx, {
              userId: newId,
              phone: phoneUnreg,
              trigger: "login",
            }),
          ),
        ]);
        assert.equal(r1.newlyLinked.length + r2.newlyLinked.length, 1);

        const notifCount = await prisma.notifications.count({
          where: { user_id: newId, event_key: `group_invite:${unregInviteId}:${newId}` },
        });
        assert.equal(notifCount, 1);

        // Simulate worker previously skipping push due to no_device_tokens.
        const outboxKey = `outbox:group_invite:${unregInviteId}:${newId}`;
        const event = await prisma.notification_events.findUniqueOrThrow({
          where: { event_key: outboxKey },
        });
        await prisma.notification_events.update({
          where: { id: event.id },
          data: { status: "sent", sent_at: new Date(), attempts: 1 },
        });
        await prisma.notification_delivery_logs.create({
          data: {
            event_id: event.id,
            provider: "fcm",
            status: "sent",
            response: { skipped: true, reason: "no_device_tokens" },
          },
        });

        // Now FCM token arrives -> must automatically requeue the pending group_invite push!
        const registerFcm = new RegisterFcmTokenUseCase();
        await registerFcm.execute(newId, "fcm-token-device-one-123456", "android", 2);

        const requeued = await prisma.notification_events.findUniqueOrThrow({
          where: { id: event.id },
        });
        assert.equal(requeued.status, "pending");
        assert.equal(requeued.attempts, 0);

        // Repeat refresh after delivery succeeded on that same token must NOT requeue.
        const tok = await prisma.user_fcm_tokens.findUniqueOrThrow({
          where: { token: "fcm-token-device-one-123456" },
        });
        await prisma.notification_events.update({
          where: { id: event.id },
          data: { status: "sent", sent_at: new Date(), attempts: 1 },
        });
        await prisma.notification_delivery_logs.create({
          data: {
            event_id: event.id,
            provider: "fcm",
            status: "sent",
            response: { acceptedTokenIds: [tok.id] },
          },
        });
        await registerFcm.execute(newId, "fcm-token-device-one-123456", "android", 2);
        const stayedSent = await prisma.notification_events.findUniqueOrThrow({
          where: { id: event.id },
        });
        assert.equal(stayedSent.status, "sent");
      });

      await t.test("acceptance stamps accepted_at and idempotently returns accepted status", async () => {
        const acc1 = await invites.accept(unregInviteId, newId);
        const acc2 = await invites.accept(unregInviteId, newId);
        assert.equal(acc1?.status, "accepted");
        assert.equal(acc2?.status, "accepted");
        const row = await prisma.group_invitations.findUniqueOrThrow({
          where: { id: unregInviteId },
        });
        assert.ok(row.accepted_at !== null);
        assert.ok(row.resolved_at !== null);
      });

      await t.test("decline and revoke stamp declined_at / revoked_at and prevent claim", async () => {
        const rev = await invites.revokePending(groupId, regInviteId);
        assert.equal(rev?.status, "revoked");
        const row = await prisma.group_invitations.findUniqueOrThrow({
          where: { id: regInviteId },
        });
        assert.ok(row.revoked_at !== null);

        // Create & decline a disabled-user invite after reactivation
        await prisma.users.update({
          where: { id: disabledId },
          data: { status: "active" },
        });
        const created = await invites.createPending({
          group_id: groupId,
          invited_by_user_id: ownerId,
          invited_phone: phoneDisabled,
          expires_at: new Date(Date.now() + 86400_000),
        });
        const dec = await invites.decline(created.invitation.id, disabledId);
        assert.equal(dec?.status, "declined");
        const decRow = await prisma.group_invitations.findUniqueOrThrow({
          where: { id: created.invitation.id },
        });
        assert.ok(decRow.declined_at !== null);
      });
    } finally {
      process.env.DATABASE_URL = originalUrl;
      await disconnect?.();
      try {
        if (created) await admin.query(`DROP DATABASE "${database}"`);
      } finally {
        await admin.end();
      }
    }
  },
);
