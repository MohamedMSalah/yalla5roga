import { PasswordRecoveryRepository } from "../../repositories/auth/password-recovery.repository.js";
import type { SenderIdentity } from "./identity.js";
import { digest, metric } from "./verification.js";

export type VerificationReplyKind =
  | "contact_request"
  | "phone_mismatch"
  | "verified"
  | "invalid_code"
  | "expired"
  | "already_verified"
  | "contact_unsupported"
  | "invalid_contact"
  | "contact_required"
  | "contact_resend"
  | "verification_pending"
  | "max_attempts"
  | "service_failure"
  | "cancelled"
  | "unexpected_message"
  | "no_active_session";

export type RecipientTarget = { to: string } | { recipient: string };

export type ContactRequestSendResult =
  | { status: "ACCEPTED"; messageId: string }
  | {
      status: "UNAVAILABLE";
      reason: "disabled" | "permission_denied" | "unsupported" | "failed";
      errorCode?: number;
    };

export type TextSendResult =
  | { status: "SENT"; messageId: string }
  | { status: "SKIPPED" | "FAILED"; errorCode?: number };

const autoReplyLimiter = new PasswordRecoveryRepository();

export function hasArabicText(text: string): boolean {
  return /[\u0600-\u06FF]/.test(text);
}

/**
 * Builds the localized Arabic or English WhatsApp message for each verification state.
 */
export function replyText(kind: VerificationReplyKind, ar: boolean): string {
  switch (kind) {
    case "contact_request":
      return ar
        ? "استلمنا كود التحقق الخاص بك، ولكن لم نتمكن من تأكيد رقم هاتفك.\n\nيرجى مشاركة رقم هاتفك الشخصي عبر واتساب لإكمال التحقق في يلا خروجة."
        : "We received your verification code, but we couldn't confirm your phone number.\n\nPlease share your own phone number using WhatsApp to complete your Yalla 5roga verification.";
    case "phone_mismatch":
      return ar
        ? "رقم الواتساب الذي تمت مشاركته لا يطابق الرقم المسجل في التطبيق. يرجى التحقق من الرقم والمحاولة مرة أخرى."
        : "Your shared WhatsApp number does not match the number entered in the app. Please check your phone number and try again.";
    case "verified":
      return ar
        ? "تم التحقق من رقم هاتفك بنجاح. يمكنك الآن العودة إلى تطبيق يلا خروجة."
        : "Your phone number has been successfully verified. You can now return to Yalla 5roga.";
    case "invalid_code":
      return ar
        ? "كود التحقق غير صحيح أو غير مكتمل. من فضلك افتح تطبيق يلا خروجة وأرسل رسالة التحقق الجاهزة دون تعديل."
        : "The verification code is invalid or incomplete. Please return to the Yalla 5roga app and send the prefilled verification message without editing it.";
    case "expired":
      return ar
        ? "انتهت صلاحية جلسة التحقق. من فضلك ارجع إلى تطبيق يلا خروجة وابدأ طلب تحقق جديد."
        : "Your verification session has expired. Please return to the Yalla 5roga app and start a new verification request.";
    case "already_verified":
      return ar
        ? "تم التحقق من رقم هاتفك بالفعل ✅\nيمكنك العودة إلى تطبيق يلا خروجة للمتابعة."
        : "Your phone number has already been verified ✅\nYou can return to the Yalla 5roga app to continue.";
    case "contact_unsupported":
      return ar
        ? "زر مشاركة معلومات الاتصال غير متاح حاليًا. إذا أمكن إظهار رقمك لهذه المحادثة، ارجع إلى التطبيق واضغط على إعادة إرسال رسالة التحقق."
        : "Share Contact Info is unavailable. If you can make your number visible to this chat, return to the app and tap Resend Verification Message.";
    case "invalid_contact":
      return ar
        ? "لم نتمكن من قبول جهة الاتصال المرسلة. من فضلك استخدم زر مشاركة معلومات الاتصال الرسمي فقط لاستكمال التحقق."
        : "We couldn't accept the shared contact card. Please use only the official Share Contact Info button to complete verification.";
    case "contact_required":
      return ar
        ? "لم نتمكن من التحقق من رقمك بعد. من فضلك اضغط على زر مشاركة معلومات الاتصال في هذه المحادثة لاستكمال التحقق."
        : "We still need your contact information to verify your number. Please tap the Share Contact Info button in this chat to continue.";
    case "contact_resend":
      return ar
        ? "استلمنا معلومات الاتصال. ارجع إلى تطبيق يلا خروجة واضغط على إعادة إرسال رسالة التحقق لإكمال التأكيد."
        : "We received your contact information. Return to Yalla 5roga and tap Resend Verification Message to finish verification.";
    case "verification_pending":
      return ar
        ? "طلب التحقق الخاص بك قيد المعالجة. من فضلك ارجع إلى تطبيق يلا خروجة لمتابعة الحالة."
        : "Your verification request is still pending. Please return to the Yalla 5roga app to check the status.";
    case "max_attempts":
      return ar
        ? "تم تجاوز الحد الأقصى لمحاولات التحقق. من فضلك ارجع إلى تطبيق يلا خروجة وابدأ طلب تحقق جديد لاحقاً."
        : "Maximum verification attempts exceeded. Please return to the Yalla 5roga app and start a new verification request later.";
    case "service_failure":
      return ar
        ? "نواجه مشكلة تقنية مؤقتة حالياً. من فضلك حاول مرة أخرى بعد قليل من داخل تطبيق يلا خروجة."
        : "We're experiencing a temporary service issue. Please try again shortly from the Yalla 5roga app.";
    case "cancelled":
      return ar
        ? "تم إلغاء طلب التحقق هذا. إذا كنت لا تزال بحاجة للتحقق، ابدأ طلباً جديداً من تطبيق يلا خروجة."
        : "This verification request has been cancelled. If you still need to verify, start a new request from the Yalla 5roga app.";
    case "unexpected_message":
      return ar
        ? "هذا الرقم مخصص للتحقق من حسابات يلا خروجة فقط. لاستكمال التحقق، ابدأ الطلب من داخل التطبيق وأرسل الرسالة الجاهزة كما هي."
        : "This number is for Yalla 5roga account verification only. To verify your phone, start a request in the app and send the prefilled message as-is.";
    case "no_active_session":
      return ar
        ? "لا توجد جلسة تحقق نشطة مرتبطة بهذه المحادثة حالياً. من فضلك افتح تطبيق يلا خروجة وابدأ طلب تحقق جديد."
        : "There is no active verification session linked to this chat. Please open the Yalla 5roga app and start a new verification request.";
  }
}

/**
 * Selects the Meta Graph API recipient field.
 * Uses `to` when a phone number is known, and `recipient` for BSUID-only senders.
 * Never places a BSUID in `to`, and never falls back to the app-entered phone number.
 */
export function buildRecipientTarget(
  sender: Extract<SenderIdentity, { kind: "phone_only" | "bsuid_only" | "both" }>,
): RecipientTarget {
  if (sender.kind === "bsuid_only") {
    return { recipient: sender.bsuid };
  }
  return { to: sender.phone.slice(1) };
}

function graphConfig() {
  const version = process.env.WHATSAPP_GRAPH_API_VERSION ?? "";
  const token = process.env.WHATSAPP_ACCESS_TOKEN?.trim() ?? "";
  const phoneNumberId = process.env.WHATSAPP_PHONE_NUMBER_ID ?? "";
  const valid =
    Boolean(token) &&
    /^v\d+\.0$/.test(version) &&
    /^\d+$/.test(phoneNumberId);
  return { valid, version, token, phoneNumberId };
}

export function outboundConfiguration() {
  const { valid } = graphConfig();
  return {
    contactRequestsConfigured: valid && process.env.WHATSAPP_CONTACT_REQUESTS_ENABLED === "true",
    verificationRepliesConfigured: valid && process.env.WHATSAPP_REPLIES_ENABLED !== "false",
  };
}

/**
 * Sends the official Meta WhatsApp interactive `request_contact_info` button to a BSUID.
 */
export async function sendContactInfoRequest(
  bsuid: string,
  ar: boolean,
  fetchImpl: typeof fetch = fetch,
): Promise<ContactRequestSendResult> {
  const cfg = graphConfig();
  if (!outboundConfiguration().contactRequestsConfigured) {
    return { status: "UNAVAILABLE", reason: "disabled" };
  }
  try {
    const response = await fetchImpl(
      `https://graph.facebook.com/${cfg.version}/${cfg.phoneNumberId}/messages`,
      {
        method: "POST",
        redirect: "error",
        signal: AbortSignal.timeout(5000),
        headers: {
          Authorization: "Bearer " + cfg.token,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          messaging_product: "whatsapp",
          recipient_type: "individual",
          recipient: bsuid,
          type: "interactive",
          interactive: {
            type: "request_contact_info",
            body: { text: replyText("contact_request", ar) },
            action: { name: "request_contact_info" },
          },
        }),
      },
    );
    const json = (await response.json().catch(() => null)) as {
      messages?: { id?: unknown }[];
      error?: { code?: number };
    } | null;
    const messageId = json?.messages?.[0]?.id;
    if (response.ok && typeof messageId === "string" && messageId.length > 0) {
      return { status: "ACCEPTED", messageId };
    }
    const errorCode = json?.error?.code;
    if (errorCode === 10 || errorCode === 200) {
      return { status: "UNAVAILABLE", reason: "permission_denied", errorCode };
    }
    if (errorCode === 100 || errorCode === 131009 || errorCode === 131030) {
      return { status: "UNAVAILABLE", reason: "unsupported", errorCode };
    }
    return { status: "UNAVAILABLE", reason: "failed", errorCode };
  } catch {
    return { status: "UNAVAILABLE", reason: "failed" };
  }
}

/**
 * Sends a localized text reply via Meta Cloud API.
 * Non-fatal: never throws or logs message bodies, credentials, or user identifiers.
 */
export async function sendWhatsAppText(
  target: RecipientTarget,
  text: string,
  fetchImpl: typeof fetch = fetch,
): Promise<TextSendResult> {
  const cfg = graphConfig();
  if (!outboundConfiguration().verificationRepliesConfigured) {
    metric("reply_unconfigured");
    return { status: "SKIPPED" };
  }
  try {
    const response = await fetchImpl(
      `https://graph.facebook.com/${cfg.version}/${cfg.phoneNumberId}/messages`,
      {
        method: "POST",
        redirect: "error",
        signal: AbortSignal.timeout(5000),
        headers: {
          Authorization: "Bearer " + cfg.token,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          messaging_product: "whatsapp",
          recipient_type: "individual",
          ...target,
          type: "text",
          text: { body: text },
        }),
      },
    );
    const json = (await response.json().catch(() => null)) as {
      messages?: { id?: unknown }[];
      error?: { code?: number };
    } | null;
    const messageId = json?.messages?.[0]?.id;
    if (response.ok && typeof messageId === "string" && messageId.length > 0) {
      metric("reply_sent");
      return { status: "SENT", messageId };
    }
    metric("reply_failed");
    return { status: "FAILED", errorCode: json?.error?.code };
  } catch {
    metric("reply_failed");
    return { status: "FAILED" };
  }
}

/**
 * Prevents automated reply loops and spam bursts on unsolicited messages.
 * Allows at most 1 generic auto-reply per sender per 15-minute window.
 */
export async function canSendAutoReply(
  senderKey: string,
  limiter: { limit: (key: string, max: number, seconds: number, now: Date) => Promise<void> } = autoReplyLimiter,
): Promise<boolean> {
  try {
    await limiter.limit(digest("reply-limit", senderKey), 1, 900, new Date());
    return true;
  } catch {
    return false;
  }
}
