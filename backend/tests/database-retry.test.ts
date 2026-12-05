import assert from "node:assert/strict";
import { test } from "node:test";
import { retryDatabaseStartup } from "../src/config/database-retry.js";

test("startup resets a failed pool and retries transient errors with bounded jitter", async () => {
  let calls = 0;
  let resets = 0;
  const waits: number[] = [];
  const retries: Array<{ attempt: number; code: string; delayMs: number }> = [];
  const result = await retryDatabaseStartup(
    async () => {
      calls++;
      if (calls < 3) throw { code: calls === 1 ? "P1001" : "P1017" };
      return "ready";
    },
    async () => { resets++; },
    (attempt, code, delayMs) => retries.push({ attempt, code, delayMs }),
    async ms => { waits.push(ms); },
    () => 0.5,
  );
  assert.equal(result, "ready");
  assert.equal(calls, 3);
  assert.equal(resets, 2);
  assert.deepEqual(waits, [625, 1125]);
  assert.deepEqual(retries, [
    { attempt: 1, code: "P1001", delayMs: 625 },
    { attempt: 2, code: "P1017", delayMs: 1125 },
  ]);
});

test("startup does not retry a failed migration readiness guard", async () => {
  const failure = { code: "P2010" };
  let resets = 0;
  await assert.rejects(
    retryDatabaseStartup(
      async () => { throw failure; },
      async () => { resets++; },
      () => { throw new Error("unexpected retry"); },
    ),
    error => error === failure,
  );
  assert.equal(resets, 0);
});
