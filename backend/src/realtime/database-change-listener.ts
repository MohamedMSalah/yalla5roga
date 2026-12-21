import { databaseWindow, idleEnabled } from "../monitoring/idle-window.js";
import type { Client } from "pg";
import { createDirectDatabaseSession } from "../config/database.js";
import { setDependency } from "../monitoring/health.js";
import { logger } from "../monitoring/logger.js";
import { getChatIo } from "./chat-emitter.js";
import { deliverCommittedNotifications, notifyInboxCatchUp } from "./notification-emitter.js";

/** Share one direct session. PgBouncer transaction pooling cannot hold LISTEN. */
export function startDatabaseChangeListener() {
  setDependency("catalog_listener", "pending");
  let stopped = false;
  let client: Client | undefined;
  let timer: ReturnType<typeof setTimeout> | undefined;
  let attempt = 0;
  const reconnect = () => {
    if (stopped || timer) return;
    timer = setTimeout(() => {
      timer = undefined;
      // A sleeping Neon endpoint closes idle sessions. Do not wake it just
      // to re-subscribe. Reconnect and replay on traffic or the next sweep.
      if (idleEnabled && databaseWindow.sleeping && !getChatIo()?.engine.clientsCount) {
        attempt = 0;
        reconnect();
        return;
      }
      void connect();
    }, Math.min(60_000, 1_000 * 2 ** Math.min(attempt++, 6)));
    timer.unref();
  };
  async function connect() {
    const session = createDirectDatabaseSession("yalla5roga-change-listener");
    client = session;
    const disconnected = () => {
      if (client !== session) return;
      client = undefined;
      if (!stopped) setDependency("catalog_listener", "degraded");
      void session.end().catch(() => {});
      reconnect();
    };
    session.on("error", disconnected);
    session.on("end", disconnected);
    session.on("notification", (message) => {
      if (idleEnabled) databaseWindow.wake();
      if (message.channel === "places_catalog_changed") getChatIo()?.emit("catalog:changed", {});
      if (message.channel === "notification_inbox_changed") deliverCommittedNotifications(message.payload);
    });
    try {
      await session.connect();
      if (stopped) return;
      await session.query("LISTEN places_catalog_changed; LISTEN notification_inbox_changed");
      attempt = 0;
      setDependency("catalog_listener", "ready");
      getChatIo()?.emit("catalog:changed", {});
      notifyInboxCatchUp();
    } catch {
      if (attempt === 0 && !stopped) logger.warn("Database change listener unavailable; retry scheduled");
      disconnected();
    }
  }
  void connect();
  return async () => {
    stopped = true;
    setDependency("catalog_listener", "stopping");
    if (timer) clearTimeout(timer);
    const session = client;
    client = undefined;
    await session?.end();
  };
}
