import type { NextFunction, Request, Response } from "express";
import { tryNormalizePhoneNumber } from "../services/phone/normalize-phone.js";
import { AppError } from "../utils/errors.js";

type Bucket = {
  timestamps: number[];
};

export type GroupInviteeLookupLimitOptions = {
  windowMs?: number;
  maxRequestsPerWindow?: number;
  phoneWindowMs?: number;
  maxUniquePhonesPerHour?: number;
  now?: () => number;
};

/**
 * Protects POST /api/groups/invitees/lookup against phone-number enumeration
 * using per-user and per-IP sliding request windows plus a per-user unique
 * phone-number budget.
 */
export function createGroupInviteeLookupLimiter(
  options: GroupInviteeLookupLimitOptions = {},
) {
  const windowMs = options.windowMs ?? 10 * 60_000;
  const maxRequests = options.maxRequestsPerWindow ?? 15;
  const phoneWindowMs = options.phoneWindowMs ?? 60 * 60_000;
  const maxUniquePhones = options.maxUniquePhonesPerHour ?? 120;
  const nowFn = options.now ?? (() => Date.now());

  const requestBuckets = new Map<string, Bucket>();
  const phoneBuckets = new Map<string, Map<string, number>>();

  const pruneOld = (timestamps: number[], cutoff: number) => {
    while (timestamps.length > 0 && timestamps[0]! <= cutoff) {
      timestamps.shift();
    }
  };

  return (req: Request, res: Response, next: NextFunction) => {
    const now = nowFn();
    const uid = req.user?.uid ?? "anonymous";
    const ip = req.ip ?? req.socket.remoteAddress ?? "unknown";
    const reqCutoff = now - windowMs;

    for (const key of [`user:${uid}`, `ip:${ip}`]) {
      const bucket = requestBuckets.get(key) ?? { timestamps: [] };
      pruneOld(bucket.timestamps, reqCutoff);
      if (bucket.timestamps.length >= maxRequests) {
        const retryAfter = Math.max(
          1,
          Math.ceil((bucket.timestamps[0]! + windowMs - now) / 1000),
        );
        res.setHeader("Retry-After", String(retryAfter));
        return next(
          new AppError(
            429,
            "Too many contact lookup requests. Please wait before trying again.",
            "LOOKUP_RATE_LIMITED",
          ),
        );
      }
      bucket.timestamps.push(now);
      requestBuckets.set(key, bucket);
    }

    const rawPhones = Array.isArray(req.body?.phones) ? req.body.phones : [];
    const normalized = new Set<string>();
    for (const item of rawPhones) {
      if (typeof item !== "string") continue;
      const phone = tryNormalizePhoneNumber(item);
      if (phone) normalized.add(phone);
    }

    const seenPhones = phoneBuckets.get(uid) ?? new Map<string, number>();
    const phoneCutoff = now - phoneWindowMs;
    for (const [phone, ts] of seenPhones) {
      if (ts <= phoneCutoff) seenPhones.delete(phone);
    }

    let projected = seenPhones.size;
    for (const phone of normalized) {
      if (!seenPhones.has(phone)) projected++;
    }
    if (projected > maxUniquePhones) {
      let oldest = now;
      for (const ts of seenPhones.values()) {
        if (ts < oldest) oldest = ts;
      }
      const retryAfter = Math.max(
        1,
        Math.ceil((oldest + phoneWindowMs - now) / 1000),
      );
      res.setHeader("Retry-After", String(retryAfter));
      return next(
        new AppError(
          429,
          "Hourly contact lookup limit reached. Please try again later.",
          "LOOKUP_PHONE_BUDGET_EXCEEDED",
        ),
      );
    }

    for (const phone of normalized) {
      seenPhones.set(phone, now);
    }
    phoneBuckets.set(uid, seenPhones);
    return next();
  };
}

export const groupInviteeLookupLimiter = createGroupInviteeLookupLimiter();
