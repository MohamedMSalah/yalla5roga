import assert from "node:assert/strict";
import { test } from "node:test";
import { runCatalogSchedule } from "../src/services/places/sync-schedule.js";

test("the catalog schedule retries failures after the interval and never overlaps a run", async () => {
  const events: string[] = [];
  const stop = new AbortController();
  let calls = 0;
  await runCatalogSchedule({ signal: stop.signal, seconds: 1,
    async run() {
      events.push("start");
      if (calls++ === 0) throw new Error("test outage");
      events.push("finish");
      stop.abort();
    },
    report: error => { events.push(String(error)); },
    async delay(ms) { assert.equal(ms, 1000); events.push("interval"); },
  });
  assert.deepEqual(events, ["start", "Error: test outage", "interval", "start", "finish"]);
});
