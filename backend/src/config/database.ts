import { PrismaClient } from "@prisma/client";
import { Client } from "pg";
import { enabled } from "../monitoring/config.js";
import { logger } from "../monitoring/logger.js";
import { observe } from "../monitoring/metrics.js";
import { instrumentPrisma } from "../monitoring/prisma.js";

const globalForPrisma = globalThis as unknown as {
  prisma?: PrismaClient;
};

/**
 * Neon dashboard strings include `channel_binding=require`. Prisma's query
 * engine does not implement SCRAM channel binding, and Neon then closes the
 * socket.
 * The `-pooler` host is PgBouncer. It closes idle server connections, which
 * Prisma reports as `Error { kind: Closed, cause: None }`. This process is a
 * long-running server, so it uses the direct host instead.
 */
function connectionString(raw: string | undefined): string | undefined {
  if (!raw) return raw;

  const queryIndex = raw.indexOf("?");
  let base = queryIndex === -1 ? raw : raw.slice(0, queryIndex);
  const params = new URLSearchParams(
    queryIndex === -1 ? "" : raw.slice(queryIndex + 1),
  );

  params.delete("channel_binding");
  params.delete("pgbouncer");
  base = base.replace(/@([^/@?]+)-pooler(\.)/, "@$1$2");

  if (!params.has("sslmode")) {
    params.set("sslmode", "require");
  }
  if (!params.has("connection_limit")) params.set("connection_limit", "5");
  if (!params.has("connect_timeout")) params.set("connect_timeout", "10");
  if (!params.has("pool_timeout")) params.set("pool_timeout", "10");

  const query = params.toString();
  return query.length > 0 ? `${base}?${query}` : base;
}

const url = connectionString(process.env.DATABASE_URL);

function createClient() {
  const client = new PrismaClient({
    datasources: url ? { db: { url } } : undefined,
    // Row-locked workflows can queue behind a concurrent request over Neon.
    transactionOptions: { maxWait: 10_000, timeout: 15_000 },
    log: enabled ? [{ emit: "event", level: "query" } as const] : [],
  });
  if (enabled) {
    client.$on("query", event => observe("db_engine_query_seconds", event.duration / 1000));
  }
  return instrumentPrisma(client);
}

export const prisma = globalForPrisma.prisma ?? createClient();

/** Session-level locks and LISTEN require a connection outside transaction pooling. */
export function createDirectDatabaseSession(applicationName: string) {
  const direct = new URL(process.env.DATABASE_URL!);
  direct.hostname = direct.hostname.replace("-pooler.", ".");
  for (const key of ["schema", "connection_limit", "pool_timeout", "connect_timeout", "channel_binding", "pgbouncer"]) {
    direct.searchParams.delete(key);
  }
  if (direct.hostname.endsWith(".neon.tech")) direct.searchParams.set("sslmode", "verify-full");
  return new Client({
    connectionString: direct.toString(),
    application_name: applicationName,
    connectionTimeoutMillis: 15_000,
    query_timeout: 10_000,
    keepAlive: true,
  });
}

const requiredV2Migrations = [
  "20261202000000_database_v2_initial",
  "20261202010000_account_erasure_tombstones",
  "20261202011000_catalog_venue_trigger_return",
  "20261202012000_notification_client_preferences",
  "20261202013000_invitation_decision_timestamp",
  "20261202014000_voting_eligibility_at_close",
  "20261202015000_manual_catalog_source",
  "20261204000000_compact_catalog_change_dependencies",
  "20261204010000_compact_catalog_public_detail_dependencies",
  "20261205000000_group_activity_views",
];

export async function assertDatabaseV2(): Promise<void> {
  const [metadata] = await prisma.$queryRaw<Array<{ ready: boolean }>>`
    SELECT to_regclass('_prisma_migrations') IS NOT NULL
       AND to_regclass('catalog_state') IS NOT NULL
       AND to_regclass('outing_participants') IS NOT NULL AS ready
  `;
  if (!metadata?.ready) throw new Error("Database V2 schema is required");
  const rows = await prisma.$queryRaw<Array<{ migration_name: string }>>`
    SELECT migration_name FROM _prisma_migrations
    WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL
  `;
  const applied = new Set(rows.map(row => row.migration_name));
  const pending = requiredV2Migrations.filter(migration => !applied.has(migration));
  if (pending.length > 0) {
    const message = "Required Database V2 migrations are pending. Review Prisma migration status and deploy approved migrations before starting the backend.";
    logger.error({ pendingMigrations: pending }, message);
    throw new Error(`${message} Pending migrations: ${pending.join(", ")}`);
  }
}

if (process.env.NODE_ENV !== "production") {
  globalForPrisma.prisma = prisma;

}

export default prisma;
