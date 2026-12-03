import type { RequestHandler } from "express";
import { UnauthorizedError } from "../utils/errors.js";

const windowMs = 60_000;
const maxAccounts = 10_000;
export const meetupSearchCommandsPerMinute = 36;

export function limitMeetupSearchCommands(): RequestHandler {
  const buckets = new Map<string, { count: number; expiresAt: number }>();
  let nextPrune = 0;
  return (req, res, next) => {
    const uid = req.user?.uid;
    if (!uid) return next(new UnauthorizedError());
    const now = Date.now();
    if (now >= nextPrune) {
      for (const [account, bucket] of buckets) {
        if (bucket.expiresAt <= now) buckets.delete(account);
      }
      nextPrune = now + 5_000;
    }
    let bucket = buckets.get(uid);
    if (bucket && bucket.expiresAt <= now) {
      buckets.delete(uid);
      bucket = undefined;
    }
    if (!bucket && buckets.size < maxAccounts) {
      bucket = { count: 0, expiresAt: now + windowMs };
      buckets.set(uid, bucket);
    }
    if (bucket && ++bucket.count <= meetupSearchCommandsPerMinute) return next();
    const retryAfter = Math.ceil(((bucket?.expiresAt ?? now + windowMs) - now) / 1_000);
    res.set({ "Retry-After": String(retryAfter), "Cache-Control": "private, no-store" });
    res.status(429).json({ success: false, message: "Too many requests. Try again later." });
  };
}
