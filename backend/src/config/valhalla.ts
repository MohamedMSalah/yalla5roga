import { isIP } from "node:net";

export const valhallaMaxIsochroneMinutes = 120;
export const valhallaMaxRoundPositions = 200_000;

export interface ValhallaConfig {
  baseUrl: string;
  timeoutMs: number;
  isochroneTimeoutMs?: number;
  maxConcurrentRequests: number;
  matrixBatchSize: number;
  cacheTtlSeconds: number;
  expansionEnabled: boolean;
  expansionBaseUrl?: string;
  expansionMaxEdges: number;
  expansionMaxPayloadBytes: number;
}

function flag(env: NodeJS.ProcessEnv, key: string): boolean {
  const value = env[key]?.trim();
  if (!value || value === "false") return false;
  if (value === "true") return true;
  throw new Error(key);
}

function integer(env: NodeJS.ProcessEnv, key: string, fallback: number, min: number, max: number): number {
  const value = env[key]?.trim();
  if (!value) return fallback;
  const parsed = Number(value);
  if (!/^\d+$/.test(value) || !Number.isSafeInteger(parsed) || parsed < min || parsed > max) throw new Error(key);
  return parsed;
}

function privateHost(hostname: string): boolean {
  const host = hostname.replace(/^\[|\]$/g, "");
  if (isIP(host) === 4) return /^(?:10\.|127\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.)/.test(host);
  if (isIP(host) === 6) return host === "::1" || /^f[cd][\da-f]{2}:/.test(host);
  return /^[a-z\d](?:[a-z\d-]*[a-z\d])?$/.test(host) || /\.(?:internal|local)$/.test(host);
}

function privateOrigin(value: string | undefined, key: string) {
  const url = URL.parse(value?.trim() ?? "");
  if (!url || !["http:", "https:"].includes(url.protocol) || !privateHost(url.hostname) ||
    url.username || url.password || url.pathname !== "/" || url.search || url.hash) {
    throw new Error(key);
  }
  return url.origin;
}

export function getValhallaConfig(env: NodeJS.ProcessEnv = process.env): ValhallaConfig | null {
  if (!flag(env, "VALHALLA_ENABLED")) return null;
  const baseUrl = privateOrigin(env.VALHALLA_BASE_URL, "VALHALLA_BASE_URL");
  const expansionEnabled = flag(env, "ROUTING_EXPANSION_ENABLED");
  const expansionBaseUrl = expansionEnabled && env.ROUTING_EXPANSION_BASE_URL?.trim()
    ? privateOrigin(env.ROUTING_EXPANSION_BASE_URL, "ROUTING_EXPANSION_BASE_URL") : undefined;
  if (expansionBaseUrl === baseUrl) throw new Error("ROUTING_EXPANSION_BASE_URL");
  const timeoutMs = integer(env, "VALHALLA_TIMEOUT_MS", 4000, 100, 20_000);
  return {
    baseUrl,
    timeoutMs,
    isochroneTimeoutMs: integer(env, "VALHALLA_ISOCHRONE_TIMEOUT_MS", Math.max(timeoutMs, 12_000), 100, 20_000),
    maxConcurrentRequests: Math.min(integer(env, "VALHALLA_MAX_CONCURRENT_REQUESTS", 4, 1, 16),
      integer(env, "YALLA_ROUTING_SLOT_CAP", 16, 1, 16)),
    matrixBatchSize: integer(env, "ROUTING_MATRIX_BATCH_SIZE", 100, 1, 2500),
    cacheTtlSeconds: integer(env, "ROUTING_CACHE_TTL_SECONDS", 60, 0, 600),
    expansionEnabled,
    expansionBaseUrl,
    expansionMaxEdges: integer(env, "ROUTING_EXPANSION_MAX_EDGES", 5000, 1, 20_000),
    expansionMaxPayloadBytes: integer(env, "ROUTING_EXPANSION_MAX_PAYLOAD_BYTES", 1_048_576, 1024, 4_194_304),
  };
}
