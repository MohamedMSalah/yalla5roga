import { z } from "zod";

export const notificationIdParamsSchema = z.object({
  id: z.uuid(),
});

/** Bounded inbox; opaque cursor from the preceding page. */
export const listNotificationsQuerySchema = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(20),
  cursor: z.string().min(1).max(512).optional(),
});

const syncCursor = z.string().regex(/^(0|[1-9]\d{0,18})$/)
  .transform(value => BigInt(value))
  .pipe(z.bigint().max(9_223_372_036_854_775_807n));

export const syncNotificationsQuerySchema = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(100),
  cursor: syncCursor.default(0n),
});

export const markAllNotificationsReadBodySchema = z.object({
  through_cursor: syncCursor.optional(),
});
