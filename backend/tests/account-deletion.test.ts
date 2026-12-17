import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { fileURLToPath } from "node:url";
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
import { SignupUseCase } from "../src/usecases/auth/signup.usecase.js";
import { LoginUseCase } from "../src/usecases/auth/login.usecase.js";
import { PasswordRecoveryUseCase, recoveryDigest } from "../src/usecases/auth/password-recovery.usecase.js";
import { CreateOutingUseCase } from "../src/usecases/outings/create-outing.usecase.js";
import { CastVoteUseCase, CreateVoteOptionUseCase } from "../src/usecases/outings/voting.usecase.js";
import { closeVotingByDeadline } from "../src/services/outings/vote-resolution.js";
import { endVotingRound, futureSchedule, manualCandidate } from "./support/outing-v2-fixtures.js";
import { hashPassword } from "../src/services/auth/password.js";

const { default: app } = await import("../src/app.js");

test("account deletion preserves shared history, transfers groups, and retries independent provider cleanup", {
  skip: !isolatedDatabase, timeout: 30_000,
}, async t => {
  const uid = `deletion-${randomUUID()}`;
  const other = `survivor-${randomUUID()}`;
  const nextUid = `new-${randomUUID()}`;
  const concurrentUid = `concurrent-${randomUUID()}`;
  const originalPassword = "synthetic-account-password";
  const newPassword = "new-synthetic-account-password";
  const phone = `+2010${randomInt(10000000, 99999999)}`;
  const otherPhone = `+2011${randomInt(10000000, 99999999)}`;
  const firebase = initializeApp({ projectId: "demo-yalla-delete" });
  const auth = getAuth(firebase);
  t.mock.method(auth, "verifyIdToken", async (token: string) => ({
    uid: token === "owner" ? uid : other,
    exp: Math.floor(Date.now() / 1000) + 60,
    firebase: { sign_in_provider: "custom" },
  }));
  const signup = new SignupUseCase(
    undefined,
    { verifyProof: async uid => ({ uid, phone }) },
    undefined,
    async uid => ({ uid, idToken: "test", refreshToken: "test", customToken: "test", expiresIn: "3600" }),
  );
  const register = (identity: string) => signup.execute({
    name: "Fresh account", password: newPassword, phone, phoneVerificationToken: identity,
  });
  const recovery = new PasswordRecoveryUseCase(undefined, undefined, {
    verifiedPhone: async () => phone,
    verifyRecoveryProof: async () => ({ uid, phone, authTime: Math.floor(Date.now() / 1000) }),
  });
  const groups: string[] = [];
  const outings: string[] = [];
  try {
    await prisma.users.createMany({ data: [
      { id: uid, name: "Fixture deleted", phone, password_hash: await hashPassword(originalPassword), location_onboarding_completed: true },
      { id: other, name: "Fixture retained", phone: otherPhone },
    ] });
    const original = await prisma.users.findUniqueOrThrow({ where: { id: uid } });
    const grant = await recovery.start(phone);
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
      data: { outing_id: sharedOuting.id, sender_id: other, text: `Keep my message <@${uid}|Fixture%20deleted>`, client_message_id: randomUUID() },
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
    const makeBallot = async (description: string) => {
      const voting = await new CreateOutingUseCase().execute({
        title: description, created_by: other, group_id: shared.id,
        scheduled_at: futureSchedule(), vote_deadline_hours: 6,
      });
      outings.push(voting.id);
      const options = new CreateVoteOptionUseCase();
      const option = await options.execute(other, {
        outing_id: voting.id, ...manualCandidate, label: "Candidate",
      });
      await options.execute(other, { outing_id: voting.id, ...manualCandidate, label: "Alternative" });
      await new CastVoteUseCase().execute(voting.id, uid, option.id);
      return { outingId: voting.id, optionId: option.id };
    };
    const open = await makeBallot("Open ballot test");
    const closed = await makeBallot("Closed ballot test");
    await endVotingRound(prisma, closed.outingId);
    assert.ok(await closeVotingByDeadline(closed.outingId));

    const invitation = await prisma.group_invitations.create({
      data: {
        group_id: shared.id, invited_by_user_id: other, invited_phone: phone, invitee_user_id: uid, status: "accepted",
        expires_at: new Date(Date.now() + 3600_000),
      },
    });
    const unclaimedInvite = await prisma.group_invitations.create({
      data: { group_id: solo.id, invited_by_user_id: uid, invited_phone: phone,
        status: "pending", expires_at: new Date(Date.now() + 3600_000) },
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
      const http = (path: string, token: string, method = "DELETE", currentPassword?: string) =>
        fetch(base + path, {
          method,
          headers: { Authorization: `Bearer ${token}`, ...(currentPassword ? { "Content-Type": "application/json" } : {}) },
          ...(currentPassword ? { body: JSON.stringify({ currentPassword }) } : {}),
        });
      try {
        await once(client, "connect");
        assert.equal((await http(`/api/users/${uid}`, "other")).status, 403);
        assert.equal((await http("/api/users/cuser", "owner")).status, 403);
        assert.equal((await http("/api/users/cuser", "owner", "DELETE", "wrong-password")).status, 403);
        assert.equal((await prisma.users.findUniqueOrThrow({ where: { id: uid } })).status, "active");
        const disconnected = once(client, "disconnect");
        const response = await http("/api/users/cuser", "owner", "DELETE", originalPassword);
        assert.equal(response.status, 202);
        const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
        responseAssertion(spec, spec.paths["/api/users/cuser"]!.delete!, 202, "application/json", await response.json());
        await disconnected;
        assert.equal((await http("/api/users/cuser", "owner")).status, 202);
        const legacyRepeat = await http(`/api/users/${uid}`, "owner");
        assert.equal(legacyRepeat.status, 202);
        responseAssertion(spec, spec.paths["/api/users/{id}"]!.delete!, 202, "application/json", await legacyRepeat.json());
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

    const { accountKey } = await recordAccountDeletion(uid, { phone });
    assert.equal(accountKey, accountDeletionKey(uid));
    const identity = await prisma.users.findUniqueOrThrow({ where: { id: uid } });
    assert.equal(identity.status, "deletion_pending");
    assert.equal(identity.phone, phone);
    assert.equal(identity.deleted_at, null);
    assert.equal(identity.name, "Deleted account");
    assert.equal(identity.password_hash, null);
    assert.equal(identity.location_onboarding_completed, false);
    await assert.rejects(register(nextUid), { statusCode: 409, code: "ACCOUNT_DELETION_IN_PROGRESS" });
    await assert.rejects(new LoginUseCase().execute({ phone, password: originalPassword }), { statusCode: 401 });
    await assert.rejects(recovery.verify(grant.requestToken, "old-proof"), { statusCode: 401 });
    assert.equal(await prisma.password_recoveries.findUnique({ where: { request_hash: recoveryDigest(grant.requestToken) } }), null);
    await assert.rejects(prisma.group_invitations.create({
      data: { group_id: shared.id, invited_by_user_id: other, invited_phone: phone,
        expires_at: new Date(Date.now() + 3600_000), status: "pending" },
    }));
    assert.equal(await prisma.group_invitations.findUnique({ where: { id: unclaimedInvite.id } }), null);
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
    assert.equal((await prisma.chat_messages.findUniqueOrThrow({ where: { id: retainedMessage.id } })).text,
      "Keep my message Deleted account");
    assert.equal(await prisma.outing_votes.count({ where: { outing_id: open.outingId, user_id: uid } }), 0);
    assert.equal(await prisma.outing_votes.count({ where: { outing_id: closed.outingId, user_id: uid } }), 1);
    await assert.rejects(new CastVoteUseCase().execute(open.outingId, uid, open.optionId));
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
    await assert.rejects(register(nextUid), { statusCode: 409, code: "ACCOUNT_DELETION_IN_PROGRESS" });
    // Start a new Node process with only the persisted journal and test
    // connection. Firebase must not run again and the R2 task must resume.
    await retryNow();
    await promisify(execFile)(process.execPath, ["--import", "tsx", "--input-type=module", "-e", `
      import assert from "node:assert/strict";
      import { prisma } from "./src/config/database.ts";
      import { loadDeletedAccounts, processAccountDeletions } from "./src/jobs/account-deletion.job.ts";
      await loadDeletedAccounts();
      const { isDeletedAccount } = await import("./src/services/users/account-deletion-access.ts");
      assert.equal(isDeletedAccount(${JSON.stringify(uid)}), true);
      await processAccountDeletions({
        disable: async () => assert.fail("Already disabled"),
        delete: async () => assert.fail("Already removed"),
      }, {
        purgeObject: async object => {
          assert.equal(object.bucket, "mock-bucket");
          assert.match(object.object_key, /^profiles[/]fixture[/]/);
        },
      });
      await prisma.$disconnect();
    `], { cwd: fileURLToPath(new URL("..", import.meta.url)), timeout: 15_000 });
    assert.equal(purge.mock.callCount(), 1);
    assert.equal(await prisma.account_deletion_media.count({ where: { account_key: accountKey } }), 0);
    const completed = await prisma.account_deletions.findUniqueOrThrow({ where: { account_key: accountKey } });
    const erased = await prisma.users.findUniqueOrThrow({ where: { id: uid } });
    assert.equal(erased.id, original.id);
    assert.deepEqual(erased.created_at, original.created_at);
    assert.equal(erased.status, "deleted");
    assert.deepEqual(erased.deleted_at, completed.completed_at);
    assert.equal(erased.phone, null);
    await assert.rejects(prisma.users.update({ where: { id: uid }, data: { status: "active", phone, deleted_at: null } }));
    await assert.rejects(prisma.users.delete({ where: { id: uid } }));
    await assert.rejects(register(uid), { statusCode: 401 });

    const attempts = await Promise.allSettled([register(nextUid), register(concurrentUid)]);
    const successes = attempts.flatMap(result => result.status === "fulfilled" ? [result.value] : []);
    assert.equal(successes.length, 1);
    const failed = attempts.find(result => result.status === "rejected");
    assert.equal(failed?.reason.code, "PHONE_ALREADY_REGISTERED");
    const fresh = successes[0]!.user!;
    assert.notEqual(fresh.id, uid);
    assert.equal(fresh.phone, phone);
    assert.equal(fresh.location_onboarding_completed, false);
    assert.equal(await prisma.users.count({ where: { phone, status: "active" } }), 1);
    assert.equal(await prisma.users.count({ where: { id: uid, phone: null } }), 1);
    assert.equal(await prisma.group_members.count({ where: { user_id: fresh.id } }), 0);
    assert.equal(await prisma.groups.count({ where: { owner_id: fresh.id } }), 0);
    assert.equal(await prisma.group_invitations.count({ where: { invitee_user_id: fresh.id } }), 0);
    assert.equal(await prisma.outing_participants.count({ where: { user_id: fresh.id } }), 0);
    assert.equal(await prisma.chat_messages.count({ where: { sender_id: fresh.id } }), 0);
    assert.equal(await prisma.outing_votes.count({ where: { user_id: fresh.id } }), 0);
    assert.equal(await prisma.saved_locations.count({ where: { user_id: fresh.id } }), 0);
    assert.equal(await prisma.notifications.count({ where: { user_id: fresh.id } }), 0);
    await assert.rejects(
      prisma.users.create({ data: { id: randomUUID(), name: "Conflicting active account", phone } }),
      { code: "P2002" },
    );
    await assert.rejects(new LoginUseCase().execute({ phone, password: originalPassword }), { statusCode: 401 });
    await assert.rejects(recovery.verify(grant.requestToken, "old-proof"), { statusCode: 401 });
  } finally {
    await prisma.notification_events.deleteMany({ where: { recipient_user_id: uid } });
    await prisma.outings.deleteMany({ where: { id: { in: outings } } });
    await prisma.groups.deleteMany({ where: { id: { in: groups } } });
    await prisma.users.deleteMany({ where: { id: { in: [other, nextUid, concurrentUid] } } });
    // Keep the erased row and its journal on this disposable database.
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});

test("phone-only erasure consumes a WhatsApp proof and protects a reserved phone", {
  skip: !isolatedDatabase, timeout: 20_000,
}, async t => {
  const uid = `phone-only-${randomUUID()}`;
  const phone = `+2012${randomInt(10000000, 99999999)}`;
  const accountKey = accountDeletionKey(uid);
  const appIdentity = initializeApp({ projectId: "demo-yalla-delete" });
  const auth = getAuth(appIdentity);
  let disabled = false;
  t.mock.method(auth, "verifyIdToken", async (token: string, checkRevoked?: boolean) => {
    if (disabled && checkRevoked) {
      throw Object.assign(new Error("Mock disabled Firebase identity"), { code: "auth/user-disabled" });
    }
    const now = Math.floor(Date.now() / 1000);
    return {
      uid, phone_number: phone, exp: now + 300, auth_time: token === "stale" ? now - 601 : now,
      firebase: { sign_in_provider: token === "bearer" ? "custom" : "phone" },
    };
  });
  t.mock.method(auth, "getUser", async () => ({ uid, phoneNumber: phone, disabled }));
  const identity = { disable: async () => { disabled = true; }, delete: async () => {} };
  const media = { purgeObject: async () => assert.fail("No media belongs to this account") };
  try {
    await prisma.users.create({ data: { id: uid, phone, name: "Phone-only fixture" } });
    const {digest}=await import("../src/services/whatsapp/verification.js");
    Object.assign(process.env,{WHATSAPP_ENABLED:"true",WHATSAPP_BUSINESS_ACCOUNT_ID:"1001",WHATSAPP_PHONE_NUMBER_ID:"2002",
      WHATSAPP_REVERSE_VERIFICATION_ENABLED:"true",PHONE_VERIFICATION_PROVIDER:"whatsapp_reverse",WHATSAPP_BUSINESS_PHONE_NUMBER:"+201094096834",
      WHATSAPP_VERIFICATION_SECRET:randomUUID(),WHATSAPP_WEBHOOK_VERIFY_TOKEN:randomUUID(),WHATSAPP_APP_SECRET:randomUUID()});
    const verified=async(purpose:string)=>{
      const id=randomUUID(),token=id+"."+randomUUID().replaceAll("-","")+"12345678901";
      await prisma.whatsapp_challenges.create({data:{id,phone,actor:purpose==="delete"?uid:null,purpose,
        code_hash:digest("code",id),session_hash:digest("session-proof",token),expires_at:new Date(Date.now()+60000),verified_at:new Date(),state:"VERIFIED"}});
      return token;
    };
    const proof=await verified("delete");
    await withApi(app, async base => {
      const remove = (token: string) => fetch(base + "/api/users/cuser", {
        method: "DELETE", headers: { Authorization: "Bearer bearer", "Content-Type": "application/json" },
        body: JSON.stringify({ phoneVerificationToken: token }),
      });
      assert.equal((await remove("stale")).status, 403);
      assert.equal((await remove(proof)).status, 202);
      await processAccountDeletions(identity, media);
      assert.equal(disabled, true);
      const signUp = await fetch(base + "/api/auth/signup", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ phone, name: "Phone-only fixture", password: "NewPass1!", phoneVerificationToken: await verified("signup") }),
      });
      assert.equal(signUp.status, 409);
      assert.equal((await signUp.json()).code, "ACCOUNT_DELETION_IN_PROGRESS");
      assert.equal((await remove(proof)).status, 202);
    });
    await prisma.account_deletions.update({ where: { account_key: accountKey }, data: { requested_at: new Date(0) } });
    await processAccountDeletions(identity, media);
    const row = await prisma.users.findUniqueOrThrow({ where: { id: uid } });
    assert.equal(row.status, "deleted");
    assert.equal(row.phone, null);
    assert.ok(row.deleted_at);
    assert.ok(await prisma.users.count({ where: { status: "deleted", phone: null } }) >= 2);
  } finally {
    await deleteApp(appIdentity);
    await prisma.$disconnect();
  }
});
