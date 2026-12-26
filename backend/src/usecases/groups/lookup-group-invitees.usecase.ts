import { prisma } from "../../config/database.js";
import { getAppDownloadUrl } from "../../config/notifications.js";
import { tryNormalizePhoneNumber } from "../../services/phone/normalize-phone.js";
import { ValidationError } from "../../utils/errors.js";

export type InviteeLookupItem = {
  input: string;
  phone: string | null;
  valid: boolean;
  is_self: boolean;
  registered: boolean;
};

export type InviteeLookupResponse = {
  app_download_url: string;
  summary: {
    total: number;
    registered: number;
    unregistered: number;
    excluded_self: number;
    invalid: number;
  };
  results: InviteeLookupItem[];
};

export type InviteeLookupStore = {
  findCallerPhone(userId: string): Promise<string | null>;
  findActivePhones(phones: string[]): Promise<Set<string>>;
};

export class PrismaInviteeLookupStore implements InviteeLookupStore {
  async findCallerPhone(userId: string): Promise<string | null> {
    const user = await prisma.users.findUnique({
      where: { id: userId, status: "active" },
      select: { phone: true },
    });
    return user?.phone ?? null;
  }

  async findActivePhones(phones: string[]): Promise<Set<string>> {
    if (!phones.length) return new Set();
    const rows = await prisma.users.findMany({
      where: { phone: { in: phones }, status: "active" },
      select: { phone: true },
    });
    return new Set(
      rows
        .map((row) => row.phone)
        .filter((phone): phone is string => Boolean(phone)),
    );
  }
}

export const MAX_INVITEE_LOOKUP_BATCH = 50;

/**
 * Privacy-preserving batch lookup for group creation.
 * Never exposes user IDs, names, avatars, or non-active account states
 * (disabled, deletion_pending, deleted, and nonexistent all report registered: false).
 */
export class LookupGroupInviteesUseCase {
  constructor(
    private readonly store: InviteeLookupStore = new PrismaInviteeLookupStore(),
    private readonly downloadUrl: () => string = getAppDownloadUrl,
  ) {}

  async execute(input: {
    callerUserId: string;
    phones: string[];
  }): Promise<InviteeLookupResponse> {
    if (!Array.isArray(input.phones) || input.phones.length === 0) {
      throw new ValidationError("Provide at least one phone number");
    }
    if (input.phones.length > MAX_INVITEE_LOOKUP_BATCH) {
      throw new ValidationError(
        `Maximum ${MAX_INVITEE_LOOKUP_BATCH} phone numbers per lookup request`,
      );
    }

    const callerRaw = await this.store.findCallerPhone(input.callerUserId);
    const callerPhone = callerRaw ? tryNormalizePhoneNumber(callerRaw) : null;

    const seen = new Set<string>();
    const results: InviteeLookupItem[] = [];
    const lookupTargets: string[] = [];

    for (const raw of input.phones) {
      const normalized = tryNormalizePhoneNumber(raw);
      if (!normalized) {
        results.push({
          input: raw,
          phone: null,
          valid: false,
          is_self: false,
          registered: false,
        });
        continue;
      }
      if (seen.has(normalized)) continue;
      seen.add(normalized);
      const isSelf = callerPhone !== null && normalized === callerPhone;
      if (!isSelf) lookupTargets.push(normalized);
      results.push({
        input: raw,
        phone: normalized,
        valid: true,
        is_self: isSelf,
        registered: false,
      });
    }

    const activePhones = await this.store.findActivePhones(lookupTargets);
    let registered = 0;
    let unregistered = 0;
    let excludedSelf = 0;
    let invalid = 0;

    for (const item of results) {
      if (!item.valid) {
        invalid++;
        continue;
      }
      if (item.is_self) {
        excludedSelf++;
        continue;
      }
      if (item.phone && activePhones.has(item.phone)) {
        item.registered = true;
        registered++;
      } else {
        unregistered++;
      }
    }

    return {
      app_download_url: this.downloadUrl(),
      summary: {
        total: registered + unregistered,
        registered,
        unregistered,
        excluded_self: excludedSelf,
        invalid,
      },
      results,
    };
  }
}
