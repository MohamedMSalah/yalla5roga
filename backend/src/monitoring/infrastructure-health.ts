import { randomUUID } from "node:crypto";
import { readdir } from "node:fs/promises";
import { performance } from "node:perf_hooks";
import type { Application } from "express";
import { prisma } from "../config/database.js";
import { getTravelMatrixService, getValhallaTransitServices } from "../services/routing/valhalla-route-preview.service.js";
import { databaseHealth } from "./health.js";

type CheckStatus = "ready" | "unavailable" | "disabled" | "postgresql" | "pending" | "failed" | "diverged";
type Check = { status: CheckStatus; latencyMs?: number };
type MigrationCheck = Check & { pending?: string[]; failed?: string[]; unexpected?: string[] };
type MigrationRow = { migration_name: string; finished: boolean; rolled_back: boolean };
type RoutingChecks = {
  backendToValhalla: Check;
  egyptGraph: Check & { graphVersion?: string };
  smartMeetup: Check & { matrix: boolean };
};

const probeTimeoutMs = 7_500;
const unavailable: Check = { status: "unavailable" };
// The graph publisher's public Cairo and Giza smoke-test locations.
const origin = { latitude: 30.0444, longitude: 31.2357 };
const destination = { latitude: 30.0259, longitude: 31.2156 };
const profile = { mode: "CAR" } as const;
let startupMs: number | null = null;

export function recordInfrastructureStartup(elapsedMs: number) {
  startupMs = Math.round(elapsedMs);
}

function withDeadline<T>(probe: PromiseLike<T>): Promise<T | undefined> {
  return new Promise(resolve => {
    const deadline = setTimeout(() => resolve(undefined), probeTimeoutMs);
    Promise.resolve(probe).then(result => resolve(result), () => resolve(undefined))
      .finally(() => clearTimeout(deadline));
  });
}

const migrationsDirectory = new URL("../../prisma/migrations/", import.meta.url);
let checkingMigrations: Promise<MigrationCheck> | undefined;
function migrationHealth() {
  checkingMigrations ??= checkMigrations().finally(() => { checkingMigrations = undefined; });
  return withDeadline(checkingMigrations);
}

async function checkMigrations(): Promise<MigrationCheck> {
  const directories = await readdir(migrationsDirectory, { withFileTypes: true });
  const expected = new Set(directories.filter(entry => entry.isDirectory()).map(entry => entry.name));
  if (!expected.size) return unavailable;
  const rows = await prisma.$queryRaw<MigrationRow[]>`
    SELECT migration_name, finished_at IS NOT NULL AS finished, rolled_back_at IS NOT NULL AS rolled_back
    FROM _prisma_migrations
  `;
  const active = rows.filter(row => !row.rolled_back);
  const applied = new Set(active.filter(row => row.finished).map(row => row.migration_name));
  const failed = [...new Set(active.filter(row => !row.finished).map(row => row.migration_name))].sort();
  const pending = [...expected].filter(name => !applied.has(name)).sort();
  const unexpected = [...applied].filter(name => !expected.has(name)).sort();
  const status = failed.length ? "failed" : unexpected.length ? "diverged" : pending.length ? "pending" : "ready";
  return { status, pending, failed, unexpected };
}

async function routingHealth(): Promise<RoutingChecks> {
  const empty = {
    backendToValhalla: unavailable,
    egyptGraph: unavailable,
    smartMeetup: { ...unavailable, matrix: false },
  };
  const routing = getValhallaTransitServices();
  if (!routing) return { ...empty, backendToValhalla: { status: "disabled" } };
  const started = performance.now();
  const signal = AbortSignal.timeout(probeTimeoutMs);
  const graph = await routing.health.check({ signal }).catch(() => null);
  if (!graph) return empty;
  const backendToValhalla: Check = { status: "ready", latencyMs: Math.round(performance.now() - started) };

  const [route, [estimate]] = await Promise.all([
    routing.provider.route(profile, origin, destination, signal).catch(() => null),
    getTravelMatrixService().estimate(
      // Health verification must request a live matrix even if an earlier probe warmed the application cache.
      [{ id: "docker-health-origin", scope: `docker-infrastructure-health:${randomUUID()}`, origin, profile,
        routingAuthorized: true }],
      [{ id: "docker-health-destination", point: destination }], signal,
    ).catch(() => []),
  ]);
  const isRoutable = route?.status === "REACHABLE" && route.value.distance_meters > 0 &&
    route.value.duration_seconds > 0 && route.value.geometry.coordinates.length > 1;
  const matrix = estimate?.status === "REACHABLE" && estimate.routing_graph_version === graph.graphVersion &&
    (estimate.distance_meters ?? 0) > 0 && (estimate.duration_seconds ?? 0) > 0;
  return {
    backendToValhalla,
    egyptGraph: { status: isRoutable ? "ready" : "unavailable", graphVersion: graph.graphVersion },
    smartMeetup: { status: matrix ? "ready" : "unavailable", matrix },
  };
}

export function installInfrastructureHealth(app: Application) {
  app.get("/health/infrastructure", async (req, res) => {
    res.set("Cache-Control", "no-store");
    const address = req.socket.remoteAddress;
    if (process.env.YALLA5ROGA_DOCKER_HEALTH !== "1" ||
        (address !== "127.0.0.1" && address !== "::1" && address !== "::ffff:127.0.0.1")) {
      res.status(404).json({ success: false, message: "Route not found" });
      return;
    }

    const [db, migrations, routing] = await Promise.all([
      withDeadline(databaseHealth(true)),
      migrationHealth(),
      routingHealth(),
    ]);
    const prisma: Check = db?.available ? { status: "ready", latencyMs: db.latencyMs } : unavailable;
    const target = URL.parse(process.env.DATABASE_URL ?? "");
    const isNeon = target?.hostname.endsWith(".neon.tech");
    const neon = {
      status: db?.available ? (isNeon ? "ready" : "postgresql") as CheckStatus : unavailable.status,
      latencyMs: db?.available ? db.latencyMs : undefined,
      port: target ? Number(target.port || "5432") : undefined,
    };
    const checks = { prisma, neon, migrations: migrations ?? unavailable, ...routing };
    const success = Object.values(checks).every(check => check.status === "ready" || check.status === "postgresql");
    res.status(success ? 200 : 503).json({ success, status: success ? "ready" : "unavailable", startupMs, checks });
  });
}
