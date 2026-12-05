import { prisma } from "../../config/database.js";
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
    if (rendererVersion !== 1 && rendererVersion !== 2) throw new ValidationError("Unsupported notification renderer");
    const last_seen_at = new Date();
    // A globally unique token can move between accounts in a single write.
    const row = await prisma.$transaction(async tx => {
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
      if (language) await tx.users.update({ where: { id: userId }, data: { preferred_language: language } });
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
