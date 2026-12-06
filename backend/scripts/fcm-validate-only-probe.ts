/**
 * Non-delivering FCM HTTP v1 readiness probe.
 *
 * Proves that Firebase Admin can mint an OAuth token for the configured
 * project, that the FCM send endpoint accepts the request, and (when an
 * active device token exists) that FCM accepts the registered token. The
 * message is sent with `validate_only: true`, so no notification is created
 * or delivered. This never turns provider acceptance into delivery evidence.
 *
 * Run from `backend/`:
 *   node --import ../scripts/device-environment.mjs \
 *     node_modules/tsx/dist/cli.mjs scripts/fcm-validate-only-probe.ts
 *
 * The output intentionally omits the device token, user id and access token.
 */
import { PrismaClient } from "@prisma/client";
import { getApp, getApps } from "firebase-admin/app";
import { initFirebase } from "../src/config/firebase.js";

type FcmError = {
  status?: string;
  details?: Array<{ errorCode?: string; "@type"?: string }>;
};

const prisma = new PrismaClient();
const result: Record<string, unknown> = {
  channel: "fcm-http-v1",
  validateOnly: true,
  deliveryVerified: false,
};

try {
  initFirebase();
  const app = getApps()[0];
  const projectId = process.env.FIREBASE_PROJECT_ID?.trim() || app?.options.projectId;
  if (!projectId) throw new Error("FIREBASE_PROJECT_ID is unavailable");
  result.projectId = projectId;

  const credential = getApps()[0]?.options.credential;
  if (!credential) throw new Error("Firebase Admin credential is unavailable");
  const access = await credential.getAccessToken();
  if (!access?.access_token) throw new Error("Firebase Admin returned no access token");
  result.oauthTokenAcquired = true;

  const registered = await prisma.user_fcm_tokens.findFirst({
    where: { invalidated_at: null },
    orderBy: { last_seen_at: "desc" },
    select: { token: true, last_seen_at: true, platform: true },
  });
  result.activeRegisteredTokenCount = await prisma.user_fcm_tokens.count({
    where: { invalidated_at: null },
  });

  const target = registered?.token ?? "yalla5roga-readiness-probe-invalid-token";
  if (registered) {
    result.tokenTarget = "registered-device";
    result.tokenAgeSeconds = Math.max(0, Math.round((Date.now() - registered.last_seen_at.getTime()) / 1000));
    result.tokenPlatform = registered.platform;
  } else {
    result.tokenTarget = "sentinel";
    result.tokenStatus = "no-active-token";
  }

  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/messages:send`,
    {
      method: "POST",
      headers: {
        authorization: `Bearer ${access.access_token}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({
        validate_only: true,
        message: {
          token: target,
          notification: {
            title: "Yalla 5roga readiness probe",
            body: "validate_only: no delivery",
          },
          data: { probe: "validate_only", source: "operator" },
          android: { priority: "normal" },
        },
      }),
      signal: AbortSignal.timeout(20_000),
    },
  );

  result.httpStatus = response.status;
  const body = (await response.json().catch(() => null)) as
    | { name?: string; error?: FcmError }
    | null;

  // Authentication failures are the only responses that invalidate credentials.
  result.credentialsAccepted = response.status !== 401 && response.status !== 403;
  if (response.ok) {
    result.providerStatus = "accepted-no-delivery";
    if (registered) result.tokenStatus = "accepted";
    else result.tokenStatus = "credentials-only-sentinel";
  } else {
    const code = body?.error?.details?.find((detail) => detail.errorCode)?.errorCode;
    result.providerStatus = code ?? body?.error?.status ?? "rejected";
    if (registered) {
      result.tokenStatus = code === "UNREGISTERED" || code === "INVALID_ARGUMENT"
        ? "rejected"
        : "unknown";
    }
  }

  result.evidence = registered
    ? "OAuth and FCM send endpoint accepted a validate_only request for the newest registered token; no notification was delivered."
    : "OAuth and the FCM send endpoint were reachable, but no active device token was registered; delivery remains unverified.";
} catch (error) {
  result.providerStatus = "failed";
  result.error =
    error instanceof Error && "code" in error && typeof error.code === "string"
      ? error.code
      : error instanceof Error
        ? error.name
        : "unknown";
  process.exitCode = 1;
} finally {
  await prisma.$disconnect().catch(() => {});
}

console.log(JSON.stringify(result, null, 2));
