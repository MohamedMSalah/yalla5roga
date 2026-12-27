import { createHmac, randomBytes, randomUUID, timingSafeEqual } from "node:crypto";
import { prisma } from "../../config/database.js";
import { increment, observe } from "../../monitoring/metrics.js";
import { PasswordRecoveryRepository } from "../../repositories/auth/password-recovery.repository.js";
import { AppError, UnauthorizedError } from "../../utils/errors.js";
import { tryNormalizePhoneNumber } from "../phone/normalize-phone.js";

const env = process.env;
const limiter = new PasswordRecoveryRepository();

export const NON_TERMINAL_STATES = [
  "PENDING",
  "WAITING_FOR_CONTACT_SHARE",
  "CONTACT_RECEIVED",
  "PHONE_MISMATCH",
] as const;

export const CANCELLABLE_STATES = [...NON_TERMINAL_STATES, "VERIFIED"] as const;

export const TERMINAL_STATES = [
  "CONSUMED",
  "EXPIRED",
  "CANCELLED",
  "FAILED",
] as const;

export type ChallengeState =
  | (typeof NON_TERMINAL_STATES)[number]
  | "VERIFIED"
  | (typeof TERMINAL_STATES)[number];

export type PublicChallengeState =
  | "PENDING"
  | "VERIFIED"
  | "EXPIRED"
  | "CANCELLED"
  | "FAILED"
  | "CONSUMED";

export type ChallengePhase =
  | "WAITING_FOR_WHATSAPP_MESSAGE"
  | "WAITING_FOR_CONTACT_SHARE"
  | "CONTACT_RECEIVED"
  | "PHONE_MISMATCH"
  | "VERIFIED"
  | "CONSUMED"
  | "EXPIRED"
  | "CANCELLED"
  | "FAILED";

export type PhoneShareRequestState = "PENDING" | "ACCEPTED" | "UNAVAILABLE";

export type VerificationStatusResponse = {
  state: PublicChallengeState;
  phase: ChallengePhase;
  phoneRequired?: boolean;
  phoneShareRequest?: PhoneShareRequestState;
  contactRequestStatus?: string;
  failureReason?: string | null;
  attempts?: number;
  maxAttempts?: number;
  expiresAt?: string;
};

const TERMINAL_SET = new Set<string>(TERMINAL_STATES);

export function isTerminalState(state: string): boolean {
  return TERMINAL_SET.has(state);
}

export function publicStateFor(state: string): PublicChallengeState {
  switch (state) {
    case "VERIFIED":
    case "EXPIRED":
    case "CANCELLED":
    case "FAILED":
    case "CONSUMED":
      return state;
    default:
      return "PENDING";
  }
}

export function phaseFor(state: string): ChallengePhase {
  switch (state) {
    case "WAITING_FOR_CONTACT_SHARE":
    case "CONTACT_RECEIVED":
    case "PHONE_MISMATCH":
    case "VERIFIED":
    case "CONSUMED":
    case "EXPIRED":
    case "CANCELLED":
    case "FAILED":
      return state;
    default:
      return "WAITING_FOR_WHATSAPP_MESSAGE";
  }
}

export function setting(name: string, fallback: number, max: number) {
  const value = Number(env["WHATSAPP_" + name] ?? fallback);
  if (!Number.isSafeInteger(value) || value < 1 || value > max) {
    throw new AppError(503, "Invalid WhatsApp settings", "WHATSAPP_UNAVAILABLE");
  }
  return value;
}

export function ready() {
  return (
    env.WHATSAPP_ENABLED === "true" &&
    /^\d+$/.test(env.WHATSAPP_BUSINESS_ACCOUNT_ID ?? "") &&
    /^\d+$/.test(env.WHATSAPP_PHONE_NUMBER_ID ?? "") &&
    (env.WHATSAPP_APP_SECRET?.length ?? 0) >= 32 &&
    (env.WHATSAPP_WEBHOOK_VERIFY_TOKEN?.length ?? 0) >= 32 &&
    (env.WHATSAPP_VERIFICATION_SECRET?.length ?? 0) >= 32 &&
    new Set([
      env.WHATSAPP_APP_SECRET,
      env.WHATSAPP_VERIFICATION_SECRET,
      env.WHATSAPP_WEBHOOK_VERIFY_TOKEN,
    ]).size === 3
  );
}

export function reverse() {
  if (
    !ready() ||
    env.WHATSAPP_REVERSE_VERIFICATION_ENABLED !== "true" ||
    env.PHONE_VERIFICATION_PROVIDER !== "whatsapp_reverse" ||
    env.WHATSAPP_BUSINESS_PHONE_NUMBER !== "+201094096834" ||
    (env.NODE_ENV === "production" && env.APP_CHECK_MODE !== "enforce")
  ) {
    // Only bounded reasons enter metrics. Keep provider configuration private.
    metric(
      !ready()
        ? "webhook_unconfigured"
        : env.WHATSAPP_REVERSE_VERIFICATION_ENABLED !== "true"
          ? "verification_disabled"
          : env.NODE_ENV === "production" && env.APP_CHECK_MODE !== "enforce"
            ? "attestation_unconfigured"
            : "provider_unconfigured",
    );
    throw new AppError(503, "WhatsApp verification unavailable", "WHATSAPP_UNAVAILABLE");
  }
}

export const digest = (domain: string, value: string) =>
  createHmac("sha256", env.WHATSAPP_VERIFICATION_SECRET!)
    .update(domain + "\0" + value)
    .digest("hex");

export const equal = (a: string, b: string) =>
  Buffer.byteLength(a) === Buffer.byteLength(b) &&
  timingSafeEqual(Buffer.from(a), Buffer.from(b));

export const metric = (event: string) =>
  increment("whatsapp_events_total", { event });

export function message(code: string, ar: boolean) {
  return ar
    ? "مرحبًا يلا خروجة!\n\nأريد تأكيد رقم الهاتف الخاص بي.\n\nكود التحقق: Y5R-" +
        code +
        "\n\nقم بتأكيد الطلبات التي بدأتها بنفسك فقط، ولا تشارك هذه الرسالة مع أي شخص آخر."
    : "Hello Yalla 5roga!\n\nI want to verify my phone number.\n\nVerification Code: Y5R-" +
        code +
        "\n\nOnly verify requests you personally initiated. Do not forward this message.";
}

export async function createChallenge(
  input: { phone: string; purpose: string; session: string; language: string },
  ip: string,
  actor: string | null,
) {
  reverse();
  const phone = tryNormalizePhoneNumber(input.phone);
  if (!phone) throw new AppError(400, "Invalid phone number", "INVALID_PHONE");
  setting("VERIFICATION_MAX_ATTEMPTS", 5, 20);
  const max = setting("VERIFICATION_RATE_LIMIT", 5, 100);
  try {
    for (const [key, value, count] of [
      ["ip", ip, max * 6],
      ["session", input.session, max],
      ["phone", phone, max],
    ] as const) {
      await limiter.limit(digest(key, value), count, 3600, new Date());
    }
  } catch (error) {
    if (error instanceof AppError && error.statusCode === 429) {
      metric("limited");
      throw new AppError(429, "Too many verification attempts", "VERIFICATION_RATE_LIMITED");
    }
    throw error;
  }
  const code = randomBytes(24).toString("base64url");
  const id = randomUUID();
  const credential = randomBytes(32).toString("base64url");
  const language = input.language === "ar" ? "ar" : "en";
  const expiresAt = new Date(
    Date.now() + setting("VERIFICATION_EXPIRATION_SECONDS", 300, 900) * 1000,
  );
  await prisma.whatsapp_challenges.create({
    data: {
      id,
      phone,
      actor,
      purpose: input.purpose,
      language,
      code_hash: digest("code", code),
      session_hash: digest("session-proof", id + "." + credential),
      expires_at: expiresAt,
    },
  });
  metric("created");
  return {
    id,
    credential,
    expiresAt,
    link:
      "https://wa.me/201094096834?text=" +
      encodeURIComponent(message(code, language === "ar")),
  };
}

const denied = () =>
  new UnauthorizedError("Verify your phone again", "VERIFICATION_INVALID");

async function lookup(token: string) {
  reverse();
  if (!/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\.[\w-]{43}$/.test(token)) {
    throw denied();
  }
  const row = await prisma.whatsapp_challenges.findUnique({
    where: { id: token.split(".")[0] },
  });
  if (!row || !equal(row.session_hash, digest("session-proof", token))) {
    throw denied();
  }
  return row;
}

function derivePhoneShareRequest(
  status: string,
  requestedAt: Date | null,
): PhoneShareRequestState {
  if (
    status === "ACCEPTED" ||
    status === "SENT" ||
    status === "RECEIVED" ||
    status === "COMPLETED"
  ) {
    return "ACCEPTED";
  }
  if (status === "UNAVAILABLE" || status === "FAILED") {
    return "UNAVAILABLE";
  }
  if (requestedAt && Date.now() - requestedAt.getTime() > 10_000) {
    return "UNAVAILABLE";
  }
  return "PENDING";
}

function formatTerminalStatus(
  row: {
    state: string;
    failure_reason: string | null;
    attempts: number;
    contact_request_status: string;
    expires_at: Date;
  },
  maxAttempts: number,
): VerificationStatusResponse {
  const state = publicStateFor(row.state);
  return {
    state,
    phase: phaseFor(row.state),
    contactRequestStatus: row.contact_request_status,
    failureReason: row.failure_reason,
    attempts: row.attempts,
    maxAttempts,
    expiresAt: row.expires_at.toISOString(),
  };
}

export async function check(
  token: string,
  cancel = false,
): Promise<VerificationStatusResponse> {
  const row = await lookup(token);
  const maxAttempts = setting("VERIFICATION_MAX_ATTEMPTS", 5, 20);

  // Preserve terminal states even after expires_at passes.
  if (isTerminalState(row.state)) {
    return formatTerminalStatus(row, maxAttempts);
  }

  if (row.expires_at.getTime() <= Date.now()) {
    const expired = await prisma.whatsapp_challenges.updateMany({
      where: {
        id: row.id,
        state: { in: [...CANCELLABLE_STATES] },
      },
      data: {
        state: "EXPIRED",
        failure_reason: row.failure_reason ?? "EXPIRED",
        updated_at: new Date(),
      },
    });
    if (expired.count) {
      increment("whatsapp_expired_total");
      return {
        state: "EXPIRED",
        phase: "EXPIRED",
        contactRequestStatus: row.contact_request_status,
        failureReason: row.failure_reason ?? "EXPIRED",
        attempts: row.attempts,
        maxAttempts,
        expiresAt: row.expires_at.toISOString(),
      };
    }
    const current = await lookup(token);
    return formatTerminalStatus(current, maxAttempts);
  }

  if (cancel) {
    const result = await prisma.whatsapp_challenges.updateMany({
      where: { id: row.id, state: { in: [...CANCELLABLE_STATES] } },
      data: {
        state: "CANCELLED",
        cancelled_at: new Date(),
        failure_reason: "CANCELLED",
        updated_at: new Date(),
      },
    });
    if (!result.count) {
      // A repeated cancel must never overwrite a concurrently consumed proof.
      const current = await lookup(token);
      return formatTerminalStatus(current, maxAttempts);
    }
    return {
      state: "CANCELLED",
      phase: "CANCELLED",
      contactRequestStatus: row.contact_request_status,
      failureReason: "CANCELLED",
      attempts: row.attempts,
      maxAttempts,
      expiresAt: row.expires_at.toISOString(),
    };
  }

  if (
    row.state === "WAITING_FOR_CONTACT_SHARE" ||
    row.state === "CONTACT_RECEIVED"
  ) {
    return {
      state: "PENDING",
      phase: phaseFor(row.state),
      phoneRequired: true,
      phoneShareRequest: derivePhoneShareRequest(
        row.contact_request_status,
        row.contact_requested_at,
      ),
      contactRequestStatus: row.contact_request_status,
      failureReason: row.failure_reason,
      attempts: row.attempts,
      maxAttempts,
      expiresAt: row.expires_at.toISOString(),
    };
  }

  if (row.state === "PHONE_MISMATCH") {
    return {
      state: "PENDING",
      phase: "PHONE_MISMATCH",
      phoneRequired: row.sender_identity_type === "bsuid",
      ...(row.sender_identity_type === "bsuid" && {
        phoneShareRequest: derivePhoneShareRequest(
          row.contact_request_status,
          row.contact_requested_at,
        ),
      }),
      contactRequestStatus: row.contact_request_status,
      failureReason: row.failure_reason ?? "PHONE_MISMATCH",
      attempts: row.attempts,
      maxAttempts,
      expiresAt: row.expires_at.toISOString(),
    };
  }

  // Backward compatibility for legacy hidden-sender rows created before the schema upgrade.
  if (row.state === "PENDING") {
    const detected = digest("phone-required", row.id);
    const accepted = digest("phone-request-accepted", row.id);
    const unavailable = digest("phone-request-unavailable", row.id);
    const events = await prisma.whatsapp_events.findMany({
      where: { event_hash: { in: [detected, accepted, unavailable] } },
      select: { event_hash: true, received_at: true },
    });
    const hidden = events.find((event) => event.event_hash === detected);
    if (hidden) {
      const acceptedByMeta = events.some(
        (event) => event.event_hash === accepted,
      );
      const timedOut = Date.now() - hidden.received_at.getTime() > 10_000;
      const requestUnavailable =
        timedOut ||
        events.some((event) => event.event_hash === unavailable);
      let phoneShareRequest: PhoneShareRequestState = "PENDING";
      if (acceptedByMeta) phoneShareRequest = "ACCEPTED";
      else if (requestUnavailable) phoneShareRequest = "UNAVAILABLE";
      return {
        state: "PENDING",
        phase: "WAITING_FOR_CONTACT_SHARE",
        phoneRequired: true,
        phoneShareRequest,
        contactRequestStatus: phoneShareRequest,
        failureReason: row.failure_reason,
        attempts: row.attempts,
        maxAttempts,
        expiresAt: row.expires_at.toISOString(),
      };
    }
  }

  return {
    state: publicStateFor(row.state),
    phase: phaseFor(row.state),
    contactRequestStatus: row.contact_request_status,
    failureReason: row.failure_reason,
    attempts: row.attempts,
    maxAttempts,
    expiresAt: row.expires_at.toISOString(),
  };
}

export async function consume(
  token: string,
  purpose: string,
  actor: string | null,
  phone?: string,
) {
  const row = await lookup(token);
  if (
    row.purpose !== purpose ||
    row.actor !== actor ||
    (phone && phone !== row.phone) ||
    row.state !== "VERIFIED"
  ) {
    throw denied();
  }
  const changed = await prisma.$executeRaw`UPDATE whatsapp_challenges
    SET state='CONSUMED', consumed_at=clock_timestamp(), updated_at=clock_timestamp()
    WHERE id=${row.id}::uuid AND state='VERIFIED' AND expires_at>clock_timestamp()`;
  if (changed !== 1) throw denied();
  metric("consumed");
  observe("whatsapp_completion_seconds", (Date.now() - row.created_at.getTime()) / 1000);
  return { phone: row.phone, authTime: Math.floor(row.verified_at!.getTime() / 1000) };
}

export async function cleanupWhatsApp() {
  const now = new Date();
  const cutoff = new Date(now.getTime() - 90 * 86400000);
  await prisma.whatsapp_dispatch.deleteMany({
    where: {
      next_at: { lt: cutoff },
      OR: [{ reserved_at: null }, { reserved_at: { lt: cutoff } }],
    },
  });
  await prisma.whatsapp_consent.deleteMany({
    where: { valid_until: { gt: new Date(0), lt: cutoff } },
  });
  // Mark expired active/verified rows EXPIRED first so returning clients observe EXPIRED
  // for up to 24 hours instead of VERIFICATION_INVALID.
  const expired = await prisma.whatsapp_challenges.updateMany({
    where: {
      expires_at: { lte: now },
      state: { in: [...CANCELLABLE_STATES] },
    },
    data: {
      state: "EXPIRED",
      failure_reason: "EXPIRED",
      updated_at: now,
    },
  });
  if (expired.count) increment("whatsapp_expired_total", {}, expired.count);
  await prisma.whatsapp_challenges.deleteMany({
    where: { expires_at: { lt: new Date(now.getTime() - 86400000) } },
  });
  await prisma.whatsapp_events.deleteMany({
    where: { received_at: { lt: new Date(now.getTime() - 8 * 86400000) } },
  });
}
