import { AsyncLocalStorage } from "node:async_hooks";
import type { RequestHandler } from "express";
import { increment } from "../monitoring/metrics.js";
import { isolatedTestTarget } from "../monitoring/config.js";

export const workloadOwner = new AsyncLocalStorage<string>();
const defaults = {
  rest: [300, 80], discovery: [120, 30], route: [60, 12], matrix: [30, 8],
  isochrone: [12, 4], meetup: [18, 5], session: [60, 24], socket: [720, 120],
} as const;
type Kind = keyof typeof defaults;
function setting(key: string, fallback: number) {
  const n = Number(process.env[key]);
  return Number.isSafeInteger(n) && n > 0 ? n : fallback * (isolatedTestTarget ? 200 : 1);
}

export class WorkloadBudget {
  private readonly buckets = new Map<string, { tokens: number; at: number; expires: number }>();
  private sweep = 0;

  retry(kind: Kind, owner: string, now = Date.now()) {
    const prefix = "RATE_" + kind.toUpperCase();
    const rate = setting(prefix + "_PER_MINUTE", defaults[kind][0]) / 60000;
    const burst = setting(prefix + "_BURST", defaults[kind][1]);
    if (now >= this.sweep) {
      for (const [key, bucket] of this.buckets) if (bucket.expires <= now) this.buckets.delete(key);
      this.sweep = now + 15000;
    }
    const key = kind + ":" + owner;
    const old = this.buckets.get(key);
    if (!old && this.buckets.size >= 50000) return 15;
    const tokens = old ? Math.min(burst, old.tokens + Math.max(0, now - old.at) * rate) : burst;
    if (tokens < 1) return Math.ceil((1 - tokens) / rate / 1000);
    this.buckets.set(key, { tokens: tokens - 1, at: now, expires: now + Math.ceil(burst / rate) });
    return 0;
  }
}

export const workloads = new WorkloadBudget();
export function classify(path: string, method: string): Kind {
  if (/\/(isochrones?|reachable-area)\/?$/.test(path)) return "isochrone";
  if (/\/(matrix|transportation)\/?$/.test(path)) return "matrix";
  if (/\/(route|my-route)\/?$/.test(path)) return "route";
  if (method === "POST" && path.startsWith("/smart-meetups/") &&
      /\/(calculate|refresh|searches|restart|more)\/?$/.test(path)) return "meetup";
  return /^\/(places|place-brands|catalog)(\/|$)/.test(path) ? "discovery" : "rest";
}

export const workloadLimit: RequestHandler = (req, res, next) => {
  const owner = req.user ? "user:" + req.user.uid : "ip:" + (req.ip ?? req.socket.remoteAddress);
  const path = req.path.toLowerCase();
  const kind = classify(path, req.method);
  const retry = workloads.retry(kind, owner) ||
    (kind === "meetup" && workloads.retry("session", path.split("/")[2]));
  if (retry) {
    increment("workload_rejected_total", { kind });
    res.setHeader("Retry-After", String(retry));
    res.status(429).json({ success: false, code: "RATE_LIMITED", message: "Too many requests. Try again later." });
    return;
  }
  workloadOwner.run(owner, next);
};
