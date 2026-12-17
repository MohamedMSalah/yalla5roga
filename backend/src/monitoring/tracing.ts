import * as Sentry from "@sentry/node";
import { trace } from "@opentelemetry/api";
import { randomBytes } from "node:crypto";
import { enabled, environment, numberSetting } from "./config.js";

const safeVersion = (s: string | undefined, fallback: string) =>
  s && /^[a-zA-Z0-9._+@-]{1,80}$/.test(s) ? s : fallback;
export const version = safeVersion(process.env.APP_VERSION, "1.0.0");
export const release = safeVersion(process.env.SENTRY_RELEASE, "backend@" + version);
export const sample = numberSetting("SENTRY_TRACE_RATE", environment === "production" ? 0.01 : 1, 0, 1);
export const queueSize = Math.floor(numberSetting("OBS_QUEUE_SIZE", 24, 1, 128));
const dsn = process.env.SENTRY_BACKEND_DSN;
let ready = false;
export function initializeTracing(dsn: string | undefined, transport?: Sentry.NodeOptions["transport"]) {
  if (enabled && dsn && /^https:\/\/[a-f0-9]+@o\d+\.ingest(?:\.[a-z]+)?\.sentry\.io\/\d+$/.test(dsn)) {
    try {
      Sentry.init({
        dsn,
        transport,
        environment,
        release,
        enableRuntimeChannelInjection: false,
        defaultIntegrations: false,
        enableOpenTelemetrySetup: true,
        dataCollection: {
          userInfo: false,
          cookies: false,
          httpHeaders: false,
          httpBodies: [],
          urlQueryParams: false,
        },
        sendClientReports: false,
        maxBreadcrumbs: 12,
        beforeSendLog: (log) => (log.attributes?.issueKey || log.message === "service.health" ? log : null),
        transportOptions: { bufferSize: queueSize },
        tracesSampler: ({ name }) => (/^(GET \/health|GET \/metrics|GET \/api-docs)/.test(name) ? 0 : sample),
        beforeSend(event) {
          if (!event.tags?.issueKey) return null;
          delete event.request;
          delete event.extra;
          delete event.server_name;
          delete event.modules;
          return event;
        },
      });
      ready = !!Sentry.getClient();
    } catch {
      /* Local logging stays available. */
    }
  }
}
initializeTracing(dsn);

export function parent(header?: string) {
  const value = header ?? "";
  const match = value.startsWith("00-")
    ? /^00-([a-f0-9]{32})-([a-f0-9]{16})-0[01]$/.exec(value)
    : /^([a-f0-9]{32})-([a-f0-9]{16})-[01]$/.exec(value);
  // Never inherit public sampling decisions or baggage.
  return match && !/^0+$/.test(match[1]) && !/^0+$/.test(match[2]) ? match[1] + "-" + match[2] : undefined;
}

export function activeIds() {
  const ctx = trace.getActiveSpan()?.spanContext() ?? Sentry.getActiveSpan()?.spanContext();
  return ctx ? { traceId: ctx.traceId, spanId: ctx.spanId } : {};
}

export function root(
  name: string,
  header: string | undefined,
  run: (ids: { traceId: string; spanId: string }, end: (status: number) => void) => void,
) {
  const incoming = parent(header);
  let started = false;
  if (ready) {
    try {
      return Sentry.withIsolationScope(() =>
        Sentry.continueTrace({ sentryTrace: incoming, baggage: undefined }, () =>
          Sentry.startSpanManual(
            { name, op: name.startsWith("socket.") ? "socket" : "http.server", forceTransaction: true },
            (span) => {
              started = true;
              run(span.spanContext(), (status) => {
                span.setAttribute("http.response.status_code", status);
                if (status >= 500) span.setStatus({ code: 2 });
                span.end();
              });
            },
          ),
        ),
      );
    } catch (error) {
      if (started) throw error;
    }
  }
  run(
    {
      traceId: incoming?.slice(0, 32) ?? randomBytes(16).toString("hex"),
      spanId: randomBytes(8).toString("hex"),
    },
    () => {},
  );
}

export function span<T>(op: string, name: string, fn: () => T): T {
  if (!ready) return fn();
  let entered = false;
  try {
    return Sentry.startSpan({ op, name }, () => {
      entered = true;
      return fn();
    });
  } catch (error) {
    if (entered) throw error;
    return fn();
  }
}

const recent = new Map<string, number>();
const cooldown = numberSetting("SENTRY_DEDUP_SECONDS", 60, 0, 86400) * 1000;
const budget = numberSetting("SENTRY_ERROR_BUDGET_HOUR", 3, 0, 5000);
let hour = -1;
let sent = 0;
export function allowIssue(key: string, now = Date.now(), critical = false) {
  const window = Math.floor(now / 3600000);
  if (window !== hour) {
    hour = window;
    sent = 0;
  }
  if (sent >= budget + (critical && budget ? 1 : 0) || now - (recent.get(key) ?? -Infinity) < cooldown)
    return false;
  if (recent.size >= 512) recent.delete(recent.keys().next().value!);
  recent.set(key, now);
  sent++;
  return true;
}

export function sendIssue(tags: Record<string, string>, frames: Sentry.StackFrame[], fatal: boolean) {
  if (!ready || !allowIssue(tags.issueKey, Date.now(), fatal)) return;
  const title = tags.feature + "." + tags.event + " [" + tags.errorCode + "]";
  try {
    Sentry.logger.error(title, tags);
  } catch {
    /* Issue capture is independent. */
  }
  return Sentry.captureEvent({
    level: fatal ? "fatal" : "error",
    tags,
    fingerprint: [tags.issueKey],
    user: tags.account ? { id: tags.account } : undefined,
    exception: { values: [{ type: tags.exceptionType, value: title, stacktrace: { frames } }] },
  });
}
export function diagnostic(fields: Record<string, number>) {
  if (ready) Sentry.logger.info("service.health", fields);
}
export function breadcrumb(stage: string, result: string) {
  if (ready) Sentry.addBreadcrumb({ category: "stage", message: stage, data: { result } });
}
