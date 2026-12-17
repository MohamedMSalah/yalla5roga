import { requestContext } from "./context.js";
import { randomUUID } from "node:crypto";
import { span } from "./tracing.js";
import { report } from "./issues.js";
import { collect, increment, observe } from "./metrics.js";
import { performance } from "node:perf_hooks";

const jobs = new Map<string, { running: boolean; lastSuccess: number; failed: boolean }>();
collect("jobs", () => ({
  jobs_running: [...jobs.values()].filter(job => job.running).length,
  jobs_failed: [...jobs.values()].filter(job => job.failed).length,
}));

export function jobHealth() {
  return Object.fromEntries(jobs);
}

export function scheduleJob(name: string, intervalMs: number, task: () => Promise<void>, options?: { maxRetryIntervalMs: number }) {
  const state = { running: false, lastSuccess: 0, failed: false };
  jobs.set(name, state);
  let inFlight = Promise.resolve();
  let failures = 0;
  let nextAttemptAt = 0;
  const trigger = () => {
    if (state.running || performance.now() < nextAttemptAt) return;
    state.running = true;
    const start = performance.now();
    inFlight = requestContext.run({active:true, job:name, requestId:randomUUID(), dbCalls:0, dbErrors:0, dbMs:0, dbSlow:0,
      dbOperations:new Map()}, () => span("job",name,async () => {
      try { await task(); }
      catch (error) { report(error,"job",name); throw error; }
    })).then(() => {
      state.lastSuccess = Date.now();
      state.failed = false;
      failures = 0;
      nextAttemptAt = 0;
    }).catch(() => {
      state.failed = true;
      if (options) {
        const multiplier = 2 ** Math.min(++failures, 12);
        nextAttemptAt = start + Math.min(intervalMs * multiplier, options.maxRetryIntervalMs);
      }
    }).finally(() => {
      state.running = false;
      const labels = { job: name, result: state.failed ? "error" : "ok" };
      increment("job_runs_total", labels);
      observe("job_duration_seconds", (performance.now() - start) / 1000, labels);
    });
  };
  trigger();
  const timer = setInterval(trigger, intervalMs);
  timer.unref();
  return async () => {
    clearInterval(timer);
    await inFlight;
  };
}
