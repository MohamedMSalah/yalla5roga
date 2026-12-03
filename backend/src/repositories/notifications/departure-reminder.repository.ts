import type { departure_reminders, Prisma, user_notification_preferences } from "@prisma/client";
import { StartingLocationOverrideRepository } from "../users/starting-location-override.repository.js";

export type DepartureReminderPreferencePatch = { enabled?: boolean; preparation_buffer_minutes?: number };
const defaults = { enabled: false, preparation_buffer_minutes: 10, updated_at: null };
function departurePreferences(row: user_notification_preferences | null) {
  return row ? {
    enabled: row.departure_reminders,
    preparation_buffer_minutes: row.preparation_minutes,
    updated_at: row.updated_at,
  } : defaults;
}

export class DepartureReminderRepository {
  constructor(private readonly transactions = new StartingLocationOverrideRepository()) {}

  transaction<T>(fn: (tx: Prisma.TransactionClient) => Promise<T>) {
    return this.transactions.transaction(fn, "ReadCommitted");
  }

  async preferences(tx: Prisma.TransactionClient, uid: string) {
    return departurePreferences(await tx.user_notification_preferences.findUnique({ where: { user_id: uid } }));
  }

  async savePreferences(tx: Prisma.TransactionClient, uid: string, patch: DepartureReminderPreferencePatch) {
    return departurePreferences(await tx.user_notification_preferences.update({
      where: { user_id: uid }, data: { departure_reminders: patch.enabled, preparation_minutes: patch.preparation_buffer_minutes },
    }));
  }

  current(tx: Prisma.TransactionClient, outingId: string, uid: string) {
    return tx.departure_reminders.findUnique({ where: { outing_id_user_id: { outing_id: outingId, user_id: uid } } });
  }

  async save(tx: Prisma.TransactionClient, outingId: string, uid: string, values: Pick<departure_reminders,
    "scheduled_send_at" | "input_fingerprint" | "deduplication_key" | "duration_seconds" |
    "preparation_minutes" | "transport_mode" | "travel_input_version">) {
    await this.clear(tx, outingId, uid);
    return tx.departure_reminders.upsert({
      where: { outing_id_user_id: { outing_id: outingId, user_id: uid } },
      create: { outing_id: outingId, user_id: uid, status: "pending", ...values },
      update: { ...values, status: "pending", notification_event_id: null, sent_at: null },
    });
  }

  async clear(tx: Prisma.TransactionClient, outingId: string, uid: string) {
    const changed = await tx.departure_reminders.updateManyAndReturn({
      where: { outing_id: outingId, user_id: uid, status: { in: ["pending", "processing"] } },
      data: { status: "cancelled" }, select: { notification_event_id: true },
    });
    const ids = changed.flatMap(row => row.notification_event_id ? [row.notification_event_id] : []);
    if (ids.length) await tx.notification_events.updateMany({
      where: { id: { in: ids }, status: { in: ["pending", "processing", "failed"] } },
      data: { status: "cancelled", lease_token: null, lease_expires_at: null },
    });
  }
}
