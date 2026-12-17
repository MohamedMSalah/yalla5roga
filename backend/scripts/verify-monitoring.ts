import "../tests/support/isolated-database.js";
import assert from "node:assert/strict";
import { trace } from "@opentelemetry/api";
import { randomBytes } from "node:crypto";
import { readEnvironment } from "../../scripts/environment.mjs";
import { withApi } from "../tests/support/http-fixture.js";

if (!process.argv.includes("--send-test-events")) throw new Error("Explicit Cloud smoke opt-in required");
process.env.DATABASE_URL = "postgresql://fixture@127.0.0.1:1/yalla_test";
process.env.SENTRY_BACKEND_DSN = readEnvironment("device").SENTRY_BACKEND_DSN;
process.env.SENTRY_TRACE_RATE = "1";
process.env.SENTRY_DEDUP_SECONDS = "0";
process.env.LOG_LEVEL = "info";
const { default: app } = await import("../src/app.js");
const { default: routes } = await import("../src/routes/index.js");
const { stage } = await import("../src/monitoring/issues.js");
const { activeIds } = await import("../src/monitoring/tracing.js");
const Sentry = await import("@sentry/node");
const traceId = randomBytes(16).toString("hex");
routes.get("/_fixture", async (_req, _res, next) => {
  try {
    assert.equal(activeIds().traceId, traceId);
    assert.equal(trace.getActiveSpan()?.spanContext().traceId, traceId);
    await stage("candidate_ranking", () => {
      throw new TypeError("isolated fixture");
    });
  } catch (e) {
    next(e);
  }
});
await withApi(app, async (base) => {
  if (process.argv.includes("--flutter")) {
    const { spawn } = await import("node:child_process");
    const { once } = await import("node:events");
    const dsn = readEnvironment("device").SENTRY_FLUTTER_DSN;
    assert.match(dsn, /^https:\/\/[a-f0-9]+@o\d+\.ingest(?:\.[a-z]+)?\.sentry\.io\/\d+$/);
    const args = [
      "--suppress-analytics",
      "test",
      "--no-pub",
      "--dart-define=OBS_CLOUD_SMOKE=true",
      "--dart-define=OBS_LOOPBACK_PORT=" + new URL(base).port,
      "--dart-define=SENTRY_FLUTTER_DSN=" + dsn,
      "test/core/network/monitoring_cloud_test.dart",
    ];
    const windows = process.platform === "win32";
    const child = spawn(windows ? "cmd.exe" : "flutter", windows ? ["/d", "/c", "flutter", ...args] : args, {
      cwd: "../flutter",
      stdio: "inherit",
      windowsHide: true,
    });
    const [exit] = await once(child, "exit");
    assert.equal(exit, 0);
    const { sampleHealth } = await import("../src/monitoring/signals.js");
    await sampleHealth();
    return;
  }
  assert.equal((await fetch(base + "/")).status, 200);
  for (let i = 0; i < 2; i++) {
    const res = await fetch(base + "/_fixture", {
      headers: { "sentry-trace": traceId + "-" + randomBytes(8).toString("hex") + "-1" },
    });
    assert.equal(res.status, 500);
    assert.ok(res.headers.get("x-request-id"));
    assert.doesNotMatch(await res.text(), /fixture|stack/);
  }
  assert.equal((await fetch(base + "/health")).status, 500);
});
assert.ok(await Sentry.close(10000));
