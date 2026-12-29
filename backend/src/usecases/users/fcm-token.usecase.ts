import { prisma } from "../../config/database.js";
import { reconcilePendingGroupInvitationsForUser } from "../../services/groups/reconcile-group-invitations.js";
import { tryNormalizePhoneNumber } from "../../services/phone/normalize-phone.js";
import { ValidationError } from "../../utils/errors.js";
import type { user_fcm_tokens_platform } from "@prisma/client";

export class RegisterFcmTokenUseCase {
  async execute(
    userId: string,
    token: string,
    platform?: string | null,
    rendererVersion = 1,
    previousToken?: string,
    language?: "en" | "ar",
  ): Promise<{ user_id: string; token: string; platform: user_fcm_tokens_platform }> {
    const cleaned = token.trim();
    if (cleaned.length < 10 || cleaned.length > 512) {
      throw new ValidationError("Invalid FCM token");
    }

    const normalized = platform?.trim().toLowerCase() || "android";
    if (normalized !== "android" && normalized !== "ios" && normalized !== "web") {
      throw new ValidationError("Unsupported FCM platform");
    }
    if (rendererVersion !== 1 && rendererVersion !== 2 && rendererVersion !== 3) throw new ValidationError("Unsupported notification renderer");
    const last_seen_at = new Date();
    // A globally unique token can move between accounts in a single write.
    const row = await prisma.$transaction(async tx => {
      const existing = await tx.user_fcm_tokens.findUnique({
        where: { token: cleaned },
        select: { user_id: true, invalidated_at: true },
      });
      const isNewOrReactivated =
        !existing || existing.user_id !== userId || existing.invalidated_at !== null;
      const saved = await tx.user_fcm_tokens.upsert({
        where: { token: cleaned },
        create: {
          user_id: userId,
          token: cleaned,
          platform: normalized,
          renderer_version: rendererVersion,
          last_seen_at,
        },
        update: {
          user_id: userId,
          platform: normalized,
          renderer_version: rendererVersion,
          last_seen_at,
          invalidated_at: null,
        },
      });
      if (previousToken && previousToken !== cleaned) await tx.user_fcm_tokens.updateMany({
        where: { token: previousToken, user_id: userId }, data: { invalidated_at: last_seen_at },
      });
      const user = await tx.users.update({
        where: { id: userId },
        data: language ? { preferred_language: language } : {},
        select: { phone: true, status: true },
      });
      if (user.status === "active" && user.phone) {
        const canonicalPhone = tryNormalizePhoneNumber(user.phone);
        if (canonicalPhone) {
          await reconcilePendingGroupInvitationsForUser(tx, {
            userId,
            phone: canonicalPhone,
            now: last_seen_at,
            recoverPush: true,
            trigger: isNewOrReactivated ? "new_device_token" : "token_refresh",
          });
        }
      }
      return saved;
    });

    return {
      user_id: row.user_id,
      token: row.token,
      platform: row.platform,
    };
  }
}

export class UnregisterFcmTokenUseCase {
  async execute(userId: string, token: string): Promise<{ deleted: number }> {
    const cleaned = token.trim();
    if (!cleaned) throw new ValidationError("token is required");
    const result = await prisma.user_fcm_tokens.deleteMany({
      where: { user_id: userId, token: cleaned },
    });
    return { deleted: result.count };
  }
}
