import { createHash } from "node:crypto";
import type { CatalogPack } from "./catalog-snapshot.js";

const hash = (bytes: Buffer) => createHash("sha256").update(bytes).digest("hex");

function safePublicUrl(url: string, origin: string) {
  const target = new URL(url);
  if (target.protocol !== "https:" || target.origin !== origin || target.username || target.password ||
      target.search || target.hash) throw new Error("Catalog files must use the approved HTTPS CDN origin");
  return target;
}

async function readCdnBody(response: Response, maxBytes: number) {
  const reader = response.body?.getReader();
  if (!reader) throw new Error("CDN catalog response has no content");
  const chunks: Buffer[] = [];
  let bytes = 0;
  try {
    while (true) {
      const item = await reader.read();
      if (item.done) return Buffer.concat(chunks, bytes);
      bytes += item.value.length;
      if (bytes > maxBytes) throw new Error("CDN catalog response exceeds its declared size");
      chunks.push(Buffer.from(item.value));
    }
  } finally {
    await reader.cancel();
  }
}

function publicFetch(fetcher: typeof fetch, url: URL, headers: Record<string, string> = {}) {
  return fetcher(url, {
    redirect: "error",
    credentials: "omit",
    signal: AbortSignal.timeout(30_000),
    headers: { "Accept-Encoding": "identity", ...headers },
  });
}

export async function verifyCatalogCdnPack(pack: CatalogPack, origin: string,
  options: { sampleRange?: boolean; fetcher?: typeof fetch } = {}) {
  const url = safePublicUrl(pack.url, origin);
  const fetcher = options.fetcher ?? fetch;
  const start = performance.now();
  const response = await publicFetch(fetcher, url);
  const firstByteMs = performance.now() - start;
  const encoding = response.headers.get("content-encoding");
  if (response.status !== 200 || response.headers.get("content-type")?.split(";")[0] !== "application/gzip" ||
      (encoding && encoding.toLowerCase() !== "identity") ||
      !/\bimmutable\b/i.test(response.headers.get("cache-control") ?? "")) {
    await response.body?.cancel();
    throw new Error("CDN catalog archive is unavailable or has incorrect cache or encoding headers");
  }
  const bytes = await readCdnBody(response, pack.byte_count);
  const downloadMs = performance.now() - start;
  if (bytes.length !== pack.byte_count || hash(bytes) !== pack.sha256) throw new Error("CDN catalog archive checksum mismatch");
  if (options.sampleRange) {
    const end = Math.min(bytes.length - 1, 31);
    const range = await publicFetch(fetcher, url, { Range: `bytes=0-${end}` });
    if (range.status !== 206 || range.headers.get("content-range") !== `bytes 0-${end}/${bytes.length}`) {
      await range.body?.cancel();
      throw new Error("CDN catalog range requests are unavailable");
    }
    if (!(await readCdnBody(range, end + 1)).equals(bytes.subarray(0, end + 1))) {
      throw new Error("CDN catalog range request returned different bytes");
    }
  }
  return {
    bytes: bytes.length, firstByteMs, downloadMs,
    cacheStatus: response.headers.get("cf-cache-status"),
    ageSeconds: response.headers.get("age"),
  };
}

export async function verifyCatalogCdnManifest(url: string, origin: string, expectedSha256: string,
  fetcher: typeof fetch = fetch) {
  const response = await publicFetch(fetcher, safePublicUrl(url, origin), { "Cache-Control": "no-cache" });
  if (response.status !== 200 || response.headers.get("content-type")?.split(";")[0] !== "application/json" ||
      !/\bno-cache\b|\bno-store\b/i.test(response.headers.get("cache-control") ?? "")) {
    await response.body?.cancel();
    throw new Error("CDN catalog manifest is unavailable or has incorrect cache headers");
  }
  if (hash(await readCdnBody(response, 1024 * 1024)) !== expectedSha256) {
    throw new Error("CDN catalog manifest has a stale or unexpected digest");
  }
}
