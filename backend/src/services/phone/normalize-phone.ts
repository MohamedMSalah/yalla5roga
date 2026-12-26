import { parsePhoneNumberFromString } from "libphonenumber-js";
import { ValidationError } from "../../utils/errors.js";

/** Numbers without a country code are treated as Egyptian, matching the app's phone length. */
const DEFAULT_REGION = "EG";
const EGYPT_MOBILE_LOCAL_REGEX = /^1[0125]\d{8}$/;
const EGYPT_MOBILE_WITH_ZERO_REGEX = /^01[0125]\d{8}$/;

function tryNormalizeEgyptianMobile(compact: string): string | null {
  let local = compact;
  if (local.startsWith("+20")) {
    local = local.slice(3);
  } else if (local.startsWith("0020")) {
    local = local.slice(4);
  } else if (local.startsWith("20") && local.length >= 12) {
    local = local.slice(2);
  }
  if (EGYPT_MOBILE_LOCAL_REGEX.test(local)) return `+20${local}`;
  if (EGYPT_MOBILE_WITH_ZERO_REGEX.test(local)) return `+20${local.slice(1)}`;
  return null;
}

function toWesternDigits(input: string): string {
  return input
    .replace(/[\u0660-\u0669]/g, (digit) => String(digit.charCodeAt(0) - 0x0660))
    .replace(/[\u06F0-\u06F9]/g, (digit) => String(digit.charCodeAt(0) - 0x06f0));
}

export function tryNormalizePhoneNumber(input: string): string | null {
  const compact = toWesternDigits(input.trim()).replace(/[\s().-]/g, "");
  if (!/^\+?[0-9]+$/.test(compact)) return null;

  if (
    compact.startsWith("+20") ||
    compact.startsWith("0020") ||
    (!compact.startsWith("+") && !compact.startsWith("00"))
  ) {
    return tryNormalizeEgyptianMobile(compact);
  }

  const parsed = parsePhoneNumberFromString(compact, DEFAULT_REGION);
  if (!parsed?.isValid()) return null;

  const e164 = parsed.number;
  if (!e164.startsWith("+") || e164.length > 16) return null;
  return e164;
}

export function normalizePhoneNumber(input: string): string {
  const phone = tryNormalizePhoneNumber(input);
  if (!phone) throw new ValidationError("Invalid phone number");
  return phone;
}
