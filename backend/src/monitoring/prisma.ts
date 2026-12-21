import { databaseWindow, idleEnabled } from "../monitoring/idle-window.js";
import { span } from "./tracing.js";
import { AsyncLocalStorage } from "node:async_hooks";
import { channel } from "node:diagnostics_channel";
import { report } from "./issues.js";
import { performance } from "node:perf_hooks";
import { Prisma, type PrismaClient } from "@prisma/client";
import { enabled, queryCriticalMs, queryWarningMs } from "./config.js";
import { currentRequest, measure } from "./context.js";
import { errorCode, logger } from "./logger.js";
import { increment, observe } from "./metrics.js";

export const databaseStage = new AsyncLocalStorage<"schema_and_deleted_accounts" | "health_probe">();
const timings = channel("yalla.prisma.timing");

const extension = Prisma.defineExtension({
  name: "request-observability",
  query: {
    async $allOperations({ model, operation, args, query }) {
      const context = currentRequest();
      const foreground = idleEnabled && !context?.job && !databaseStage.getStore();
      if (foreground) databaseWindow.wake();
      if (!enabled) {
        try { return await query(args); }
        finally { if (foreground) databaseWindow.wake(); }
      }
      const start = performance.now();
      let failure: string | undefined;
      try {
        return await span("db.postgresql", (model ?? "raw") + "." + operation, async () => query(args));
      } catch (error) {
        failure = errorCode(error);
        if (!["P2002","P2003","P2025"].includes(failure)) report(error,"prisma",(model ?? "raw") + "." + operation);
        throw error;
      }
      finally {
        if (foreground) databaseWindow.wake();
        const elapsed = performance.now() - start;
        const band = elapsed >= queryCriticalMs ? "critical" : elapsed >= queryWarningMs ? "warning" : "normal";
        const label = `${model ?? "raw"}.${operation}`;
        const stage = databaseStage.getStore();
        if (timings.hasSubscribers) timings.publish({
          requestId: context?.requestId, operation: label, durationMs: elapsed,
          stage: stage ?? context?.job, band, failed: Boolean(failure),
        });
        observe("db_operation_seconds", elapsed / 1000, { result: failure ? "error" : "ok" });
        if (band !== "normal") increment("db_slow_operations_total", { band });
        if (failure === "P2024") increment("db_pool_timeouts_total");
        if (context?.active) {
          context.dbCalls++;
          context.dbMs += elapsed;
          if (failure) context.dbErrors++;
          if (band !== "normal") {
            context.dbSlow++;
            const slow = context.slowOperations ??= new Map();
            const key = slow.has(label) || slow.size < 30 ? label : "other";
            const entry = slow.get(key) ?? { count: 0, totalMs: 0, maxMs: 0 };
            entry.count++;
            entry.totalMs += elapsed;
            entry.maxMs = Math.max(entry.maxMs, elapsed);
            slow.set(key, entry);
          }
          if (context.dbOperations.has(label) || context.dbOperations.size < 30) {
            context.dbOperations.set(label, (context.dbOperations.get(label) ?? 0) + 1);
          }
        } else if (!context && band !== "normal") {
          logger.warn({
            ...(stage === "health_probe" ? { feature: "health", stage, source: "databaseHealth" }
              : stage ? { feature: "startup", stage, source: "connectDatabase" } : {}),
            operation: label, durationMs: Number(elapsed.toFixed(2)), band, errorCode: failure,
          }, "Slow Prisma operation");
        }
      }
    },
  },
});

export function instrumentPrisma(client: PrismaClient): PrismaClient {
  if (!enabled && !idleEnabled) return client;
  // The extension only observes calls and preserves the base client's model surface.
  const extended = client.$extends(extension) as unknown as PrismaClient;
  return new Proxy(extended, {
    get(target, key, receiver) {
      if (key !== "$transaction") return Reflect.get(target, key, receiver);
      const transaction = target.$transaction;
      return (...args: unknown[]) =>
        measure("transactionMs", () => Reflect.apply(transaction, target, args));
    },
  });
}
