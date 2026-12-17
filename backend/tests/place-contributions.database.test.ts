import { test } from "node:test";
import assert from "node:assert/strict";
import { randomInt, randomUUID } from "node:crypto";
import express from "express";
import { isolatedDatabase } from "./support/isolated-database.js";
import { prisma } from "../src/config/database.js";
import { swaggerSpec } from "../src/config/swagger.js";
import { createAuthMiddleware } from "../src/middleware/auth.middleware.js";
import { errorMiddleware } from "../src/middleware/error.middleware.js";
import { createContributionRoutes } from "../src/routes/places/place.contribution.routes.js";
import { responseAssertion, withApi, type OpenApi } from "./support/http-fixture.js";

const enabled = isolatedDatabase && new URL(process.env.DATABASE_URL!).pathname === "/yalla_test_contributions";
test("private, rate-limited place evidence and one audited moderator decision", { skip: !enabled }, async t => {
  const [author, reviewer, other] = [randomUUID(), randomUUID(), randomUUID()];
  const actors = [author, reviewer, other];
  const branches = await prisma.$queryRaw<{id:string; category_id:string}[]>`
    SELECT id, category_id FROM discoverable_places ORDER BY id LIMIT 8`;
  assert.equal(branches.length, 8);
  const digest = () => prisma.$queryRaw`SELECT md5(string_agg(p::text, '' ORDER BY id)) AS digest FROM places p`;
  const before = await digest();
  await prisma.users.createMany({ data: actors.map(id => ({ id, name: "Test contributor", phone: "+1555" + randomInt(1000000,9999999) })) });
  t.after(async () => {
    delete process.env.PLACES_CURATOR_UIDS;
    // Erased identities are permanent, even on disposable databases.
    await prisma.users.deleteMany({ where: { id: { in: actors }, status: "active" } });
    await prisma.$disconnect();
  });
  const app = express();
  app.use(express.json());
  app.get("/api-docs/openapi.json", (_req, res) => res.json(swaggerSpec));
  app.use("/api/places", createContributionRoutes(createAuthMiddleware(async uid => ({ uid }))));
  app.use(errorMiddleware);
  const path = "/api/places/contributions";
  const placeId = branches[0].id;
  const details = "Observed by the test submitter";
  const newPlace = { kind: "new_place", ownerClaim: true, name: "Sample", categoryId: branches[0].category_id,
    latitude: 30, longitude: 31, details };
  await withApi(app, async base => {
    const spec = await (await fetch(base + "/api-docs/openapi.json")).json() as OpenApi;
    const request = async (uid: string, suffix = "", body?: object, status = 200) => {
      const method = body ? suffix.endsWith("/decision") ? "PATCH" : "POST" : "GET";
      const response = await fetch(base + path + suffix, { method, headers: { "Content-Type": "application/json",
        ...(uid && { Authorization: "Bearer " + uid }) }, body: JSON.stringify(body) });
      const result = await response.json();
      assert.equal(response.status, status, result.message);
      assert.equal(response.headers.get("cache-control"), "private, no-store");
      const template = method === "PATCH" ? "/{id}/decision" : suffix.split("?")[0];
      responseAssertion(spec, spec.paths[path + template][method.toLowerCase()], status, "application/json", result);
      return result.data;
    };
    await request("", "", newPlace, 401);
    await request(author, "/queue", undefined, 403);
    await request(author, "", { ...newPlace, status: "approved" }, 400);
    await request(author, "", { ...newPlace, latitude: 99 }, 400);
    await request(author, "", { kind: "duplicate", placeId, duplicateOf: placeId, details }, 400);
    await request(author, "", { kind: "closed", placeId: randomUUID(), details }, 404);
    const pending = await request(author, "", newPlace);
    assert.equal(pending.status, "pending");
    await request(author, "", { ...newPlace, name: "SAMPLE!", ownerClaim: false }, 409);
    for (const kind of ["correction", "prohibited", "closed"]) await request(author, "", { kind, placeId, details });
    await request(author, "", { kind: "duplicate", placeId, duplicateOf: branches[1].id, details });
    await request(author, "", { kind: "duplicate", placeId: branches[1].id, duplicateOf: placeId, details }, 409);
    assert.equal((await request(other)).items.length, 0);
    const page = await request(author, "?limit=2");
    assert.equal(page.items.length, 2);
    assert.equal((await request(author, "?cursor=" + page.nextCursor)).items.length, 3);
    const decisionPath = "/" + pending.id + "/decision";
    const decision = { status: "approved", reason: "Ready for independent verification" };
    await request(author, decisionPath, decision, 403);
    process.env.PLACES_CURATOR_UIDS = [author,reviewer,other].join(",");
    await request(author, decisionPath, decision, 409);
    const queue = await request(reviewer, "/queue");
    assert.ok(queue.items.some((row: {id:string}) => row.id === pending.id));
    const responses = await Promise.all([reviewer, other].map(uid => fetch(base + path + decisionPath, {
      method: "PATCH", headers: { Authorization: "Bearer " + uid, "Content-Type": "application/json" },
      body: JSON.stringify(decision) })));
    assert.deepEqual(responses.map(row => row.status).sort(), [200,409]);
    const [audit] = await prisma.$queryRaw<{reviewed_by:string; reason:string}[]>`
      SELECT reviewed_by,reason FROM place_contributions WHERE id=${pending.id}::uuid AND reviewed_at IS NOT NULL`;
    assert.ok([reviewer, other].includes(audit.reviewed_by));
    assert.equal(audit.reason, decision.reason);
    await request(reviewer, "/" + page.items[1].id + "/decision", { ...decision, status: "rejected" });
    assert.equal((await request(author)).items[0].status, "approved");
    assert.ok(!JSON.stringify(await request(author)).includes(decision.reason));
    for (const branch of branches.slice(1,6)) await request(author, "", { kind: "closed", placeId: branch.id, details });
    await request(author, "", { kind: "closed", placeId: branches[7].id, details }, 429);
    assert.deepEqual(await digest(), before);
    await prisma.users.update({ where: { id: author }, data: { status: "deletion_pending" } });
    assert.equal((await request(author)).items.length, 0);
    await request(author, "", newPlace, 403);
  });
});
