import "./support/isolated-database.js";
import assert from "node:assert/strict";
import { test } from "node:test";
import { describe, stage } from "../src/monitoring/issues.js";
import { allowIssue, parent } from "../src/monitoring/tracing.js";
import { metricsText } from "../src/monitoring/metrics.js";

test("fingerprints preserve code sites and omit payloads", () => {
  function fixture(method: string, line: number) {
    const e = new TypeError("token chat password gps otp 123456");
    e.stack = e.message + "\n    at " + method + " (/private/src/example.ts:" + line + ":5)";
    return describe(e, "socket", "join");
  }
  const first = fixture("first", 1);
  assert.equal(first.issueKey, fixture("first", 200).issueKey);
  assert.notEqual(first.issueKey, fixture("other", 1).issueKey);
  assert.doesNotMatch(JSON.stringify(first), /token|chat|password|gps|otp|123456|private/);
  assert.ok(allowIssue(first.issueKey, 100));
  assert.ok(!allowIssue(first.issueKey, 101));
  assert.ok(allowIssue(first.issueKey, 60101));
});

test("accept strict trace context without sampling override", () => {
  const id = "a".repeat(32) + "-" + "b".repeat(16);
  assert.equal(parent("00-" + id + "-01"), id);
  assert.equal(parent(id + "-0"), id);
  for (const input of ["0".repeat(32) + "-" + "b".repeat(16) + "-1", id + "-1,baggage", id + "-invalid"])
    assert.equal(parent(input), undefined);
});

test("retain the original exception and record exact stage", async () => {
  const error = new TypeError();
  await assert.rejects(
    stage("candidate_ranking", () => {
      throw error;
    }),
    (e) => e === error,
  );
  assert.match(metricsText(), /stage="candidate_ranking",result="failure"/);
});

test("unavailable monitoring cannot affect delivery or leak inputs", async () => {
  const { initializeTracing } = await import("../src/monitoring/tracing.js");
  const { withApi } = await import("./support/http-fixture.js");
  const { requestMonitoring } = await import("../src/monitoring/http.js");
  const { registeredRoutes } = await import("../src/monitoring/routes.js");
  const { errorMiddleware } = await import("../src/middleware/error.middleware.js");
  const { default: express } = await import("express");
  const sentry = await import("@sentry/node");
  const sent: string[] = [];
  initializeTracing("https://abc@o1.ingest.sentry.io/1", () => ({
    send: async (envelope) => {
      sent.push(JSON.stringify(envelope));
      throw new Error("offline");
    },
    flush: async () => false,
  }));
  const app = express();
  app.use(requestMonitoring(() => routes));
  app.get("/example/:id", () => {
    throw new Error("privatePayload");
  });
  app.get("/live", (_req, res) => res.json({ ok: true }));
  app.use(errorMiddleware);
  const routes = registeredRoutes(app);
  await withApi(app, async (base) => {
    const res = await fetch(base + "/example/privatePath?secret=privateQuery", {
      headers: { authorization: "Bearer privateCredential", cookie: "session=privateCookie" },
    });
    assert.equal(res.status, 500);
    assert.doesNotMatch(await res.text(), /privatePayload|stack/);
    assert.equal((await fetch(base + "/live")).status, 200);
    await sentry.flush(500);
    assert.ok(sent.some((item) => item.includes(res.headers.get("x-request-id")!)));
    assert.doesNotMatch(
      sent.join(""),
      /privatePayload|privateCredential|privateQuery|privateCookie|privatePath/,
    );
  });
  await sentry.close(200);
});
