import { setTimeout as delay } from "node:timers/promises";
import { CatalogImageResponseError } from "../media/catalog-image-source.js";
import { ValidationError } from "../../utils/errors.js";

const maxJsonBytes = 512 * 1024;
const userAgent = "Yalla5roga-Places/2.0 (https://github.com/MohamedMSalah/yalla5roga)";

export class EnrichmentBudgetReached extends Error {}

class ProviderResponseError extends Error {
  constructor(readonly status: number, readonly retryAfter: string | null) { super(`HTTP ${status}`); }
}

export class PlaceEnrichmentClient {
  private nextRequest = new Map<string, number>();
  private deferred = new Set<string>();
  private requests = 0;
  private retries = 0;
  private cacheHits = 0;
  private pending = Promise.resolve();
  private readonly cache = new Map<string, unknown>();

  constructor(private readonly limit: number, private readonly signal?: AbortSignal) {
    if (!Number.isSafeInteger(limit) || limit < 0) throw new Error("Invalid place enrichment request limit");
  }

  metrics() { return { requests: this.requests, retries: this.retries, cache_hits: this.cacheHits, request_limit: this.limit }; }

  async json(url: URL, beforeDecode: { interval?: number; init?: RequestInit } = {}): Promise<unknown> {
    const { interval = 1000, init } = beforeDecode;
    const key = `${url.href}\n${String(init?.body ?? "")}`;
    return this.cached(key, () => this.request(url.hostname, interval, async signal => {
      const response = await fetch(url, { ...init, signal, redirect: "error",
        headers: new Headers({ Accept: "application/json", "User-Agent": userAgent,
          ...(init?.body ? { "Content-Type": "application/x-www-form-urlencoded" } : {}) }) });
      if (!response.ok || !response.body ||
          !response.headers.get("content-type")?.toLowerCase().includes("application/json") ||
          Number(response.headers.get("content-length")) > maxJsonBytes) {
        await response.body?.cancel();
        throw new ProviderResponseError(response.status, response.headers.get("retry-after"));
      }
      const reader = response.body.getReader();
      const chunks: Buffer[] = [];
      let size = 0;
      try {
        while (true) {
          const { value, done } = await reader.read();
          if (done) break;
          size += value.byteLength;
          if (size > maxJsonBytes) throw new Error("Provider response exceeds byte limit");
          chunks.push(Buffer.from(value));
        }
        const payload: unknown = JSON.parse(Buffer.concat(chunks).toString("utf8"));
        if (payload && typeof payload === "object" && "error" in payload && payload.error &&
            typeof payload.error === "object" && "code" in payload.error && payload.error.code === "maxlag") {
          throw new ProviderResponseError(503, response.headers.get("retry-after"));
        }
        return payload;
      } finally { await reader.cancel().catch(() => undefined); }
    }));
  }

  async cached<T>(key: string, read: () => Promise<T>): Promise<T> {
    if (this.cache.has(key)) {
      this.cacheHits++;
      return this.cache.get(key) as T;
    }
    const value = await read();
    if (this.cache.size >= 80) this.cache.delete(this.cache.keys().next().value!);
    this.cache.set(key, value);
    return value;
  }

  async request<T>(bucket: string, intervalMs: number, send: (signal: AbortSignal) => Promise<T>): Promise<T> {
    const result = this.pending.then(() => this.performRequest(bucket, intervalMs, send));
    this.pending = result.then(() => undefined, () => undefined);
    return result;
  }

  private async performRequest<T>(bucket: string, intervalMs: number, send: (signal: AbortSignal) => Promise<T>): Promise<T> {
    for (let attempt = 0; ; attempt++) {
      this.signal?.throwIfAborted();
      if (this.requests >= this.limit || this.deferred.has(bucket)) throw new EnrichmentBudgetReached();
      const wait = Math.max(0, (this.nextRequest.get(bucket) ?? 0) - Date.now());
      if (wait) await delay(wait, undefined, { signal: this.signal });
      this.nextRequest.set(bucket, Date.now() + intervalMs);
      this.requests++;
      if (attempt) this.retries++;
      const timeout = AbortSignal.timeout(15000);
      try { return await send(this.signal ? AbortSignal.any([timeout, this.signal]) : timeout); }
      catch (error) {
        this.signal?.throwIfAborted();
        if (error instanceof ValidationError && (!(error instanceof CatalogImageResponseError) ||
            !error.status || (error.status < 500 && error.status !== 429))) throw error;
        if (attempt >= 2 || (error instanceof ProviderResponseError &&
            error.status !== 429 && !(error.status >= 500 && error.status <= 599))) throw error;
        const retryAfter = error instanceof ProviderResponseError ? error.retryAfter : null;
        const requestedDelay = retryAfter && /^\d+$/.test(retryAfter) ? Number(retryAfter) * 1000
          : retryAfter ? Date.parse(retryAfter) - Date.now() : 0;
        this.nextRequest.set(bucket, Date.now() + Math.max(intervalMs, 1500 * 2 ** attempt,
          Number.isFinite(requestedDelay) ? requestedDelay : 0));
        // A long Retry-After defers this provider for the job instead of stalling the import.
        if (requestedDelay > 15000) {
          this.deferred.add(bucket);
          throw new EnrichmentBudgetReached();
        }
      }
    }
  }
}
