import { tryNormalizePhoneNumber } from "../phone/normalize-phone.js";

export type WebhookContact = {
  wa_id?: string | null;
  user_id?: string | null;
  parent_user_id?: string | null;
  profile?: {
    name?: string | null;
    username?: string | null;
  } | null;
};

export type SenderIdentity =
  | { kind: "phone_only"; phone: string; waId: string }
  | { kind: "bsuid_only"; bsuid: string; phoneHint?: string }
  | { kind: "both"; phone: string; waId: string; bsuid: string }
  | {
      kind: "invalid";
      reason:
        | "missing_identity"
        | "malformed_phone"
        | "malformed_bsuid"
        | "bsuid_in_phone_field"
        | "contact_mismatch";
    };

const BSUID_PATTERN = /^[A-Z]{2}\.[A-Za-z0-9._-]{1,128}$/;
const WA_ID_PATTERN = /^[1-9]\d{6,14}$/;

/**
 * Validates Meta's Business-Scoped User ID (BSUID) as an opaque identifier.
 * Supports standard (`US.1349...`) and enterprise parent (`US.ENT...`) formats.
 * Never parse or normalize a BSUID as a phone number.
 */
export function isValidBsuid(value: unknown): value is string {
  return typeof value === "string" && BSUID_PATTERN.test(value);
}

/**
 * Resolves the sender identity from an inbound WhatsApp message and its envelope contacts[].
 *
 * Security invariants:
 * - Never treats a BSUID as a phone number.
 * - Never trusts profile.name or profile.username as identity proof.
 * - Requires consistency between messages[].from / from_user_id and contacts[].wa_id / user_id.
 */
export function resolveSenderIdentity(
  item: { from?: string | null; from_user_id?: string | null },
  contacts?: readonly WebhookContact[],
): SenderIdentity {
  const rawFrom = item.from ?? null;
  const rawBsuid = item.from_user_id ?? null;

  if (!rawFrom && !rawBsuid) {
    return { kind: "invalid", reason: "missing_identity" };
  }

  let waId: string | null = null;
  let phone: string | null = null;
  if (rawFrom !== null) {
    if (rawFrom === "") {
      return { kind: "invalid", reason: "malformed_phone" };
    }
    if (isValidBsuid(rawFrom)) {
      return { kind: "invalid", reason: "bsuid_in_phone_field" };
    }
    if (!WA_ID_PATTERN.test(rawFrom)) {
      return { kind: "invalid", reason: "malformed_phone" };
    }
    const normalized = tryNormalizePhoneNumber("+" + rawFrom);
    if (!normalized) {
      return { kind: "invalid", reason: "malformed_phone" };
    }
    waId = rawFrom;
    phone = normalized;
  }

  let bsuid: string | null = null;
  if (rawBsuid !== null) {
    if (!isValidBsuid(rawBsuid)) {
      return { kind: "invalid", reason: "malformed_bsuid" };
    }
    bsuid = rawBsuid;
  }

  const envelopeContacts = contacts ?? [];
  // A single corroborated BSUID still routes the native request if Meta
  // supplies a usable phone in only one of the two sender fields.
  if (bsuid && envelopeContacts.length === 1 && envelopeContacts[0].user_id === bsuid) {
    const other = envelopeContacts[0].wa_id;
    const partial = !other ? phone : !waId && WA_ID_PATTERN.test(other)
      ? tryNormalizePhoneNumber("+" + other)
      : null;
    // Negative evidence only. Never use an uncorroborated number as the target.
    if (partial) return { kind: "bsuid_only", bsuid, phoneHint: partial };
  }
  if (waId && phone) {
    const matched = envelopeContacts.some((c) => {
      if (c.wa_id !== waId) return false;
      if (bsuid) {
        return !c.user_id || c.user_id === bsuid;
      }
      return true;
    });
    if (!matched) {
      return { kind: "invalid", reason: "contact_mismatch" };
    }
    if (bsuid) {
      return { kind: "both", phone, waId, bsuid };
    }
    return { kind: "phone_only", phone, waId };
  }

  if (bsuid) {
    const matched = envelopeContacts.some(
      (c) => !c.wa_id && c.user_id === bsuid,
    );
    if (!matched) {
      return { kind: "invalid", reason: "contact_mismatch" };
    }
    return { kind: "bsuid_only", bsuid };
  }

  return { kind: "invalid", reason: "missing_identity" };
}
