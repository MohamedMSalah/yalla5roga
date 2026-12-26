import { isolatedDatabase } from "./support/isolated-database.js";
import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { randomBytes } from "node:crypto";
import { copyFile, cp, mkdir, mkdtemp, readdir, rm } from "node:fs/promises";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { Client } from "pg";

const groupActivityMigration = "20261205000000_group_activity_views";
const geographicSearchMigration = "20261210030000_smart_meetup_geographic_search";
const savedLocationOnboardingMigration = "20261225000000_require_saved_location_onboarding";
const groupInvitationLifecycleMigration = "20261226000000_group_creation_idempotency_and_invitation_timestamps";
const prismaCli = createRequire(import.meta.url).resolve("prisma/build/index.js");
const prismaDir = fileURLToPath(new URL("../prisma/", import.meta.url));
const run = promisify(execFile);

test("Database V2 readiness requires completed group-activity and geographic-search migrations", {
  skip: !isolatedDatabase,
  timeout: 120_000,
}, async (t) => {
  const originalUrl = process.env.DATABASE_URL!;
  const target = new URL(originalUrl);
  const database = `yalla_test_group_guard_${randomBytes(8).toString("hex")}`;
  target.pathname = `/${database}`;
  const admin = new Client({ connectionString: originalUrl });
  let created = false;
  let disconnect: (() => Promise<void>) | undefined;
  const priorPrismaDir = await mkdtemp(join(tmpdir(), "yalla-prisma-prior-"));
  const deploy = (schema: string) => run(process.execPath, [
    prismaCli, "migrate", "deploy", "--schema", schema,
  ], {
    env: { ...process.env, DATABASE_URL: target.href, DIRECT_URL: target.href },
    signal: t.signal,
  });

  try {
    await admin.connect();
    await admin.query(`CREATE DATABASE "${database}"`);
    created = true;

    const sourceMigrations = join(prismaDir, "migrations");
    const priorMigrations = join(priorPrismaDir, "migrations");
    await mkdir(priorMigrations);
    const entries = await readdir(sourceMigrations, { withFileTypes: true });
    await Promise.all([
      copyFile(join(prismaDir, "schema.prisma"), join(priorPrismaDir, "schema.prisma")),
      copyFile(join(sourceMigrations, "migration_lock.toml"), join(priorMigrations, "migration_lock.toml")),
      ...entries
        .filter(entry => entry.isDirectory() && entry.name < groupActivityMigration)
        .map(entry => cp(join(sourceMigrations, entry.name), join(priorMigrations, entry.name), {
          recursive: true,
        })),
    ]);
    await deploy(join(priorPrismaDir, "schema.prisma"));

    process.env.DATABASE_URL = target.href;
    const { prisma, assertDatabaseV2, readDatabaseReadiness } = await import("../src/config/database.js");
    disconnect = () => prisma.$disconnect();
    const [prior] = await prisma.$queryRaw<Array<{ postgis: string; views: string | null }>>`
      SELECT PostGIS_Version() AS postgis, to_regclass('outing_voting_views')::text AS views
    `;
    assert.ok(prior?.postgis);
    assert.equal(prior.views, null);
    const pending = /20261205000000_group_activity_views/;
    await t.test("rejects with every prior migration applied", async () => {
      await assert.rejects(assertDatabaseV2, pending);
    });

    await deploy(join(prismaDir, "schema.prisma"));
    await t.test("accepts after applying the full migration chain", async () => {
      await assert.doesNotReject(assertDatabaseV2);
      assert.deepEqual(await readDatabaseReadiness(true), []);
    });
    await t.test("rejects incomplete WhatsApp schema even while loading tombstones", async () => {
      const migration = "20261214000000_whatsapp_reverse";
      await prisma.$executeRaw`UPDATE _prisma_migrations SET finished_at = NULL WHERE migration_name = ${migration}`;
      await assert.rejects(readDatabaseReadiness(true), new RegExp(migration));
      await prisma.$executeRaw`UPDATE _prisma_migrations SET finished_at = now() WHERE migration_name = ${migration}`;
    });
    await t.test("rejects an unfinished migration record", async () => {
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = NULL
        WHERE migration_name = ${groupActivityMigration}
      `;
      await assert.rejects(assertDatabaseV2, pending);
    });
    await t.test("rejects a rolled-back migration record", async () => {
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = now(), rolled_back_at = now()
        WHERE migration_name = ${groupActivityMigration}
      `;
      await assert.rejects(assertDatabaseV2, pending);
    });
    await t.test("rejects when the geographic recommendation trigger migration is missing", async () => {
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET rolled_back_at = NULL
        WHERE migration_name = ${groupActivityMigration}
      `;
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = NULL
        WHERE migration_name = ${geographicSearchMigration}
      `;
      await assert.rejects(assertDatabaseV2, new RegExp(geographicSearchMigration));
    });
    await t.test("rejects when the mandatory saved location onboarding migration is missing", async () => {
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = now()
        WHERE migration_name = ${geographicSearchMigration}
      `;
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = NULL
        WHERE migration_name = ${savedLocationOnboardingMigration}
      `;
      await assert.rejects(assertDatabaseV2, new RegExp(savedLocationOnboardingMigration));
      await assert.rejects(readDatabaseReadiness(true), new RegExp(savedLocationOnboardingMigration));
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = now()
        WHERE migration_name = ${savedLocationOnboardingMigration}
      `;
      await assert.doesNotReject(assertDatabaseV2);
    });
    await t.test("rejects when the group invitation idempotency/lifecycle migration is missing", async () => {
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = NULL
        WHERE migration_name = ${groupInvitationLifecycleMigration}
      `;
      await assert.rejects(assertDatabaseV2, new RegExp(groupInvitationLifecycleMigration));
      await assert.rejects(readDatabaseReadiness(true), new RegExp(groupInvitationLifecycleMigration));
      await prisma.$executeRaw`
        UPDATE _prisma_migrations SET finished_at = now()
        WHERE migration_name = ${groupInvitationLifecycleMigration}
      `;
      await assert.doesNotReject(assertDatabaseV2);
    });
  } finally {
    process.env.DATABASE_URL = originalUrl;
    await disconnect?.();
    try {
      if (created) await admin.query(`DROP DATABASE "${database}"`);
    } finally {
      await admin.end();
      await rm(priorPrismaDir, { recursive: true, force: true });
    }
  }
});
