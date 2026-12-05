import assert from "node:assert/strict";
import { test } from "node:test";
import { databaseHealth, recordDatabaseReady } from "../src/monitoring/health.js";

test("required startup reads seed readiness without an immediate probe", async () => {
  recordDatabaseReady();
  const status = await databaseHealth();
  assert.equal(status.available, true);
  assert.ok(status.checkedAt);
  assert.equal(status.latencyMs, undefined);
});
