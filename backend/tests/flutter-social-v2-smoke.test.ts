import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomInt, randomUUID } from "node:crypto";
import { once } from "node:events";
import { test } from "node:test";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth, type DecodedIdToken } from "firebase-admin/auth";
import { prisma } from "../src/config/database.js";
import { UnauthorizedError } from "../src/utils/errors.js";
import { withApi } from "./support/http-fixture.js";
import { futureSchedule, seedOutingGroup } from "./support/outing-v2-fixtures.js";

test("Flutter social requests reach the V2 database through Express", {
  skip: process.env.RUN_FLUTTER_V2_SMOKE !== "1",
  // This fixture also starts Flutter's compiler and builds the host test kernel.
  timeout: 240_000,
}, async t => {
  assert.ok(isolatedDatabase, "Configure YALLA_TEST_DATABASE_URL for the smoke fixture");
  assert.equal(new URL(process.env.DATABASE_URL!).pathname, "/yalla_test_flutter_smoke");
  const app = (await import("../src/app.js")).default;
  const projectId = "demo-yalla-flutter-smoke";
  const firebase = initializeApp({ projectId });
  const owner = `flutter-smoke-owner-${randomUUID()}`;
  const member = `flutter-smoke-member-${randomUUID()}`;
  const ownerToken = randomUUID();
  const memberToken = randomUUID();
  const actors = new Map([[ownerToken, owner], [memberToken, member]]);
  t.mock.method(getAuth(firebase), "verifyIdToken", async (token: string): Promise<DecodedIdToken> => {
    const uid = actors.get(token);
    if (!uid) throw new UnauthorizedError();
    const seconds = Math.floor(Date.now() / 1000);
    return {
      uid, sub: uid, aud: projectId, iss: `https://securetoken.google.com/${projectId}`,
      auth_time: seconds, iat: seconds, exp: seconds + 3600,
      firebase: { sign_in_provider: "custom", identities: {} },
    };
  });
  let groupId: string | undefined;
  try {
    await prisma.$queryRaw`SELECT PostGIS_Version()`;
    await prisma.users.createMany({ data: [
      { id: owner, name: "Smoke owner", phone: `+2010${randomInt(10_000_000, 99_999_999)}` },
      { id: member, name: "Smoke member", phone: `+2011${randomInt(10_000_000, 99_999_999)}` },
    ] });
    groupId = (await seedOutingGroup(prisma, "Flutter smoke group", owner, [member])).id;
    await withApi(app, async base => {
      const response = await fetch(`${base}/api/outings`, {
        method: "POST",
        headers: { Authorization: `Bearer ${ownerToken}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          title: "Flutter smoke outing", group_id: groupId, scheduled_at: futureSchedule().toISOString(),
          create_request_key: randomUUID(), vote_deadline_hours: 2,
          initial_vote_options: [
            { label: "Smoke option one", latitude: 30, longitude: 31 },
            { label: "Smoke option two", latitude: 30.01, longitude: 31.01 },
          ],
        }),
        signal: AbortSignal.timeout(10_000),
      });
      const payload = await response.json();
      assert.equal(response.status, 201, JSON.stringify(payload));
      const outingId = payload.data.id;
      assert.equal(typeof outingId, "string");
      const flutterArgs = ["--no-version-check", "test", "--no-pub", "--reporter", "expanded", "tool/social_v2_smoke_test.dart"];
      const windows = process.platform === "win32";
      const child = spawn(windows ? "cmd.exe" : "flutter", windows ? ["/d", "/c", "flutter", ...flutterArgs] : flutterArgs, {
        cwd: new URL("../../flutter/", import.meta.url),
        env: { ...process.env, DATABASE_URL: "", DIRECT_URL: "", YALLA_TEST_DATABASE_URL: "",
          YALLA_SMOKE_API_ORIGIN: base, YALLA_SMOKE_MEMBER_TOKEN: memberToken,
          YALLA_SMOKE_MEMBER_ID: member, YALLA_SMOKE_GROUP_ID: groupId, YALLA_SMOKE_OUTING_ID: outingId },
        signal: t.signal,
        stdio: "inherit",
      });
      const [code] = await once(child, "exit");
      assert.equal(code, 0, "Flutter smoke test failed");

      const votes = await prisma.outing_votes.findMany({ where: { outing_id: outingId, user_id: member } });
      assert.equal(votes.length, 1);
      assert.equal(votes[0].round_number, 1);
      const participantKey = { outing_id: outingId, user_id: member };
      const attendance = await prisma.outing_attendance.findUniqueOrThrow({ where: { outing_id_user_id: participantKey } });
      assert.equal(attendance.status, "maybe");
      assert.equal(await prisma.outing_arrivals.count({ where: participantKey }), 0);
      assert.equal(await prisma.chat_messages.count({ where: { outing_id: outingId, sender_id: member, text: "Flutter loopback smoke" } }), 1);
      assert.equal(await prisma.chat_reads.count({ where: participantKey }), 1);
    });
  } finally {
    if (groupId) {
      await prisma.outings.deleteMany({ where: { group_id: groupId } });
      await prisma.groups.deleteMany({ where: { id: groupId } });
    }
    await prisma.users.deleteMany({ where: { id: { in: [owner, member] } } });
    await deleteApp(firebase);
    await prisma.$disconnect();
  }
});
