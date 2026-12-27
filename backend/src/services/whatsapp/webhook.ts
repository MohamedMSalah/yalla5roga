import { createHmac } from "node:crypto";
import { z } from "zod";
import { prisma } from "../../config/database.js";
import { tryNormalizePhoneNumber } from "../phone/normalize-phone.js";
import { resolveSenderIdentity, type SenderIdentity } from "./identity.js";
import {
  buildRecipientTarget,
  canSendAutoReply,
  hasArabicText,
  replyText,
  sendWhatsAppText,
  type VerificationReplyKind,
} from "./messages.js";
import { isTimestampFresh, requestPhoneShare } from "./phone-share.js";
import {
  digest,
  equal,
  message,
  metric,
  reverse,
  setting,
} from "./verification.js";

export function signed(raw: Buffer, signature: string, secret: string) {
  return (
    /^sha256=[a-f0-9]{64}$/.test(signature) &&
    equal(
      signature,
      "sha256=" + createHmac("sha256", secret).update(raw).digest("hex"),
    )
  );
}

const id = z.string().min(1).max(512);
const payload = z.object({
  object: z.literal("whatsapp_business_account"),
  entry: z.array(
    z.object({
      id,
      changes: z.array(z.object({ field: z.string(), value: z.unknown() })),
    }),
  ),
});

const sharedContactPhoneSchema = z.object({
  phone: z.string().optional(),
  wa_id: z.string().optional(),
  type: z.string().optional(),
});

const sharedContactSchema = z.object({
  origin: z.string().optional(),
  vcard: z.unknown().optional(),
  name: z
    .object({
      formatted_name: z.string().optional(),
    })
    .optional(),
  phones: z.array(sharedContactPhoneSchema).optional(),
});

const messageContextSchema = z.object({
  id: id.optional(),
  from: z.string().optional(),
  forwarded: z.boolean().optional(),
  frequently_forwarded: z.boolean().optional(),
});

const messages = z.object({
  messaging_product: z.literal("whatsapp"),
  metadata: z.object({ phone_number_id: id }),
  contacts: z
    .array(
      z.object({
        wa_id: z.string().nullish(),
        user_id: z.string().nullish(),
        parent_user_id: z.string().nullish(),
        profile: z
          .object({
            name: z.string().nullish(),
            username: z.string().nullish(),
          })
          .optional(),
      }),
    )
    .optional(),
  messages: z
    .array(
      z.object({
        id,
        type: z.string(),
        timestamp: z.string().optional(),
        from: z.string().nullish(),
        from_user_id: z.string().nullish(),
        group_id: z.string().nullish(),
        context: messageContextSchema.optional(),
        text: z.object({ body: z.string() }).optional(),
        contacts: z.array(sharedContactSchema).optional(),
      }),
    )
    .default([]),
  statuses: z
    .array(
      z.object({
        id,
        status: z.string(),
        biz_opaque_callback_data: z.string().optional(),
      }),
    )
    .default([]),
});

type InboundMessage = z.infer<typeof messages>["messages"][number];
type ValidSender = Extract<
  SenderIdentity,
  { kind: "phone_only" | "bsuid_only" | "both" }
>;

const statuses = ["sending", "sent", "failed", "delivered", "read"];
const ACTIVE_STATES = [
  "PENDING",
  "WAITING_FOR_CONTACT_SHARE",
  "CONTACT_RECEIVED",
  "PHONE_MISMATCH",
] as const;

const CONTACT_ELIGIBLE_STATES = [
  "WAITING_FOR_CONTACT_SHARE",
  "PHONE_MISMATCH",
] as const;

const OPT_IN_MESSAGES = [
  "I agree to receive group, outing and event invitations from Yalla 5roga on WhatsApp",
  "أوافق على استلام دعوات المجموعات والخروجات والمناسبات من يلا خروجة عبر واتساب",
];

const STOP_PATTERN = /^(stop|unsubscribe|cancel|إلغاء|الغاء|توقف|إيقاف)$/i;
class ContactRequestPending extends Error {}

export type WebhookDeps = {
  db?: typeof prisma;
  fetchImpl?: typeof fetch;
  now?: () => number;
  allowAutoReply?: (senderKey: string) => Promise<boolean>;
};

function senderKeyFor(sender: ValidSender): string {
  return sender.kind === "bsuid_only" ? sender.bsuid : sender.phone;
}

function normalizeWaId(waId: string | undefined): string | null {
  if (!waId || !/^[1-9]\d{6,14}$/.test(waId)) return null;
  return tryNormalizePhoneNumber("+" + waId);
}

/**
 * Only accept the native self-share origin. For an omitted nested WhatsApp ID,
 * require the signed sender number corroborated by the envelope and the BSUID.
 * All metrics are fixed categories, never values from the contact.
 */
function officialContactPhone(
  item: InboundMessage,
  sender: ValidSender,
  pairedSender: boolean,
): string | null {
  if (item.context?.forwarded || item.context?.frequently_forwarded) return null;
  metric(sender.kind === "both" ? "contact_sender_both" : "contact_sender_scoped");
  if (item.contacts?.length !== 1) {
    metric("contact_card_count_invalid");
    return null;
  }
  const [card] = item.contacts;
  metric(card.origin === "contact_request" ? "contact_origin_request"
    : card.origin === "other" ? "contact_origin_other" : "contact_origin_unknown");
  if (card.vcard !== undefined) metric("contact_vcard_present");
  if (!card.phones?.length) metric("contact_phones_absent");
  if (card.origin !== "contact_request" || !card.phones?.length) return null;
  // A live native response included vcard even with origin=contact_request.
  // Ignore its contents. Require the same signed phone AND BSUID in the message
  // and its envelope, plus a single consistent structured number in this case.
  if (card.vcard !== undefined && (!pairedSender || card.phones.length !== 1)) {
    metric("contact_vcard_uncorroborated");
    return null;
  }

  const verified = new Set<string>();
  for (const entry of card.phones) {
    const waPhone = normalizeWaId(entry.wa_id);
    const displayPhone = entry.phone
      ? normalizeWaId(entry.phone) ?? tryNormalizePhoneNumber(entry.phone)
      : null;
    if (entry.wa_id === undefined && card.phones.length === 1 && pairedSender && sender.kind === "both"
        && displayPhone === sender.phone) {
      metric("contact_phone_corroborated");
      return sender.phone;
    }
    if (!waPhone || (entry.phone !== undefined && displayPhone !== waPhone)) {
      metric(!waPhone ? "contact_wa_id_invalid" : "contact_display_conflict");
      return null;
    }
    verified.add(waPhone);
  }
  if (verified.size !== 1) {
    metric("contact_numbers_ambiguous");
    return null;
  }
  const [phone] = verified;
  const observed = sender.kind === "bsuid_only" ? sender.phoneHint : sender.phone;
  if (observed && observed !== phone) {
    metric("contact_envelope_conflict");
    return null;
  }
  metric("contact_card_consistent");
  return phone;
}

async function handleContactMessage(
  item: InboundMessage,
  sender: ValidSender,
  deps: Required<WebhookDeps>,
  pairedSender: boolean,
) {
  const { db, fetchImpl, now, allowAutoReply } = deps;
  try {
    reverse();
  } catch {
    return;
  }
  const nowMs = now();
  const nowDate = new Date(nowMs);
  const replyKey = senderKeyFor(sender);
  const target = buildRecipientTarget(sender);
  const eventHash = digest("in", item.id);
  const requestHash = item.context?.id ? digest("out", item.context.id) : null;

  const outcome = await db.$transaction(async (tx): Promise<{
    kind: VerificationReplyKind;
    ar: boolean;
    limited?: boolean;
  } | null> => {
    if (!await claimInbound(tx, eventHash)) return null;

    if (sender.kind === "phone_only") {
      metric("contact_unsolicited_rejected");
      return { kind: "no_active_session", ar: false, limited: true };
    }
    const bsuidHash = digest("bsuid", sender.bsuid);
    const shared = officialContactPhone(item, sender, pairedSender);
    if (!requestHash) {
      // Meta's native self-share example omits context.id. Never infer a session
      // from the shared number or pick the most recently requested challenge.
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${bsuidHash}, 27))`;
      // An older prompt may expire in transit. Reject overlap at the signed
      // event second as well as at receive time, including cancelled prompts.
      if (!item.timestamp || !/^\d{10}$/.test(item.timestamp)) return null;
      const eventSecond = Number(item.timestamp) * 1000;
      const prompts = await tx.whatsapp_challenges.findMany({
        where: {
          sender_bsuid_hash: bsuidHash,
          contact_request_status: { in: ["PENDING", "ACCEPTED", "RECEIVED", "COMPLETED"] },
          expires_at: { gt: new Date(Math.min(eventSecond, nowMs)) },
        },
        select: { language: true },
        take: 2,
      });
      if (prompts.length > 1) {
        metric("contact_ambiguous");
        if (prompts[0].language !== prompts[1].language) return null;
        return { kind: "verification_pending", ar: prompts[0].language === "ar", limited: true };
      }
    }
    const lookup = {
      sender_bsuid_hash: bsuidHash,
      contact_request_status: { in: ["ACCEPTED", "RECEIVED"] },
      ...(requestHash
        ? { contact_request_message_id_hash: requestHash }
        : { expires_at: { gt: nowDate } }),
    };
    const candidates = await tx.whatsapp_challenges.findMany({
      where: {
        ...lookup,
        state: { in: [...CONTACT_ELIGIBLE_STATES] },
      },
      take: 2,
    });

    if (candidates.length !== 1) {
      if (!candidates.length && shared) {
        const pending = await tx.whatsapp_challenges.findFirst({
          where: {
            sender_bsuid_hash: bsuidHash,
            state: "WAITING_FOR_CONTACT_SHARE",
            contact_request_status: "PENDING",
            contact_requested_at: { gt: new Date(nowMs - 10_000) },
            expires_at: { gt: nowDate },
          },
          select: { contact_requested_at: true },
        });
        if (pending?.contact_requested_at &&
            isTimestampFresh(item.timestamp, pending.contact_requested_at, nowMs)) {
          // Roll back the event claim so the same delivery can be retried.
          throw new ContactRequestPending();
        }
      }
      metric(requestHash ? "contact_wrong_session_rejected" : "contact_unbound");
      return { kind: "no_active_session", ar: false, limited: true };
    }
    const [active] = candidates;
    const ar = active.language === "ar";
    if (active.expires_at <= nowDate) {
      metric("contact_after_expiry");
      return { kind: "expired", ar, limited: true };
    }
    if (!active.contact_requested_at ||
        Number(item.timestamp) * 1000 >= active.expires_at.getTime() ||
        !isTimestampFresh(item.timestamp, active.contact_requested_at, nowMs) ||
        Number(item.timestamp) < Math.floor(active.contact_requested_at.getTime() / 1000)) {
      metric("contact_stale_rejected");
      return null;
    }

    if (shared === null) {
      metric(item.context?.forwarded || item.context?.frequently_forwarded
        ? "contact_forwarded_rejected" : "contact_invalid_rejected");
      return { kind: "invalid_contact", ar, limited: true };
    }

    const limit = setting("VERIFICATION_MAX_ATTEMPTS", 5, 20);
    const matched = shared === active.phone;
    const boundRequest = active.contact_request_message_id_hash;
    if (!boundRequest || (requestHash && requestHash !== boundRequest)) return null;
    if (!requestHash && active.contact_request_status !== "ACCEPTED") return null;
    metric(requestHash ? "contact_referenced" : "contact_unique_sender");

    const changed = await tx.$queryRaw<{ state: string }[]>`
      UPDATE whatsapp_challenges
      SET contact_received_at = ${nowDate},
          contact_sharing_origin = 'contact_request',
          attempts = attempts + 1,
          state = CASE WHEN ${matched} THEN 'VERIFIED'
              WHEN attempts + 1 >= ${limit} THEN 'FAILED'
              ELSE 'PHONE_MISMATCH' END,
          contact_request_status = CASE WHEN ${matched} THEN 'COMPLETED' ELSE 'RECEIVED' END,
          sender_identity_type = ${sender.kind === "both" ? "both" : "bsuid"},
          verified_at = CASE WHEN ${matched} THEN ${nowDate} ELSE NULL END,
          verified_message_id_hash = CASE WHEN ${matched} THEN ${eventHash} ELSE verified_message_id_hash END,
          failed_at = CASE WHEN NOT ${matched} AND attempts + 1 >= ${limit} THEN ${nowDate} ELSE failed_at END,
          failure_reason = CASE WHEN ${matched} THEN NULL
              WHEN attempts + 1 >= ${limit} THEN 'MAX_ATTEMPTS'
              ELSE 'PHONE_MISMATCH' END,
          updated_at = ${nowDate}
      WHERE id = ${active.id}::uuid
        AND sender_bsuid_hash = ${bsuidHash}
        AND contact_request_message_id_hash = ${boundRequest}
        AND contact_request_status IN ('ACCEPTED', 'RECEIVED')
        AND state IN ('WAITING_FOR_CONTACT_SHARE', 'CONTACT_RECEIVED', 'PHONE_MISMATCH')
        AND expires_at > clock_timestamp()
        AND attempts < ${limit}
      RETURNING state`;
    switch (changed[0]?.state) {
      case "VERIFIED":
        metric("verified");
        metric("contact_verified");
        return { kind: "verified", ar };
      case "PHONE_MISMATCH":
        metric("contact_phone_mismatch");
        return { kind: "phone_mismatch", ar };
      case "FAILED":
        metric("contact_max_attempts");
        return { kind: "max_attempts", ar };
      default:
        return null;
    }
  });
  if (outcome && (!outcome.limited || await allowAutoReply(replyKey))) {
    await sendWhatsAppText(target, replyText(outcome.kind, outcome.ar), fetchImpl);
  }
}

async function claimInbound(
  db: Pick<typeof prisma, "whatsapp_events">,
  eventHash: string,
): Promise<boolean> {
  const added = await db.whatsapp_events.createMany({
    data: [{ event_hash: eventHash }],
    skipDuplicates: true,
  });
  if (!added.count) metric("duplicate");
  return added.count > 0;
}

async function handleTextMessage(
  item: InboundMessage,
  sender: ValidSender,
  deps: Required<WebhookDeps>,
) {
  const { db, fetchImpl, now, allowAutoReply } = deps;
  const nowMs = now();
  const target = buildRecipientTarget(sender);
  const replyKey = senderKeyFor(sender);
  const text = item.text?.body?.trim() ?? "";
  const code = /Y5R-([\w-]{32})/.exec(text)?.[1];
  const textAr = hasArabicText(text);
  const msgHash = digest("in", item.id);
  const exactDraft = code && (text === message(code, false) || text === message(code, true));
  if (exactDraft && (item.context?.forwarded || item.context?.frequently_forwarded)) {
    metric("forwarded_verification_rejected");
    return;
  }

  if (sender.kind === "bsuid_only") {
    metric("scoped_sender");
    if (!exactDraft) {
      if (!await claimInbound(db, msgHash)) return;
      if (text.includes("Y5R-")) {
        if (await allowAutoReply(replyKey)) {
          await sendWhatsAppText(
            target,
            replyText("invalid_code", textAr),
            fetchImpl,
          );
        }
        return;
      }
      const bsuidHash = digest("bsuid", sender.bsuid);
      const pending = await db.whatsapp_challenges.findFirst({
        where: {
          sender_bsuid_hash: bsuidHash,
          state: { in: [...ACTIVE_STATES] },
          expires_at: { gt: new Date(nowMs) },
        },
        orderBy: { updated_at: "desc" },
        select: { state: true, language: true },
      });
      if (await allowAutoReply(replyKey)) {
        const ar = pending ? pending.language === "ar" : textAr;
        const kind =
          pending?.state === "WAITING_FOR_CONTACT_SHARE" ||
          pending?.state === "PHONE_MISMATCH"
            ? "contact_required"
            : pending
              ? "verification_pending"
              : "no_active_session";
        await sendWhatsAppText(target, replyText(kind, ar), fetchImpl);
      }
      return;
    }
    await requestPhoneShare(sender.bsuid, text, item.id, item.timestamp, deps);
    return;
  }

  metric(sender.kind === "both" ? "dual_sender" : "phone_sender");
  const phone = sender.phone;
  const stop = STOP_PATTERN.test(text);
  const optIn = OPT_IN_MESSAGES.indexOf(text);

  if (!exactDraft && !await claimInbound(db, msgHash)) return;

  if (optIn >= 0) {
    const age = nowMs - Number(item.timestamp) * 1000;
    if (!Number.isFinite(age) || age < -60_000 || age > 300_000) return;
    const phone_hash = digest("consent", phone);
    // A delayed opt-in must never override a later STOP. Require manual re-enrollment after revocation.
    await db.whatsapp_consent.createMany({
      data: [
        {
          phone_hash,
          language: optIn ? "ar" : "en",
          evidence: "invites-v1:" + digest("in", item.id),
          valid_until: new Date(nowMs + 90 * 86400000),
        },
      ],
      skipDuplicates: true,
    });
    return;
  }

  if (stop) {
    const phone_hash = digest("consent", phone);
    await db.whatsapp_consent.upsert({
      where: { phone_hash },
      create: { phone_hash, valid_until: new Date(0) },
      update: {
        valid_until: new Date(0),
        updated_at: new Date(nowMs),
        evidence: null,
      },
    });
    metric("opt_out");
    return;
  }

  if (!code) {
    if (text.includes("Y5R-")) {
      if (await allowAutoReply(replyKey)) {
        await sendWhatsAppText(
          target,
          replyText("invalid_code", textAr),
          fetchImpl,
        );
      }
      return;
    }
    if (await allowAutoReply(replyKey)) {
      await sendWhatsAppText(
        target,
        replyText("unexpected_message", textAr),
        fetchImpl,
      );
    }
    return;
  }

  if (message(code, false) !== text && message(code, true) !== text) {
    metric("tampered_message_rejected");
    if (await allowAutoReply(replyKey)) {
      await sendWhatsAppText(
        target,
        replyText("invalid_code", textAr),
        fetchImpl,
      );
    }
    return;
  }

  try {
    reverse();
  } catch {
    return;
  }

  metric("incoming");
  const codeHash = digest("code", code);
  const existing = await db.whatsapp_challenges.findUnique({
    where: { code_hash: codeHash },
    select: {
      id: true,
      phone: true,
      state: true,
      language: true,
      created_at: true,
      expires_at: true,
      sender_bsuid_hash: true,
    },
  });

  if (!existing) {
    if (!await claimInbound(db, msgHash)) return;
    metric("rejected");
    if (await allowAutoReply(replyKey)) {
      await sendWhatsAppText(
        target,
        replyText("invalid_code", textAr),
        fetchImpl,
      );
    }
    return;
  }

  const ar = existing.language === "ar";
  if (existing.state === "VERIFIED" || existing.state === "CONSUMED") {
    if (await claimInbound(db, msgHash) && existing.phone === phone && (await allowAutoReply(replyKey))) {
      await sendWhatsAppText(
        target,
        replyText("already_verified", ar),
        fetchImpl,
      );
    }
    return;
  }
  if ((["CANCELLED", "FAILED", "EXPIRED"].includes(existing.state) ||
       existing.expires_at.getTime() <= nowMs) && !await claimInbound(db, msgHash)) return;
  if (existing.state === "CANCELLED") {
    if (await allowAutoReply(replyKey)) {
      await sendWhatsAppText(target, replyText("cancelled", ar), fetchImpl);
    }
    return;
  }
  if (existing.state === "FAILED") {
    if (await allowAutoReply(replyKey)) {
      await sendWhatsAppText(target, replyText("max_attempts", ar), fetchImpl);
    }
    return;
  }
  if (existing.state === "EXPIRED" || existing.expires_at.getTime() <= nowMs) {
    await db.whatsapp_challenges.updateMany({
      where: { id: existing.id, state: { in: [...ACTIVE_STATES] } },
      data: {
        state: "EXPIRED",
        failure_reason: "EXPIRED",
        updated_at: new Date(nowMs),
      },
    });
    metric("rejected");
    if (await allowAutoReply(replyKey)) {
      await sendWhatsAppText(target, replyText("expired", ar), fetchImpl);
    }
    return;
  }

  if (!isTimestampFresh(item.timestamp, existing.created_at, nowMs)) {
    metric("stale_message_rejected");
    return;
  }

  const limit = setting("VERIFICATION_MAX_ATTEMPTS", 5, 20);
  const matched = existing.phone === phone;
  const nowDate = new Date(nowMs);
  const bsuidHash = sender.kind === "both" ? digest("bsuid", sender.bsuid) : null;

  const changed = await db.$transaction(async (tx) => {
    if (!await claimInbound(tx, msgHash)) return [];
    return tx.$queryRaw<{ state: string }[]>`
    UPDATE whatsapp_challenges
    SET
      attempts = attempts + 1,
      state = CASE
        WHEN ${matched} THEN 'VERIFIED'
        WHEN attempts + 1 >= ${limit} THEN 'FAILED'
        ELSE 'PHONE_MISMATCH'
      END,
      sender_identity_type = ${sender.kind === "both" ? "both" : "phone"},
      sender_bsuid_hash = CASE WHEN ${matched} THEN COALESCE(${bsuidHash}::text, sender_bsuid_hash) ELSE sender_bsuid_hash END,
      verified_at = CASE WHEN ${matched} THEN ${nowDate} ELSE NULL END,
      verified_message_id_hash = CASE WHEN ${matched} THEN ${msgHash} ELSE verified_message_id_hash END,
      failed_at = CASE WHEN NOT ${matched} AND attempts + 1 >= ${limit} THEN ${nowDate} ELSE failed_at END,
      failure_reason = CASE
        WHEN ${matched} THEN NULL
        WHEN attempts + 1 >= ${limit} THEN 'MAX_ATTEMPTS'
        ELSE 'PHONE_MISMATCH'
      END,
      updated_at = ${nowDate}
    WHERE id = ${existing.id}::uuid
      AND state IN ('PENDING', 'WAITING_FOR_CONTACT_SHARE', 'CONTACT_RECEIVED', 'PHONE_MISMATCH')
      AND (${bsuidHash}::text IS NULL OR sender_bsuid_hash IS NULL OR sender_bsuid_hash = ${bsuidHash})
      AND expires_at > clock_timestamp()
      AND attempts < ${limit}
    RETURNING state`;
  });

  const nextState = changed[0]?.state;
  if (nextState === "VERIFIED") {
    metric("verified");
    await sendWhatsAppText(target, replyText("verified", ar), fetchImpl);
  } else if (nextState === "PHONE_MISMATCH") {
    metric("rejected");
    await sendWhatsAppText(target, replyText("phone_mismatch", ar), fetchImpl);
  } else if (nextState === "FAILED") {
    metric("rejected");
    await sendWhatsAppText(target, replyText("max_attempts", ar), fetchImpl);
  } else {
    metric("rejected");
  }
}

export async function receive(raw: Buffer, deps: WebhookDeps = {}) {
  const resolvedDeps: Required<WebhookDeps> = {
    db: deps.db ?? prisma,
    fetchImpl: deps.fetchImpl ?? fetch,
    now: deps.now ?? Date.now,
    allowAutoReply: deps.allowAutoReply ?? canSendAutoReply,
  };
  const { db, fetchImpl, allowAutoReply } = resolvedDeps;

  let input: unknown;
  try {
    input = JSON.parse(raw.toString("utf8"));
  } catch {
    return 400;
  }
  const body = payload.safeParse(input);
  if (!body.success) return 400;

  const batches = [];
  for (const entry of body.data.entry) {
    if (entry.id !== process.env.WHATSAPP_BUSINESS_ACCOUNT_ID) {
      metric("account_mismatch");
      return 403;
    }
    for (const change of entry.changes) {
      if (change.field !== "messages") continue;
      const result = messages.safeParse(change.value);
      if (!result.success) return 400;
      if (
        result.data.metadata.phone_number_id !==
        process.env.WHATSAPP_PHONE_NUMBER_ID
      ) {
        metric("destination_mismatch");
        return 403;
      }
      batches.push(result.data);
    }
  }

  for (const batch of batches) {
    // Count only fully validated deliveries. Never label metrics with provider or sender IDs.
    if (batch.messages.length) metric("messages_received");

    for (const item of batch.messages) {
      if (item.group_id) {
        metric("group_message_ignored");
        continue;
      }
      const sender = resolveSenderIdentity(item, batch.contacts);
      if (item.from_user_id && !item.from) metric("inbound_without_from");
      if (sender.kind === "invalid") {
        metric(
          sender.reason === "contact_mismatch"
            ? "sender_mismatch"
            : "invalid_sender",
        );
        continue;
      }

      if (item.type === "contacts") {
        metric(item.context?.id ? "contact_with_context" : "contact_without_context");
        try {
          const pairedSender = sender.kind === "both" && batch.contacts?.length === 1 &&
            batch.contacts[0].user_id === sender.bsuid && batch.contacts[0].wa_id === sender.waId;
          await handleContactMessage(item, sender, resolvedDeps, pairedSender);
        } catch (error) {
          if (error instanceof ContactRequestPending) return 503;
          throw error;
        }
        continue;
      }

      if (item.type === "text") {
        await handleTextMessage(item, sender, resolvedDeps);
        continue;
      }

      // Deduplicate unsupported incoming message types and send at most one rate-limited hint.
      const added = await db.whatsapp_events.createMany({
        data: [{ event_hash: digest("in", item.id) }],
        skipDuplicates: true,
      });
      if (!added.count) {
        metric("duplicate");
        continue;
      }
      metric("unsupported_message_type");
      const key = senderKeyFor(sender);
      if (await allowAutoReply(key)) {
        await sendWhatsAppText(
          buildRecipientTarget(sender),
          replyText("unexpected_message", false),
          fetchImpl,
        );
      }
    }

    for (const s of batch.statuses) {
      const rank = statuses.indexOf(s.status);
      if (rank < 1) continue;
      await db.$transaction(async (tx) => {
        if (s.status === "failed") {
          await tx.whatsapp_challenges.updateMany({
            where: {
              contact_request_message_id_hash: digest("out", s.id),
              contact_request_status: "ACCEPTED",
              state: "WAITING_FOR_CONTACT_SHARE",
            },
            data: { contact_request_status: "FAILED", updated_at: new Date(resolvedDeps.now()) },
          });
        }
        const callback = z.string().uuid().safeParse(s.biz_opaque_callback_data);
        if (callback.success) {
          await tx.whatsapp_dispatch.updateMany({
            where: {
              invitation_id: callback.data,
              provider_id: null,
              state: { in: ["unknown", "sending"] },
            },
            data: { provider_id: s.id, state: "sending" },
          });
        }
        const row = await tx.whatsapp_dispatch.findUnique({
          where: { provider_id: s.id },
        });
        if (!row) return;
        const added = await tx.whatsapp_events.createMany({
          data: [{ event_hash: digest(s.status, s.id) }],
          skipDuplicates: true,
        });
        if (!added.count) {
          metric("duplicate");
          return;
        }
        const result = await tx.whatsapp_dispatch.updateMany({
          where: { provider_id: s.id, state: { in: statuses.slice(0, rank) } },
          data: { state: s.status },
        });
        if (result.count) metric("invitation_" + s.status);
      });
    }
  }
  return 200;
}
