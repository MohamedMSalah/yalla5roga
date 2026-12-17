import { readFile, statfs } from "node:fs/promises";
import { numberSetting, enabled, environment } from "./config.js";
import { report, pseudonym } from "./issues.js";
import { diagnostic } from "./tracing.js";
import { operationalSnapshot } from "./metrics.js";

const cooldown = numberSetting("OBS_ALERT_COOLDOWN_MIN", 60, 1, 1440) * 60000;
const last = new Map<string, number>();
const attempts = new Map<string, { since: number; count: number }>();
const threshold = numberSetting("OBS_AUTH_FAILURES_MINUTE", 20, 5, 10000);

function alarm(code: string) {
  if (Date.now() - (last.get(code) ?? 0) < cooldown) return;
  last.set(code, Date.now());
  report(new Error(), "operations", code, undefined, true);
}

export function observeLogin(endpoint: string, status: number, address?: string) {
  if (!address || !["/api/auth/login", "/api/auth/recovery/verify"].includes(endpoint)) return;
  const key = pseudonym(address);
  if (status < 400) {
    attempts.delete(key);
    return;
  }
  if (![400, 401, 429].includes(status)) return;
  const now = Date.now();
  let entry = attempts.get(key);
  if (!entry || now - entry.since >= 60000) {
    if (attempts.size >= 2048) attempts.delete(attempts.keys().next().value!);
    entry = { since: now, count: 0 };
    attempts.set(key, entry);
  }
  if (++entry.count >= threshold) alarm("repeated_login_failures");
}

let previousCpu: { time: number; usage: number } | undefined;
async function resources() {
  const fields: Record<string, number> = { nodeRss: process.memoryUsage.rss() };
  try {
    const disk = await statfs(process.env.OBS_DISK_PATH || ".");
    if (disk.blocks) fields.diskPercent = 100 * (1 - disk.bavail / disk.blocks);
  } catch {
    /* Optional mount. */
  }
  try {
    const read = (file: string) => readFile("/sys/fs/cgroup/" + file, "utf8");
    const [current, limit, cpu] = await Promise.all([
      read("memory.current"),
      read("memory.max"),
      read("cpu.stat"),
    ]);
    fields.containerBytes = Number(current);
    if (Number(limit) > 0) fields.memoryPercent = (100 * Number(current)) / Number(limit);
    const usage = Number(/usage_usec (\d+)/.exec(cpu)?.[1]);
    const time = performance.now();
    if (previousCpu && Number.isFinite(usage))
      fields.cpuPercent = (usage - previousCpu.usage) / (10 * (time - previousCpu.time));
    previousCpu = { time, usage };
  } catch {
    /* Not a cgroup v2 deployment. */
  }
  return fields;
}

let lastSample = { requests: 0, errors: 0, meetupFailures: 0, valhallaFailures: 0 };
let running = false;
export async function sampleHealth() {
  if (running) return;
  running = true;
  try {
    const current = operationalSnapshot();
    const requests = current.requests - lastSample.requests;
    const errorPercent = requests ? (100 * (current.errors - lastSample.errors)) / requests : 0;
    const meetupFailures = current.meetupFailures - lastSample.meetupFailures;
    const valhallaFailures = current.valhallaFailures - lastSample.valhallaFailures;
    lastSample = current;
    const usage = await resources();
    diagnostic({ requests, errorPercent, meetupFailures, valhallaFailures, ...current.gauges, ...usage });
    if (
      requests >= numberSetting("OBS_MIN_REQUESTS", 30, 1, 1e6) &&
      errorPercent >= numberSetting("OBS_ERROR_PERCENT", 5, 1, 100)
    )
      alarm("http_error_rate");
    if (meetupFailures >= numberSetting("OBS_MEETUP_FAILURES", 3, 1, 1000)) alarm("repeated_meetup_failures");
    if (valhallaFailures >= numberSetting("OBS_ROUTING_FAILURES", 3, 1, 1000)) alarm("valhalla_unavailable");
    if (usage.diskPercent >= numberSetting("OBS_DISK_PERCENT", 90, 1, 100)) alarm("disk_pressure");
    if (
      usage.memoryPercent >= numberSetting("OBS_MEMORY_PERCENT", 90, 1, 100) ||
      (usage.containerBytes ?? usage.nodeRss) >= numberSetting("OBS_MEMORY_MIB", 3072, 64, 1e6) * 1048576
    )
      alarm("memory_pressure");
  } catch {
    /* Lost sample, no retries on the API path. */
  } finally {
    running = false;
  }
}

export function startSignals() {
  if (!enabled || environment === "test") return;
  setInterval(() => void sampleHealth(), numberSetting("OBS_HEALTH_SECONDS", 300, 60, 3600) * 1000).unref();
}
