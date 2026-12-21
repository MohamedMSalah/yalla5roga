import http from "node:http";
import { spawnSync } from "node:child_process";
import { openSync, writeFileSync } from "node:fs";
import os from "node:os";
import { once } from "node:events";
import { performance } from "node:perf_hooks";
import app, { swaggerCoverage } from "./app.js";
import { prisma } from "./config/database.js";
import { retryDatabaseStartup } from "./config/database-retry.js";
import { databaseStage } from "./monitoring/prisma.js";
import { getMediaConfig } from "./config/media.js";
import { validateProductionConfig } from "./config/deployment.js";
import { getValhallaConfig } from "./config/valhalla.js";
import { hasAutomaticWhatsApp } from "./config/notifications.js";
import { initFirebase } from "./config/firebase.js";
import { configuredGeocodingProvider } from "./services/places/geocoding.js";
import { BayesianRatingService } from "./services/places/bayesian-rating.service.js";
import { R2StorageAdapter } from "./services/media/r2-storage.adapter.js";
import { startOutingCompletionJob } from "./jobs/complete-outings.job.js";
import { startVotingDeadlineJob } from "./jobs/close-voting-deadline.job.js";
import { startNotificationRetentionJob, startNotificationWorker } from "./jobs/notification-worker.job.js";
import { startMediaCleanupJob } from "./jobs/media-cleanup.job.js";
import { loadDeletedAccounts, startAccountDeletionJob } from "./jobs/account-deletion.job.js";
import { attachRealtime } from "./realtime/index.js";
import { bindChatEmitter } from "./realtime/chat-emitter.js";
import { startDatabaseChangeListener } from "./realtime/database-change-listener.js";
import { enabled, environment } from "./monitoring/config.js";
import { dependencyState, privateMonitoringAvailable, recordDatabaseReady, setDependency } from "./monitoring/health.js";
import { recordInfrastructureStartup } from "./monitoring/infrastructure-health.js";
import { report as reportIssue } from "./monitoring/issues.js";
import { errorCode, logger } from "./monitoring/logger.js";
import { startSignals } from "./monitoring/signals.js";
import { startMetrics, stopMetrics } from "./monitoring/metrics.js";
import { MeetupSessionRepository } from "./repositories/meetups/meetup-session.repository.js";
import { scheduleJob } from "./monitoring/jobs.js";
import { getRoutingHealthService } from "./services/routing/valhalla-route-preview.service.js";

const started = performance.now();
const PORT = Number(process.env.PORT?.trim() || 3000);
const HOST = process.env.HOST || "0.0.0.0";
const httpServer = http.createServer({ headersTimeout: 15_000, requestTimeout: 60_000 }, app);
const stops: (() => void | Promise<void>)[] = [];
let realtime: ReturnType<typeof attachRealtime> | undefined;
let stopping = false;
let phase = "environment";

function publicOrigin(raw = process.env.API_BASE_URL): string | undefined {
  const url = URL.parse(raw?.trim() ?? "");
  if (url && ["http:", "https:"].includes(url.protocol) && !url.username && !url.password) return url.origin;
}

function startStorageChecks() {
  const { provider, r2, configurationError, publicBaseUrlConfigured } = getMediaConfig();
  const { accountId, accessKeyId, secretAccessKey, endpoint } = r2;
  if (configurationError) logger.warn({ setting: configurationError }, "Cloud storage configuration rejected");
  const buckets = [
    ["r2_private", r2.bucket, provider === "r2"],
    ["r2_public_media", r2.publicBucket, publicBaseUrlConfigured],
  ] as const;
  const checks = buckets.flatMap(([name, bucket, configured]) => {
    if (!configured || !bucket || !accountId || !accessKeyId || !secretAccessKey) {
      setDependency(name, configurationError && (Boolean(bucket) || name === "r2_private") ? "failed" : "disabled");
      return [];
    }
    const adapter = new R2StorageAdapter({
      accountId, accessKeyId, secretAccessKey, endpoint, bucket, privateReads: name === "r2_private",
    });
    setDependency(name, "pending");
    return [async () => {
      try {
        await adapter.probe();
        setDependency(name, "ready");
      } catch (error) {
        setDependency(name, "failed");
        logger.warn({ service: name, errorCode: errorCode(error) }, "R2 bucket probe failed");
      }
    }];
  });
  if (!checks.length) return;
  const probe = () => Promise.allSettled(checks.map(check => check()));
  let running: ReturnType<typeof probe> | undefined = probe().finally(() => { running = undefined; });
  const timer = setInterval(() => {
    running ??= probe().finally(() => { running = undefined; });
  }, 300_000);
  timer.unref();
  stops.push(async () => { clearInterval(timer); await running; });
}

function configuredDatabase() {
  if (!process.env.DATABASE_URL) throw new Error("DATABASE_URL");
  let url: URL;
  try { url = new URL(process.env.DATABASE_URL); } catch { throw new Error("DATABASE_URL"); }
  if (!["postgres:", "postgresql:"].includes(url.protocol)) throw new Error("DATABASE_URL");
  return url.hostname.endsWith(".neon.tech") ? "Neon PostgreSQL" : "PostgreSQL";
}

async function connectDatabase() {
  return retryDatabaseStartup(
    async () => {
      await prisma.$connect();
      const checksStarted = performance.now();
      // Loads the denial set and validates the schema in the same snapshot.
      await databaseStage.run("schema_and_deleted_accounts", loadDeletedAccounts);
      recordDatabaseReady();
      return { available: true, checksMs: performance.now() - checksStarted };
    },
    () => prisma.$disconnect(),
    (attempt, code, delayMs) => logger.warn({ attempt, errorCode: code, delayMs }, "Database startup retry scheduled"),
  );
}

async function shutdown(reason: string) {
  if (stopping) return;
  stopping = true;
  setDependency("server", "stopping");
  const deadline = setTimeout(() => {
    logger.error({ reason }, "Graceful shutdown timed out");
    process.exit(1);
  }, 25000);
  deadline.unref();
  let socketCleanup = false;
  const close = new Promise<void>((resolve, reject) => {
    if (realtime) {
      void realtime.close(error => {
        if (error && (error as NodeJS.ErrnoException).code !== "ERR_SERVER_NOT_RUNNING") return reject(error);
        socketCleanup = true;
        resolve();
      });
    } else httpServer.close(() => resolve());
  });
  httpServer.closeIdleConnections();
  const results = await Promise.allSettled([close, ...stops.map(stop => Promise.resolve().then(stop))]);
  bindChatEmitter(null);
  stopMetrics();
  let databaseDisconnected = false;
  try {
    await prisma.$disconnect();
    databaseDisconnected = true;
  } catch (error) {
    logger.error({ errorCode: errorCode(error) }, "Database disconnect failed");
  }
  clearTimeout(deadline);
  const clean = databaseDisconnected && results.every(result => result.status === "fulfilled");
  if (!clean) process.exitCode = 1;
  logger[clean ? "info" : "warn"]({ reason, databaseDisconnected, socketCleanup,
    failedCleanupTasks: results.filter(result => result.status === "rejected").length }, "API server stopped");
}

async function start() {
  const dbKind = configuredDatabase();
  if (!Number.isInteger(PORT) || PORT < 0 || PORT > 65535) throw new Error("PORT");
  BayesianRatingService.configuredPriorWeight();
  getValhallaConfig();
  if (environment === "production") validateProductionConfig();

  phase = "database";
  const dbStarted = performance.now();
  const probe = await connectDatabase();
  const connectionMs = performance.now() - dbStarted;

  phase = "firebase";
  const missingFirebase = ["FIREBASE_PROJECT_ID", "FIREBASE_CLIENT_EMAIL", "FIREBASE_PRIVATE_KEY"].filter(key => !process.env[key]);
  let firebaseReady = false;
  try {
    initFirebase();
    firebaseReady = true;
  } catch (error) {
    logger.error({ missing: missingFirebase, errorCode: errorCode(error) }, "Firebase initialization failed");
  }
  setDependency("firebase", firebaseReady ? "ready" : "failed");
  const firebaseClientConfigured = Boolean(process.env.FIREBASE_API_KEY?.trim());
  setDependency("firebase_client", firebaseClientConfigured ? "configured" : "failed");
  if (!firebaseClientConfigured) logger.error({ setting: "FIREBASE_API_KEY" }, "Firebase client session configuration missing");
  if (environment === "production" && !firebaseReady) throw new Error("FIREBASE_PRIVATE_KEY");
  setDependency("fcm", firebaseReady ? "configured" : "disabled");
  startStorageChecks();

  phase = "socket";
  realtime = attachRealtime(httpServer);
  setDependency("socket", "ready");
  startMetrics();
  startSignals();
  setDependency("monitoring", enabled ? "ready" : "disabled");
  setDependency("health_routes", "ready");

  phase = "listen";
  const listening = once(httpServer, "listening");
  httpServer.listen(PORT, HOST);
  await listening;
  const address = httpServer.address();
  if (!address || typeof address === "string") throw new Error("TCP listener unavailable");

  phase = "jobs";
  let jobs = 0;
  const sharedDevelopment = environment !== "production" && process.env.SHARED_PRODUCTION_SERVICES === "true";
  const routingHealth = getRoutingHealthService();
  setDependency("valhalla", routingHealth ? "pending" : "disabled");
  if (routingHealth) stops.push(scheduleJob("valhalla_health", 300_000, async () => {
    const result = await routingHealth.check();
    setDependency("valhalla", result ? "ready" : "degraded");
    if (!result) throw new Error("Valhalla status unavailable");
  }));
  const components: [string, () => () => void | Promise<void>][] = Object.entries({
    ...(sharedDevelopment ? {} : {
    outing_completion: () => startOutingCompletionJob(),
    voting_deadlines: () => startVotingDeadlineJob(),
    notification_worker: () => startNotificationWorker(),
    notification_retention: () => startNotificationRetentionJob(),
    media_cleanup: () => startMediaCleanupJob(),
    meetup_expiry: () => scheduleJob("meetup_expiry", 15 * 60_000, async () => {
      await new MeetupSessionRepository().cleanupExpired();
    }),
    account_deletion: () => startAccountDeletionJob(),
    }),
  });
  // Every API needs its own cache invalidations. Only one process may run workers.
  stops.push(startDatabaseChangeListener());
  if (sharedDevelopment) logger.warn("Shared production services: automatic mutation and cleanup jobs are disabled");
  function startWorkers() {
    for (const [name, begin] of components) {
      try {
        stops.push(begin());
        jobs++;
      } catch (error) {
        setDependency(name, "failed");
        logger.error({ job: name, errorCode: errorCode(error) }, "Startup component failed");
      }
    }
    setDependency("jobs", jobs === components.length ? "ready" : "degraded");
  }
  if (process.env.YALLA_WORKER_LOCK === "1") {
    // Linux flock belongs to the open file description. Keep the parent fd
    // until process exit so shutdown drains every worker before handoff.
    const lock = openSync("/run/yalla-worker.lock", "r");
    const acquire = () => {
      if (stopping) return;
      const result = spawnSync("flock", ["-n", "-E", "75", "3"], {
        stdio: ["ignore", "ignore", "ignore", lock], timeout: 3000,
      });
      if (result.status === 75) {
        setDependency("worker_owner", "pending");
        setDependency("jobs", "ready");
        setTimeout(acquire, 2000).unref();
        return;
      }
      if (result.status !== 0) {
        setDependency("jobs", "failed");
        logger.error("Worker lock unavailable");
        return;
      }
      startWorkers();
      if (jobs === components.length) {
        setDependency("worker_owner", "ready");
        writeFileSync("/tmp/worker-owner", String(process.pid), { mode: 0o600 });
      }
    };
    acquire();
  } else startWorkers();
  // Storage and LISTEN probes are asynchronous by design. Give the banner a
  // short bounded window to report their settled state instead of calling a
  // pending check "not configured".
  const initialPending = ["r2_private", "r2_public_media", "catalog_listener"];
  const probesDeadline = performance.now() + 2500;
  while (initialPending.some(name => dependencyState(name) === "pending") &&
    performance.now() < probesDeadline) {
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  setDependency("server", "ready");
  recordInfrastructureStartup(performance.now() - started);

  const wildcard = address.address === "0.0.0.0" || address.address === "::";
  const ipv4 = Object.values(os.networkInterfaces()).flatMap(entries => entries ?? [])
    .filter(entry => entry.family === "IPv4" && !entry.internal).map(entry => entry.address);
  const host = address.family === "IPv6" ? `[${address.address}]` : address.address;
  const localUrl = `http://${wildcard || address.address === "127.0.0.1" || address.address === "::1" ? "localhost" : host}:${address.port}`;
  const lan = ipv4.filter(ip => wildcard || ip === address.address).map(ip => `http://${ip}:${address.port}`);
  const { provider, publicBaseUrlConfigured } = getMediaConfig();
  const status = firebaseReady && firebaseClientConfigured && jobs === components.length &&
    (environment !== "production" || dependencyState("r2_private") === "ready") ? "SERVER READY" : "SERVER DEGRADED";
  const storageStatus = (name: string) => ({
    ready: "connected", failed: "connection failed", pending: "probing",
    degraded: "degraded", disabled: "not configured", stopping: "stopping",
    configured: "configured",
  })[dependencyState(name)] ?? "unknown";
  const listenerState = dependencyState("catalog_listener");
  const catalogListener = listenerState === "pending" ? "connecting" : listenerState;
  const r2Private = provider === "mock" ? "development mock" : storageStatus("r2_private");
  const whatsApp = hasAutomaticWhatsApp() ? "deep links enabled; Meta configured" : "deep links enabled; Meta disabled";
  const geocoding = configuredGeocodingProvider() ? "Pelias configured" : "local catalog only";
  const report = {
    environment: process.env.YALLA_ENVIRONMENT ?? environment, bind: `${host}:${address.port}`, localUrl, lan,
    configuration: `.env.${process.env.YALLA_ENVIRONMENT ?? (environment === "production" ? "production" : "device")}`,
    publicOrigin: publicOrigin(),
    swagger: environment === "production" ? "disabled" : `${localUrl}/api-docs/`, database: dbKind, orm: "Prisma",
    environmentValidated: true, databaseConnected: probe.available, firebaseReady, firebaseClientConfigured,
    socketReady: Boolean(realtime), backgroundComponentsStarted: jobs,
    catalogListener: dependencyState("catalog_listener"), r2Private,
    r2PublicMedia: storageStatus("r2_public_media"),
    mediaCdn: publicBaseUrlConfigured ? "configured" : "not configured",
    whatsApp, maps: "client configured at build; not verified", geocoding,
    firebaseAuth: firebaseClientConfigured ? "configured" : "not configured",
    fcm: firebaseReady ? "not verified" : "not configured",
    monitoring: enabled ? "active" : "disabled",
    privateMonitoring: privateMonitoringAvailable ? "protected" : "disabled",
    ...swaggerCoverage, databaseConnectionMs: Number(connectionMs.toFixed(2)),
    databaseReadinessMs: Number(probe.checksMs.toFixed(2)),
    startupMs: Number((performance.now() - started).toFixed(2)),
    rssMiB: Number((process.memoryUsage().rss / 1048576).toFixed(1)),
  };
  if (environment !== "production") {
    process.stdout.write([
      "================================================",
      "              YALLA 5ROGA API SERVER",
      "================================================",
      `Environment        ${report.environment}`,
      `Configuration      ${report.configuration}`,
      `Server             ${report.bind}`,
      `Local              ${localUrl}`,
      `LAN                ${lan.join(", ") || "(unavailable on this bind)"}`,
      `Swagger            ${report.swagger}`,
      `Database           ${dbKind} via Prisma`,
      `Environment        validated`,
      `Database           connected (${report.databaseReadinessMs} ms readiness checks, ${report.databaseConnectionMs} ms total)`,
      `Firebase           Admin ${firebaseReady ? "initialized" : "failed"}, client session ${firebaseClientConfigured ? "configured" : "missing key"}`,
      `Socket.IO          attached at /socket.io`,
      `Registered APIs    ${report.apiRoutes} (Swagger ${report.documentedApiRoutes}, ${report.optionalUndocumented.length} dev helpers, ${report.undocumented.length + report.unregistered.length} mismatches)`,
      `Background jobs    ${jobs} components started (catalog listener ${report.catalogListener})`,
      `FCM                ${report.fcm}`,
      `R2 private         ${report.r2Private}`,
      `R2 public media    ${report.r2PublicMedia}; CDN ${report.mediaCdn}`,
      `WhatsApp           ${whatsApp}`,
      `Maps and geocoding ${geocoding}; ${report.maps}`,
      `Monitoring         ${report.monitoring}, private endpoints ${report.privateMonitoring}`,
      `Health checks      /health/live and /health/ready`,
      `Startup            ${report.startupMs} ms, RSS ${report.rssMiB} MiB`,
      status, "================================================",
    ].join("\n") + "\n");
  } else {
    logger.info(report, status);
  }
  if (report.undocumented.length || report.unregistered.length || report.duplicated) {
    logger.warn({ undocumented: report.undocumented, unregistered: report.unregistered, duplicated: report.duplicated }, "Swagger route mismatch");
  }
  process.once("SIGINT", () => void shutdown("SIGINT"));
  process.once("SIGTERM", () => void shutdown("SIGTERM"));
}

process.on("uncaughtExceptionMonitor", error => reportIssue(error, "runtime", "uncaught", undefined, true));
void start().catch(error => {
  process.exitCode = 1;
  const settings = ["DATABASE_URL", "DIRECT_URL", "PORT", "DEPLOYMENT_ENV", "API_BASE_URL", "TRUST_PROXY",
    "WHATSAPP_PROVIDER", "FIREBASE_PRIVATE_KEY", "FIREBASE_API_KEY", "CORS_ORIGINS", "FIREBASE_PROJECT_ID",
    "FIREBASE_CLIENT_EMAIL", "R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_BUCKET_NAME",
    "R2_PUBLIC_BUCKET_NAME", "R2_PUBLIC_BASE_URL", "R2_ENDPOINT", "EXPECTED_R2_ACCOUNT_ID", "EXPECTED_R2_PRIVATE_BUCKET",
    "VALHALLA_ENABLED", "VALHALLA_BASE_URL", "VALHALLA_TIMEOUT_MS", "VALHALLA_ISOCHRONE_TIMEOUT_MS", "VALHALLA_MAX_CONCURRENT_REQUESTS",
    "ROUTING_MATRIX_BATCH_SIZE", "ROUTING_CACHE_TTL_SECONDS", "ROUTING_EXPANSION_ENABLED",
    "ROUTING_EXPANSION_MAX_EDGES", "ROUTING_EXPANSION_MAX_PAYLOAD_BYTES"];
  const reported = error instanceof Error ? error.message.split(" ", 1)[0] : undefined;
  const setting = reported && settings.includes(reported) ? reported : undefined;
  reportIssue(error, "startup", phase, undefined, true);
  if (setting) logger.warn({ phase }, "Check startup configuration");
  void shutdown("startup_failure");
});
