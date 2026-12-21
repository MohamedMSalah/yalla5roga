import { createHmac, randomBytes } from "node:crypto";
import { increment } from "../../monitoring/metrics.js";
import type { RoutingPoint, RoutingProfile } from "../../types/routing/routing-provider.js";

const secret = randomBytes(32);

export const profileKey = ({ mode, costingOptions, departure }: RoutingProfile) => JSON.stringify([
  mode, Object.entries(costingOptions ?? {}).sort(([a], [b]) => a.localeCompare(b)), departure?.localDateTime ?? null,
]);

export function routingKey(operation: string, scope: string, graphVersion: string, profile: RoutingProfile,
  a: RoutingPoint, b?: RoutingPoint) {
  return createHmac("sha256", secret).update(JSON.stringify([
    operation, scope, graphVersion, profileKey(profile), a.latitude, a.longitude, b?.latitude, b?.longitude,
  ])).digest("hex");
}

type Entry<T> = { value: T; expiresAt: number; timer: NodeJS.Timeout };
type Job<T> = { controller: AbortController; waiters: number; result: Promise<ReadonlyMap<string, T>> };

export class RoutingCacheService<T> {
  private readonly entries = new Map<string, Entry<T>>();
  private readonly running = new Map<string, Job<T>>();

  constructor(private readonly ttlMs: number, private readonly maxEntries: number,
    private readonly cacheable: (value: T) => boolean, private readonly layer = "routing") {}

  private evict(key: string) {
    const entry = this.entries.get(key);
    if (entry) clearTimeout(entry.timer);
    this.entries.delete(key);
  }

  async resolve(keys: readonly string[], load: (keys: string[], signal: AbortSignal) => Promise<ReadonlyMap<string, T>>,
    signal?: AbortSignal, reuseUntil = Infinity): Promise<ReadonlyMap<string, T>> {
    signal?.throwIfAborted();
    const output = new Map<string, T>();
    const pending = new Map<Job<T>, string[]>();
    const missing: string[] = [];
    const now = Date.now();
    for (const key of new Set(keys)) {
      const entry = this.entries.get(key);
      if (entry && now < Math.min(entry.expiresAt, reuseUntil)) {
        // Touch for LRU eviction without extending the original expiry.
        this.entries.delete(key);
        this.entries.set(key, entry);
        output.set(key, entry.value);
        increment("cache_operations_total", { layer: this.layer, status: "hit" });
        continue;
      }
      if (entry && now >= entry.expiresAt) this.evict(key);
      const job = this.running.get(key);
      if (job && !job.controller.signal.aborted) {
        increment("cache_operations_total", { layer: this.layer, status: "joined" });
        const list = pending.get(job) ?? [];
        list.push(key);
        pending.set(job, list);
      } else {
        missing.push(key);
        increment("cache_operations_total", { layer: this.layer, status: "miss" });
      }
    }
    if (missing.length) {
      const controller = new AbortController();
      const job: Job<T> = { controller, waiters: 0, result: Promise.resolve().then(async () => {
        try {
          controller.signal.throwIfAborted();
          const results = await load(missing, controller.signal);
          if (!controller.signal.aborted) {
            const expiresAt = Math.min(Date.now() + this.ttlMs, reuseUntil);
            if (expiresAt > Date.now()) {
              for (const [key, value] of results) {
                if (!this.cacheable(value)) continue;
                this.evict(key);
                const timer = setTimeout(() => this.evict(key), expiresAt - Date.now()).unref();
                this.entries.set(key, { value, expiresAt, timer });
                if (this.entries.size > this.maxEntries) this.evict(this.entries.keys().next().value!);
              }
            }
          }
          return results;
        } finally {
          for (const key of missing) if (this.running.get(key) === job) this.running.delete(key);
        }
      }) };
      for (const key of missing) this.running.set(key, job);
      pending.set(job, missing);
    }
    await Promise.all([...pending].map(async ([job, jobKeys]) => {
      job.waiters++;
      let cancel: (() => void) | undefined;
      try {
        const result = signal ? await Promise.race([job.result, new Promise<never>((_, reject) => {
          cancel = () => reject(signal.reason);
          signal.addEventListener("abort", cancel, { once: true });
          if (signal.aborted) cancel();
        })]) : await job.result;
        for (const key of jobKeys) output.set(key, result.get(key)!);
      } finally {
        if (cancel) signal?.removeEventListener("abort", cancel);
        if (--job.waiters === 0) job.controller.abort();
      }
    }));
    return output;
  }
}
