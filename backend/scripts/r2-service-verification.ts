/**
 * Cloudflare R2 private/public media storage readiness probe.
 *
 * - Signed HEAD, PUT, GET, LIST and DELETE against both scoped buckets using
 *   isolated `_audit/...` objects only. Test objects are always deleted.
 * - Presigned private upload/download path.
 * - Anonymous public read of the disposable object; anonymous denial on the
 *   private bucket.
 * Run from `backend/`:
 *   node --import ../scripts/device-environment.mjs \
 *     node_modules/tsx/dist/cli.mjs scripts/r2-service-verification.ts
 *
 * Prints no credentials or signed URLs.
 */
import { randomBytes, randomUUID } from "node:crypto";
import { setTimeout as delay } from "node:timers/promises";
import { getMediaConfig } from "../src/config/media.js";
import { R2StorageAdapter } from "../src/services/media/r2-storage.adapter.js";

const round = (value: number) => Math.round(value * 100) / 100;
const fetchPublic = (url: string, init: RequestInit = {}) =>
  fetch(url, {
    ...init,
    redirect: "error",
    credentials: "omit",
    signal: init.signal ?? AbortSignal.timeout(30_000),
    headers: { "Accept-Encoding": "identity", ...init.headers },
  });

type Check = { step: string; status: "VERIFIED" | "FAILED"; ms?: number; detail?: string };
const checks: Check[] = [];
const errorDetail = (error: unknown) => {
  if (error instanceof Error) {
    const status = (error as { $metadata?: { httpStatusCode?: number } }).$metadata?.httpStatusCode;
    return status ? `${error.name} (HTTP ${status})` : error.name;
  }
  return "unknown";
};
async function record<T>(step: string, work: () => Promise<T>): Promise<T> {
  const started = performance.now();
  try {
    const value = await work();
    checks.push({
      step,
      status: "VERIFIED",
      ms: round(performance.now() - started),
      ...(typeof value === "string" ? { detail: value } : {}),
    });
    return value;
  } catch (error) {
    checks.push({
      step,
      status: "FAILED",
      ms: round(performance.now() - started),
      detail: errorDetail(error),
    });
    throw error;
  }
}

const config = getMediaConfig();
const result: Record<string, unknown> = {
  status: "UNVERIFIED",
  isolatedPrefix: false,
  cleanupVerified: false,
};

if (config.provider !== "r2" || !config.r2.accountId || !config.r2.accessKeyId ||
    !config.r2.secretAccessKey || !config.r2.bucket || !config.r2.publicBucket ||
    !config.publicBaseUrlConfigured) {
  result.status = "UNAVAILABLE";
  result.error = config.configurationError ?? "R2 configuration is incomplete";
  console.log(JSON.stringify(result, null, 2));
  process.exit(2);
}

const common = {
  accountId: config.r2.accountId,
  accessKeyId: config.r2.accessKeyId,
  secretAccessKey: config.r2.secretAccessKey,
  endpoint: config.r2.endpoint,
};
const privateStorage = new R2StorageAdapter({ ...common, bucket: config.r2.bucket, privateReads: true });
const publicStorage = new R2StorageAdapter({
  ...common,
  bucket: config.r2.publicBucket,
  privateReads: false,
});
const publicBase = config.publicBaseUrl.replace(/\/+$/, "");
const publicUrl = (key: string) =>
  `${publicBase}/${key.split("/").map(encodeURIComponent).join("/")}`;

const prefix = `_audit/${new Date().toISOString().replace(/[:.]/g, "-")}-${randomUUID().slice(0, 8)}`;
const privateKey = `${prefix}/private.txt`;
const publicKey = `${prefix}/public.txt`;
const presignedKey = `${prefix}/presigned.txt`;
const privateBody = randomBytes(2048);
const publicBody = randomBytes(4096);
const presignedBody = randomBytes(1024);
const disposables: Array<{ storage: R2StorageAdapter; key: string }> = [
  { storage: privateStorage, key: privateKey },
  { storage: publicStorage, key: publicKey },
  { storage: privateStorage, key: presignedKey },
];
result.isolatedPrefix = true;
const cleanupErrors: string[] = [];

try {
  await record("private bucket probe", async () => {
    await privateStorage.probe();
  });
  await record("public bucket probe", async () => {
    await publicStorage.probe();
  });

  await record("private signed PUT", async () => {
    await privateStorage.write(privateKey, privateBody, "text/plain");
  });
  await record("public signed PUT", async () => {
    await publicStorage.write(publicKey, publicBody, "text/plain");
  });

  await record("private HEAD and byte equality", async () => {
    const stat = await privateStorage.stat(privateKey);
    if (!stat || stat.size !== privateBody.length) throw new Error("private HEAD mismatch");
    const read = await privateStorage.read(privateKey, privateBody.length);
    if (!read || !read.equals(privateBody)) throw new Error("private GET mismatch");
    return `${stat.size} bytes`;
  });
  await record("public HEAD and byte equality", async () => {
    const stat = await publicStorage.stat(publicKey);
    if (!stat || stat.size !== publicBody.length) throw new Error("public HEAD mismatch");
    const read = await publicStorage.read(publicKey, publicBody.length);
    if (!read || !read.equals(publicBody)) throw new Error("public GET mismatch");
    return `${stat.size} bytes`;
  });

  await record("signed LIST scoped prefix", async () => {
    const [priv, pub] = await Promise.all([
      privateStorage.list(prefix, 20),
      publicStorage.list(prefix, 20),
    ]);
    if (priv.length !== 1 || pub.length !== 1) throw new Error("scoped inventory mismatch");
    return `${priv.length} private, ${pub.length} public object(s)`;
  });

  await record("presigned private upload and read-back", async () => {
    const upload = await privateStorage.createPresignedPutUrl({
      key: presignedKey,
      contentType: "text/plain",
      contentLength: presignedBody.length,
      ttlSeconds: 120,
    });
    const put = await fetch(upload.url, {
      method: "PUT",
      body: presignedBody,
      headers: { "content-type": "text/plain" },
      signal: AbortSignal.timeout(30_000),
    });
    if (!put.ok) throw new Error(`presigned PUT returned ${put.status}`);
    const read = await privateStorage.read(presignedKey, presignedBody.length);
    if (!read || !read.equals(presignedBody)) throw new Error("presigned object read-back mismatch");
    const download = await privateStorage.createPresignedGetUrl({ key: presignedKey, ttlSeconds: 60 });
    const get = await fetch(download.url, { signal: AbortSignal.timeout(30_000) });
    if (get.status !== 200) throw new Error(`presigned GET returned ${get.status}`);
    const bytes = Buffer.from(await get.arrayBuffer());
    if (!bytes.equals(presignedBody)) throw new Error("presigned GET mismatch");
  });

  await record("anonymous public object read", async () => {
    const response = await fetchPublic(publicUrl(publicKey));
    if (response.status !== 200) throw new Error(`public origin returned ${response.status}`);
    const bytes = Buffer.from(await response.arrayBuffer());
    if (!bytes.equals(publicBody)) throw new Error("public origin bytes differ");
    return `${bytes.length} bytes at the development origin`;
  });

  await record("anonymous private object denial", async () => {
    const endpoint = (config.r2.endpoint ?? `https://${config.r2.accountId}.r2.cloudflarestorage.com`)
      .replace(/\/+$/, "");
    const url = `${endpoint}/${encodeURIComponent(config.r2.bucket!)}/${privateKey
      .split("/").map(encodeURIComponent).join("/")}`;
    const response = await fetchPublic(url);
    await response.body?.cancel();
    if (response.status === 200) throw new Error("private object is anonymously readable");
    if (![400, 401, 403, 404].includes(response.status)) {
      throw new Error(`unexpected anonymous status ${response.status}`);
    }
    return `denied with HTTP ${response.status}`;
  });

  result.status = "VERIFIED";
} catch (error) {
  result.status = "FAILED";
  result.error = errorDetail(error);
  process.exitCode = 1;
} finally {
  for (const { storage, key } of disposables) {
    await storage.delete(key).catch((error: unknown) => {
      cleanupErrors.push(errorDetail(error));
    });
  }
  // R2 is strongly consistent; a short settle keeps absence checks honest.
  await delay(500);
  const privateGone = await privateStorage.stat(privateKey).catch(() => undefined);
  const publicGone = await publicStorage.stat(publicKey).catch(() => undefined);
  const presignedGone = await privateStorage.stat(presignedKey).catch(() => undefined);
  const inventory = await Promise.all([
    privateStorage.list(prefix, 20).catch(() => null),
    publicStorage.list(prefix, 20).catch(() => null),
  ]);
  result.cleanupVerified = privateGone == null && publicGone == null && presignedGone == null &&
    inventory.every((entries) => entries?.length === 0);
  if (cleanupErrors.length) {
    result.cleanupErrors = [...new Set(cleanupErrors)];
    result.cleanupVerified = false;
  }
  result.checks = checks;
  console.log(JSON.stringify(result, null, 2));
}
