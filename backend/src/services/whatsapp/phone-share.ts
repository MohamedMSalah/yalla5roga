import { prisma } from "../../config/database.js";
import { isValidBsuid } from "./identity.js";
import {
  canSendAutoReply,
  replyText,
  sendContactInfoRequest,
  sendWhatsAppText,
} from "./messages.js";
import { digest, message, metric, reverse } from "./verification.js";

const ACTIVE_BIND_STATES = [
  "PENDING",
  "WAITING_FOR_CONTACT_SHARE",
  "CONTACT_RECEIVED",
  "PHONE_MISMATCH",
] as const;

export type PhoneShareDeps = {
  db?: typeof prisma;
  fetchImpl?: typeof fetch;
  now?: () => number;
  allowAutoReply?: (senderKey: string) => Promise<boolean>;
};

export function isTimestampFresh(
  timestamp: string | undefined,
  createdAt: Date,
  nowMs: number,
): boolean {
  if (!timestamp || !/^\d{10}$/.test(timestamp)) return false;
  const eventMs = Number(timestamp) * 1000;
  if (!Number.isFinite(eventMs)) return false;
  if (eventMs < createdAt.getTime() - 60_000) return false;
  if (eventMs > nowMs + 300_000) return false;
  return true;
}

/**
 * Handles a verification message from a sender whose phone number is hidden (BSUID-only).
 *
 * Security invariants:
 * - A business-scoped ID can route a reply. It can never prove phone ownership.
 * - Never sends to the app-entered phone number as an automatic fallback.
 * - Once reserved, the challenge keeps its sender binding and one outbound request.
 */
export async function requestPhoneShare(
  user: string,
  text: string,
  inboundId: string,
  timestamp?: string,
  deps: PhoneShareDeps = {},
) {
  const db = deps.db ?? prisma;
  const fetchImpl = deps.fetchImpl ?? fetch;
  const nowMs = (deps.now ?? Date.now)();
  const allowAutoReply = deps.allowAutoReply ?? canSendAutoReply;

  if (!isValidBsuid(user)) return;
  const code = /Y5R-([\w-]{32})/.exec(text)?.[1];
  if (!code) return;

  const ar = text === message(code, true);
  if (!ar && text !== message(code, false)) return;

  try {
    reverse();
  } catch {
    return;
  }

  const row = await db.whatsapp_challenges.findUnique({
    where: { code_hash: digest("code", code) },
    select: {
      id: true,
      state: true,
      language: true,
      sender_bsuid_hash: true,
      contact_request_status: true,
      created_at: true,
      expires_at: true,
    },
  });

  if (!row || ["VERIFIED", "CONSUMED", "CANCELLED", "FAILED", "EXPIRED"].includes(row.state) ||
      row.expires_at.getTime() <= nowMs) {
    const claimed = await db.whatsapp_events.createMany({
      data: [{ event_hash: digest("in", inboundId) }],
      skipDuplicates: true,
    });
    if (!claimed.count) return;
  }

  if (!row) {
    if (await allowAutoReply(user)) {
      await sendWhatsAppText(
        { recipient: user },
        replyText("invalid_code", ar),
        fetchImpl,
      );
    }
    return;
  }

  const replyAr = row.language === "ar";
  const bsuidHash = digest("bsuid", user);

  if (row.state === "VERIFIED" || row.state === "CONSUMED") {
    if (row.sender_bsuid_hash === bsuidHash && (await allowAutoReply(user))) {
      await sendWhatsAppText(
        { recipient: user },
        replyText("already_verified", replyAr),
        fetchImpl,
      );
    }
    return;
  }

  if (row.state === "CANCELLED") {
    if (await allowAutoReply(user)) {
      await sendWhatsAppText(
        { recipient: user },
        replyText("cancelled", replyAr),
        fetchImpl,
      );
    }
    return;
  }

  if (row.state === "FAILED") {
    if (await allowAutoReply(user)) {
      await sendWhatsAppText(
        { recipient: user },
        replyText("max_attempts", replyAr),
        fetchImpl,
      );
    }
    return;
  }

  if (row.state === "EXPIRED" || row.expires_at.getTime() <= nowMs) {
    await db.whatsapp_challenges.updateMany({
      where: { id: row.id, state: { in: [...ACTIVE_BIND_STATES] } },
      data: {
        state: "EXPIRED",
        failure_reason: "EXPIRED",
        updated_at: new Date(nowMs),
      },
    });
    if (await allowAutoReply(user)) {
      await sendWhatsAppText(
        { recipient: user },
        replyText("expired", replyAr),
        fetchImpl,
      );
    }
    return;
  }

  if (!isTimestampFresh(timestamp, row.created_at, nowMs)) {
    metric("stale_message_rejected");
    return;
  }

  const reservationOutcome = await db.$transaction(async (tx) => {
    const inbound = await tx.whatsapp_events.createMany({
      data: [{ event_hash: digest("in", inboundId) }],
      skipDuplicates: true,
    });
    if (!inbound.count) return "duplicate";
    // Serialize prompt reservations with context-free contact resolution across replicas.
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${bsuidHash}, 27))`;
    const reserved = await tx.whatsapp_challenges.updateMany({
      where: {
        id: row.id,
        state: { in: ["PENDING", "PHONE_MISMATCH"] },
        sender_bsuid_hash: null,
        contact_request_status: "NONE",
        expires_at: { gt: new Date(nowMs) },
      },
      data: {
        state: "WAITING_FOR_CONTACT_SHARE",
        sender_identity_type: "bsuid",
        sender_bsuid_hash: bsuidHash,
        contact_request_status: "PENDING",
        contact_requested_at: new Date(nowMs),
        failure_reason: null,
        updated_at: new Date(nowMs),
      },
    });
    return reserved.count ? "reserved" : "unchanged";
  });

  if (reservationOutcome === "duplicate") {
    metric("duplicate");
    return;
  }
  if (reservationOutcome === "unchanged") {
    if (row.sender_bsuid_hash === bsuidHash && (await allowAutoReply(user))) {
      const kind = row.contact_request_status === "UNAVAILABLE"
        ? "contact_unsupported"
        : row.state === "CONTACT_RECEIVED"
          ? "contact_resend"
          : row.contact_request_status === "ACCEPTED"
            ? "contact_required"
            : "verification_pending";
      await sendWhatsAppText(
        { recipient: user },
        replyText(kind, replyAr),
        fetchImpl,
      );
    }
    return;
  }

  metric("phone_required");
  const result = await sendContactInfoRequest(user, replyAr, fetchImpl);
  const reservation = {
    id: row.id,
    state: "WAITING_FOR_CONTACT_SHARE",
    sender_bsuid_hash: bsuidHash,
    contact_request_status: "PENDING",
    expires_at: { gt: new Date((deps.now ?? Date.now)()) },
  };

  if (result.status === "ACCEPTED") {
    await db.whatsapp_challenges.updateMany({
      where: reservation,
      data: {
        contact_request_status: "ACCEPTED",
        contact_request_message_id_hash: digest("out", result.messageId),
        updated_at: new Date((deps.now ?? Date.now)()),
      },
    });
    metric("contact_requested");
    return;
  }

  metric(
    result.reason === "permission_denied"
      ? "contact_permission_denied"
      : "contact_request_failed",
  );
  const failed = await db.whatsapp_challenges.updateMany({
    where: reservation,
    data: {
      contact_request_status: "UNAVAILABLE",
      failure_reason: "CONTACT_UNSUPPORTED",
      updated_at: new Date((deps.now ?? Date.now)()),
    },
  });

  // Best-effort localized fallback explanation when the interactive button cannot be sent.
  if (failed.count) {
    await sendWhatsAppText(
      { recipient: user },
      replyText(result.reason === "failed" ? "service_failure" : "contact_unsupported", replyAr),
      fetchImpl,
    );
  }
}
