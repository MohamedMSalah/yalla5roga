import { activeIds, release, version } from "./tracing.js";
import { requestContext } from "./context.js";
import pino from "pino";
import { createRequire } from "node:module";
import { environment } from "./config.js";

const require = createRequire(import.meta.url);
const pretty = environment === "development" && process.env.OBS_LOG_FORMAT !== "json";
function output() {
  if (!pretty) return undefined;
  try {
    return require("pino-pretty")({ colorize: true, translateTime: "SYS:HH:MM:ss.l", singleLine: true, ignore: "pid,hostname" });
  } catch {
    return undefined;
  }
}

const options: pino.LoggerOptions = {
  level: ["trace", "debug", "info", "warn", "error", "fatal", "silent"].includes(process.env.LOG_LEVEL ?? "")
    ? process.env.LOG_LEVEL : environment === "test" ? "silent" : "info",
  base: {service: "backend", environment, version, release},
  mixin() {
    const ctx = requestContext.getStore();
    return {event: "diagnostic", feature: ctx?.endpoint?.split("/")[2] ?? "runtime",
      requestId: ctx?.requestId, traceId: ctx?.traceId, spanId: ctx?.spanId, ...activeIds()};
  },
  formatters: {
    log(fields) {
      return Object.fromEntries(Object.entries(fields).filter(([key]) => allowed.has(key)));
    },
  },
  timestamp: pino.stdTimeFunctions.isoTime,
  redact: { paths: ["req", "res", "headers", "body", "password", "token", "authorization", "params", "query", "err", "appCheck", "idToken", "refreshToken", "latitude", "longitude", "coordinates", "phone", "address", "*.password", "*.token", "*.authorization", "*.coordinates", "*.latitude", "*.longitude"], remove: true },
};
const allowed = new Set((
  "feature event requestId traceId spanId account exceptionType errorCode stack issueKey eventId " +
  "correlationId source method endpoint status trigger retry aborted durationMs latencyBand processPhase " +
  "authMs authorizationSumMs dbOperations dbOperationSumMs dbErrors dbSlow repeatedDbOperations slowDbOperations " +
  "serviceSumMs transactionSumMs externalSumMs responseBytes cache potentialDuplicate operation band " +
  "job phase attempt delayMs result cpuUs rssBytes stage count " +
  "databaseDisconnected socketCleanup failedCleanupTasks startupMs rssMiB"
).split(" "));
const stream = output();
const sink = stream ?? process.stdout;
sink.on("error", () => {});
export const logger = pino(options, {
  write(line: string) {
    try {
      if (!sink.writableNeedDrain && !sink.destroyed) sink.write(line);
    } catch { /* Best effort. */ }
  },
});

export function errorCode(error: unknown): string {
  if (error && typeof error === "object") {
    const value = error as { code?: unknown; errorCode?: unknown };
    const code = value.code ?? value.errorCode;
    if (error instanceof Error && error.constructor.name === "PrismaClientInitializationError") return "DB_INITIALIZATION";
    if (typeof code === "string" && /^(?:P\d{4}|E[A-Z_]{2,30}|auth\/[a-z-]{2,50}|\d{5})$/.test(code)) return code;
    if (error instanceof Error && ["AbortError", "TimeoutError", "ZodError", "SyntaxError"].includes(error.name)) return error.name;
  }
  return "unexpected";
}
