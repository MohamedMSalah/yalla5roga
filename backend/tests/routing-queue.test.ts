import { test } from "node:test";
import assert from "node:assert/strict";
import { monitoredQueue, QueueFull, RoutingQueue } from "../src/services/routing/routing-queue.js";
import { metricsText } from "../src/monitoring/metrics.js";
import { classify, WorkloadBudget } from "../src/middleware/workload.js";

test("reserve foreground capacity, cancel waiting work and enforce backpressure", async () => {
  const queue = new RoutingQueue(2, 1);
  const signal = AbortSignal.timeout(5000);
  const finish = await queue.acquire("isochrone", "a", signal);
  const cancel = new AbortController();
  const waiting = queue.acquire("sources_to_targets", "b", cancel.signal);
  assert.equal(queue.depth, 1);
  await assert.rejects(queue.acquire("isochrone", "c", signal), QueueFull);
  const done = await queue.acquire("route", "a", signal);
  cancel.abort();
  await assert.rejects(waiting, { name: "AbortError" });
  assert.equal(queue.active, 2);
  assert.equal(queue.depth, 0);
  finish(); done(); done();
  assert.equal(queue.active, 0);
});

test("parent and provider queue gauges remain distinct in a single scrape", async () => {
  const parent = monitoredQueue("meetup", 1);
  const child = monitoredQueue("valhalla", 1);
  const signal = AbortSignal.timeout(2000);
  const release = await parent.acquire("meetup", "a", signal);
  const next = parent.acquire("meetup", "b", signal);
  const scrape = metricsText();
  assert.match(scrape, /yalla_meetup_queue_active\{[^}]*\} 1\n/);
  assert.match(scrape, /yalla_meetup_queue_waiting\{[^}]*\} 1\n/);
  assert.match(scrape, /yalla_valhalla_queue_active\{[^}]*\} 0\n/);
  assert.equal(child.depth, 0);
  release();
  (await next)();
});

test("new users can overtake a burst without starving the first user", async () => {
  const queue = new RoutingQueue(1);
  const signal = AbortSignal.timeout(2000);
  const release = await queue.acquire("route", "a", signal);
  const order: string[] = [];
  const requests = ["a", "b", "a"].map(async owner => {
    const finish = await queue.acquire("route", owner, signal);
    order.push(owner);
    finish();
  });
  release();
  await Promise.all(requests);
  assert.deepEqual(order, ["b", "a", "a"]);
});

test("burst limits isolate users and workloads and give whole-second retry guidance", () => {
  assert.equal(classify("/smart-meetups/id/searches/restart", "POST"), "meetup");
  assert.equal(classify("/smart-meetups/id/searches/current", "GET"), "rest");
  assert.equal(classify("/smart-meetups/id/recommendations/x/transportation", "GET"), "matrix");
  const budget = new WorkloadBudget();
  process.env.RATE_MEETUP_BURST = "2";
  process.env.RATE_MEETUP_PER_MINUTE = "12";
  for (const time of [0, 0]) assert.equal(budget.retry("meetup", "a", time), 0);
  assert.equal(budget.retry("meetup", "a", 100), 5);
  assert.equal(budget.retry("rest", "a", 100), 0);
  assert.equal(budget.retry("meetup", "b", 100), 0);
  assert.equal(budget.retry("meetup", "a", 5000), 0);
});
