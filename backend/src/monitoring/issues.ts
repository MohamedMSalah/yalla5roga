import { AsyncLocalStorage } from "node:async_hooks";
import { createHash, createHmac, randomBytes } from "node:crypto";
import { requestContext } from "./context.js";
import { errorCode, logger } from "./logger.js";
import { increment, observe } from "./metrics.js";
import { activeIds, breadcrumb, sendIssue, span, version } from "./tracing.js";
import { AppError } from "../utils/errors.js";

const secret = randomBytes(32);
export const pseudonym = (id: string) => createHmac("sha256", secret).update(id).digest("hex").slice(0, 24);

export function describe(error: unknown, feature: string, event: string) {
  const exceptionType =
    error instanceof Error && /^[A-Za-z]{1,60}$/.test(error.constructor.name)
      ? error.constructor.name
      : "Error";
  const code =
    error instanceof AppError && error.code && /^[A-Za-z_]{2,60}$/.test(error.code)
      ? error.code
      : errorCode(error);
  const frames = (error instanceof Error ? (error.stack ?? "") : "")
    .replaceAll("\\", "/")
    .split("\n")
    .slice(1, 32)
    .flatMap((line) => {
      const m =
        /^ +at (?:async )?(?:([\w.$<>]+) \()?.*?\/(src|dist|tests|scripts)\/([\w./-]+\.[jt]s):(\d+):(\d+)\)?$/.exec(
          line,
        );
      if (!m || line.includes("/node_modules/") || m[3].includes("..")) return [];
      return [
        {
          filename: "app:///" + m[2] + "/" + m[3],
          function: m[1] ?? "anonymous",
          lineno: Number(m[4]),
          colno: Number(m[5]),
          in_app: true,
        },
      ];
    })
    .slice(0, 12)
    .reverse();
  const origin = frames.filter((f) => !f.filename.includes("/monitoring/")).at(-1);
  const site = origin && [
    origin.filename.replace(/^app:\/\/\/\w+\//, "").replace(/\.[jt]s$/, ""),
    origin.function,
  ];
  const issueKey = createHash("sha256")
    .update(JSON.stringify(["backend", feature, event, exceptionType, code, site]))
    .digest("hex")
    .slice(0, 24);
  return { exceptionType, errorCode: code, issueKey, frames };
}

const activeStage = new AsyncLocalStorage<string>();
const seen = new WeakMap<Error, string | undefined>();
export function report(error: unknown, feature: string, event: string, status?: number, fatal = false) {
  try {
    const ctx = requestContext.getStore();
    if (error instanceof AppError && error.statusCode < 500) return;
    if (error instanceof Error) {
      if (seen.has(error) && ctx && seen.get(error) === ctx.requestId) return;
      seen.set(error, ctx?.requestId);
    }
    if (ctx) ctx.reported = true;
    const { frames, ...info } = describe(error, feature, event);
    const fields = {
      service: "backend",
      version,
      feature,
      event,
      stage: activeStage.getStore(),
      ...info,
      requestId: ctx?.requestId,
      account: ctx?.account,
      endpoint: ctx?.endpoint,
      traceId: ctx?.traceId,
      spanId: ctx?.spanId,
      ...activeIds(),
      status: status?.toString(),
    };
    logger[fatal ? "fatal" : "error"]({ ...fields, stack: frames }, "Application failure");
    const tags = Object.fromEntries(Object.entries(fields).filter(([, v]) => !!v)) as Record<string, string>;
    const eventId = sendIssue(tags, frames, fatal);
    if (eventId) logger.info({ ...fields, eventId, event: "issue_submitted" }, "Issue queued");
  } catch {
    /* Never replace the original failure. */
  }
}

export function stage<T>(
  name: string,
  action: () => PromiseLike<T> | T,
  retry = 0,
  signal?: AbortSignal,
): Promise<T> {
  const feature = name.startsWith("valhalla.") ? "valhalla" : "meetup";
  return activeStage.run(name, () =>
    span(feature, name, async () => {
      const start = performance.now();
      const cpu = process.cpuUsage();
      let result = "success";
      try {
        return await action();
      } catch (error) {
        result =
          (signal?.aborted && signal.reason?.name === "TimeoutError") || errorCode(error) === "TimeoutError"
            ? "timeout"
            : "failure";
        if (
          !(error instanceof Error && error.name === "AbortError") &&
          !(
            error &&
            typeof error === "object" &&
            "kind" in error &&
            ["unsupported", "no_route", "batch_error"].includes(String(error.kind))
          )
        ) {
          report(error, feature, name + "." + result);
        }
        throw error;
      } finally {
        try {
          const durationMs = performance.now() - start;
          const usage = process.cpuUsage(cpu);
          observe("stage_seconds", durationMs / 1000, { stage: name, result });
          if (retry) increment("stage_retries_total", { stage: name });
          breadcrumb(name, result);
          logger[result === "success" ? "debug" : "warn"](
            {
              feature,
              event: "stage",
              stage: name,
              result,
              retry,
              durationMs,
              cpuUs: usage.user + usage.system,
              rssBytes: process.memoryUsage.rss(),
            },
            "Pipeline stage",
          );
        } catch {
          /* Preserve business outcome. */
        }
      }
    }),
  );
}
