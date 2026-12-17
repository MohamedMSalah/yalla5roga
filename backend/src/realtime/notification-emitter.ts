import { NotificationSyncDatasource } from "../datasources/notifications/notification-sync.datasource.js";
import { report } from "../monitoring/issues.js";
import { span } from "../monitoring/tracing.js";
import { getChatIo } from "./chat-emitter.js";
import { userRealtimeRoom } from "./rooms.js";

const notifications = new NotificationSyncDatasource();
const deliveries = new Map<string, Promise<void>>();

export function notifyInboxCatchUp() {
  // This content-free hint is shared when the database subscription recovers.
  // The authenticated REST feed supplies data solely for the requesting UID.
  getChatIo()?.emit("notification:sync");
}

export function deliverCommittedNotifications(payload: string | undefined) {
  if (!payload) return;
  let parsed: unknown;
  try { parsed = JSON.parse(payload); } catch { return; }
  if (!Array.isArray(parsed)) return;
  const [uid, transaction] = parsed as unknown[];
  if (typeof uid !== "string" || typeof transaction !== "string" || !/^\d{1,19}$/.test(transaction)) return;
  const io = getChatIo();
  const room = userRealtimeRoom(uid);
  if (!io?.of("/").adapter.rooms.has(room)) return;

  // LISTEN delivers transaction wakeups in commit order. Keep the journal reads
  // and emits ordered for each account while allowing other accounts to proceed.
  const previous = deliveries.get(uid) ?? Promise.resolve();
  const delivery = previous.then(async () => {
    let cursor = 0n;
    do {
      const page = await span("notification","changes",() => notifications.changes(uid, cursor, 100, BigInt(transaction)));
      for (const event of page.events) {
        io.to(room).emit(`notification:${event.kind}`, event);
      }
      if (!page.has_more) return;
      cursor = BigInt(page.cursor);
    } while (io.of("/").adapter.rooms.has(room));
  }).catch(error => {
    report(error,"notification","delivery");
    io.to(room).emit("notification:sync");
  }).finally(() => {
    if (deliveries.get(uid) === delivery) deliveries.delete(uid);
  });
  deliveries.set(uid, delivery);
}
