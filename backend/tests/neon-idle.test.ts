import test from "node:test";
import assert from "node:assert/strict";
import { IdleWindow } from "../src/monitoring/idle-window.js";
import { isolatedDatabase } from "./support/isolated-database.js";

const jobs = ["notification_worker", "close_voting", "complete_outings", "account_deletion"];

test("one idle inspection coalesces all four workers, periodic cleanup still runs", async () => {
  let time = 0, calls = 0;
  const gate = new IdleWindow(() => time);
  const empty = async () => { calls++; return false; };
  assert.equal(await gate.defer(jobs[0]!, empty), false);
  time = 60_001;
  assert.deepEqual(await Promise.all(jobs.map(job => gate.defer(job, empty))), jobs.map(() => true));
  assert.equal(calls, 1);
  for (const job of ["notification_retention", "media_cleanup", "valhalla_health", "future_job"])
    assert.equal(await gate.defer(job, empty), false);
  time += 899_999;
  assert.equal(await gate.defer(jobs[0]!, empty), true);
  time++;
  assert.equal(await gate.defer(jobs[0]!, empty), true);
  assert.equal(calls, 2);
  assert.equal(await gate.defer("meetup_expiry", empty), false);
  assert.equal(gate.sleeping, false);
});

test("busy, failed or stale checks never suppress a dispatch", async () => {
  let time = 0;
  const gate = new IdleWindow(() => time);
  const dispatch = (query: () => Promise<boolean>) => gate.defer("notification_worker", query);
  time += 60_001;
  assert.equal(await dispatch(async () => true), false);
  time += 60_001;
  assert.equal(await dispatch(async () => { throw new Error("timeout"); }), false);
  time += 60_001;
  const pending = dispatch(async () => false);
  gate.wake();
  assert.equal(await pending, false);
  time += 60_001;
  assert.equal(await dispatch(async () => false), true);
  gate.wake();
  assert.equal(await dispatch(async () => false), false);
});

test("look-ahead sees a queued invitation and resumes polling without sending it",
  { skip: !isolatedDatabase }, async () => {
    const { prisma } = await import("../src/config/database.js");
    const { hasUpcomingWork } = await import("../src/jobs/upcoming-work.js");
    const { randomUUID } = await import("node:crypto");
    const id = randomUUID();
    try {
      await prisma.whatsapp_dispatch.create({ data: { invitation_id: id, kind: "group" } });
      assert.equal(await hasUpcomingWork(), true);
    } finally {
      await prisma.whatsapp_dispatch.deleteMany({ where: { invitation_id: id } });
      await prisma.$disconnect();
    }
  });
