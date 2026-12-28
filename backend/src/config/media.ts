import { chatAudioMimeTypes, MAX_CHAT_AUDIO_BYTES } from "../services/media/audio-validation.js";

/**
 * Media storage configuration (Cloudflare R2 via S3-compatible API).
 *
 * Incomplete or unsafe cloud configuration disables storage. An isolated
 * development profile with no cloud configuration may use the in-process mock.
 */

export type MediaStorageProvider = "mock" | "r2" | "unavailable";

export type MediaConfig = {
  /** Resolved provider: `r2` only when all R2 credentials are present. */
  provider: MediaStorageProvider;
  configurationError?: string;
  r2: {
    accountId: string | null;
    accessKeyId: string | null;
    secretAccessKey: string | null;
    bucket: string | null;
    /** Separate bucket containing only public catalog images. */
    publicBucket?: string | null;
    /** S3 endpoint; defaults to `https://<accountId>.r2.cloudflarestorage.com`. */
    endpoint: string | null;
    /** Optional R2 jurisdiction subdomain hint, e.g. "eu". */
    jurisdiction: string | null;
  };
  /** Public CDN base for `public` visibility assets. Placeholder until configured. */
  publicBaseUrl: string;
  /** True once publicBaseUrl differs from the placeholder domain. */
  publicBaseUrlConfigured: boolean;
  /** Presigned PUT / GET lifetime. */
  uploadUrlTtlSeconds: number;
  signedGetUrlTtlSeconds: number;
  /** Maximum accepted upload size in bytes. */
  maxUploadBytes: number;
  /** Maximum accepted voice-note audio upload size in bytes. */
  maxAudioUploadBytes: number;
  cleanupIntervalMs: number;
  /** Base URL used by the mock adapter's local upload/download routes. */
  mockBaseUrl: string;
  allowedMimeTypes: string[];
  allowedAudioMimeTypes: string[];
};

const PLACEHOLDER_PUBLIC_BASE = "https://media.example.com";
const DEFAULT_ALLOWED_MIME_TYPES = [
  "image/jpeg",
  "image/png",
  "image/webp",
  "image/gif",
];

export function getMediaConfig(settings: NodeJS.ProcessEnv = process.env): MediaConfig {
  const env = (name: string) => settings[name]?.trim() || null;
  const envInt = (name: string, fallback: number) => {
    const value = Number(env(name));
    return Number.isSafeInteger(value) && value > 0 ? value : fallback;
  };
  const accountId = env("R2_ACCOUNT_ID");
  const accessKeyId = env("R2_ACCESS_KEY_ID");
  const secretAccessKey = env("R2_SECRET_ACCESS_KEY");
  const bucket = env("R2_BUCKET_NAME");
  const endpointOverride = env("R2_ENDPOINT");
  const jurisdiction = env("R2_JURISDICTION")?.toLowerCase() ?? "default";
  const publicBucket = env("R2_PUBLIC_BUCKET_NAME");

  const publicBaseUrl = (
    env("R2_PUBLIC_BASE_URL") ?? PLACEHOLDER_PUBLIC_BASE
  ).replace(/\/+$/, "");
  const publicBaseSet = publicBaseUrl !== PLACEHOLDER_PUBLIC_BASE;
  const publicUrl = URL.parse(publicBaseUrl);
  const expectedHost = accountId ? `${accountId}${jurisdiction === "default" ? "" : `.${jurisdiction}`}.r2.cloudflarestorage.com` : null;
  const endpoint = endpointOverride ?? (expectedHost ? `https://${expectedHost}` : null);
  const hasCloudSettings = Boolean(accountId || accessKeyId || secretAccessKey || bucket ||
    endpointOverride || publicBucket || publicBaseSet || jurisdiction !== "default");
  let publicError: string | undefined;
  if (publicBucket && publicBucket === bucket) {
    publicError = "R2_PUBLIC_BUCKET_NAME";
  } else if (publicBaseSet && (!publicBucket || !publicUrl || publicUrl.protocol !== "https:" ||
      publicUrl.username || publicUrl.password || publicUrl.search || publicUrl.hash || publicUrl.pathname !== "/" ||
      publicUrl.hostname.endsWith(".r2.cloudflarestorage.com"))) {
    publicError = "R2_PUBLIC_BASE_URL";
  }
  let connectionError: string | undefined;
  if (hasCloudSettings) {
    if (!accountId) connectionError = "R2_ACCOUNT_ID";
    else if (!accessKeyId) connectionError = "R2_ACCESS_KEY_ID";
    else if (!secretAccessKey || (/^[a-f0-9]{32}$/i.test(accessKeyId) && secretAccessKey === accessKeyId)) {
      connectionError = "R2_SECRET_ACCESS_KEY";
    } else if (!["default", "eu", "us", "fedramp"].includes(jurisdiction)) connectionError = "R2_JURISDICTION";
    else if (URL.parse(endpoint ?? "")?.href !== `https://${expectedHost}/`) connectionError = "R2_ENDPOINT";
  }
  const expectedPrivateBucket = env("EXPECTED_R2_PRIVATE_BUCKET");
  const privateError = hasCloudSettings && (!bucket ||
    (settings.NODE_ENV === "production" && expectedPrivateBucket !== bucket)) ? "R2_BUCKET_NAME" : undefined;
  const configurationError = publicError ?? connectionError ?? privateError;
  const canMock = settings.NODE_ENV !== "production" && settings.SHARED_PRODUCTION_SERVICES !== "true";

  return {
    provider: configurationError || (!hasCloudSettings && !canMock) ? "unavailable" :
      hasCloudSettings ? "r2" : "mock",
    configurationError,
    r2: {
      accountId,
      accessKeyId,
      secretAccessKey,
      bucket,
      publicBucket,
      endpoint,
      jurisdiction,
    },
    publicBaseUrl,
    publicBaseUrlConfigured: publicBaseSet && !publicError && !connectionError,
    uploadUrlTtlSeconds: Math.min(envInt("MEDIA_UPLOAD_URL_TTL_SECONDS", 900), 900),
    signedGetUrlTtlSeconds: Math.min(envInt("MEDIA_SIGNED_URL_TTL_SECONDS", 300), 300),
    maxUploadBytes: Math.min(envInt("MEDIA_MAX_UPLOAD_BYTES", 10 * 1024 * 1024), 10 * 1024 * 1024),
    maxAudioUploadBytes: Math.min(
      envInt("MEDIA_MAX_AUDIO_UPLOAD_BYTES", MAX_CHAT_AUDIO_BYTES),
      Math.min(envInt("MEDIA_MAX_UPLOAD_BYTES", 10 * 1024 * 1024), 10 * 1024 * 1024),
    ),
    cleanupIntervalMs: envInt("MEDIA_CLEANUP_INTERVAL_MS", 60 * 60 * 1000),
    mockBaseUrl: env("MEDIA_MOCK_BASE_URL") ?? "http://localhost:3000",
    allowedMimeTypes:
      env("MEDIA_ALLOWED_MIME_TYPES")?.split(",").map((m) => m.trim()).filter(
        Boolean,
      ) ?? DEFAULT_ALLOWED_MIME_TYPES,
    allowedAudioMimeTypes:
      env("MEDIA_ALLOWED_AUDIO_MIME_TYPES")?.split(",").map((m) => m.trim()).filter(
        Boolean,
      ) ?? [...chatAudioMimeTypes],
  };
}

export const MEDIA_PLACEHOLDER_PUBLIC_BASE = PLACEHOLDER_PUBLIC_BASE;
