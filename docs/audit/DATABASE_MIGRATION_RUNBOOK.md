# Yalla 5roga — Database Migration Runbook (Self-Hosted PostgreSQL 18.7)

**Date:** 2026-12-25  
**Target Migration:** `20261225000000_require_saved_location_onboarding` (#29)  
**Migration SHA-256 Checksum:** `4855cc17b0574b5f11a9df387f8bffc58405351a40228cc5933568efcc72eea0`  
**Database:** Self-hosted PostgreSQL `18.7` + PostGIS `3.6.4` (`yalla5roga_database_v2`, ~`153 MB`, internal-only Docker network `yalla5roga-production_database`).

---

## 1. Security Model (Zero TCP Superuser, Zero Runtime DDL)

Production `pg_hba.conf` allows TCP connections **only** for `yalla_app` over TLS (`scram-sha-256`).
- `postgres` (superuser) is restricted to local Unix socket inside the container.
- `yalla_owner` (`NOLOGIN`) owns all application tables, sequences, and non-extension functions.
- `yalla_app` (`LOGIN`, `CONNECTION LIMIT 24`) has DML + function `EXECUTE` only (no DDL, no `_prisma_migrations` writes).

To run **official `prisma migrate status` / `prisma migrate deploy`** without exposing TCP or granting DDL to `yalla_app` or manually inserting rows into `_prisma_migrations`, `deploy/db/manage migrate-status|migrate-deploy` implements an **ephemeral administrative migration role**:

1. Generates a random 64-hex password and an ISO-8601 UTC expiry literal (`date -u -d '+15 minutes' +%Y-%m-%dT%H:%M:%SZ`).
2. Creates temporary role `yalla_migrator` (`LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE INHERIT NOBYPASSRLS CONNECTION LIMIT 2 VALID UNTIL '<iso-utc>'`), grants `yalla_owner`, and sets `ALTER ROLE yalla_migrator SET role = 'yalla_owner'` so every created object is owned by `yalla_owner`.
3. Temporarily inserts `hostssl yalla5roga_database_v2 yalla_migrator all scram-sha-256` before the trailing `reject` rule in `/run/dbtls/hba` and runs `SELECT pg_reload_conf();`.
4. Runs the official Prisma CLI container (`yalla5roga-migration:production-<arch>`, built via `node scripts/build-production.mjs migration --platform linux/<arch>`) attached exclusively to the internal `yalla5roga-production_database` network with `NODE_EXTRA_CA_CERTS=/run/yalla-db.crt`.
5. On `migrate-deploy`, immediately re-applies `deploy/db/grants.sql` so `yalla_app` receives `EXECUTE` on any new functions while `_prisma_migrations` and `spatial_ref_sys` stay write-protected.
6. A bash `trap cleanup_migrator EXIT` **always** removes the temporary HBA line, reloads PostgreSQL, and runs `DROP ROLE IF EXISTS yalla_migrator;`.

---

## 2. Rehearsal Verification Results (Isolated PostgreSQL 18.7 / PostGIS 3.6.4)

Executed via `rehearse-migration-and-backup.ps1` simulating exact production roles (`yalla_owner NOLOGIN`, `yalla_app LOGIN`, restricted grants):

| Check | Measured Result |
|---|---|
| `yalla_app` DDL blocked (`CREATE TABLE`) | **`true`** |
| Migration file SHA-256 == Prisma `_prisma_migrations.checksum` | **`true`** (`4855cc17b0574b5f11a9df387f8bffc58405351a40228cc5933568efcc72eea0`) |
| Official `prisma migrate deploy` duration via `yalla_migrator` | **`2,878 ms`** |
| Applied ledger count (`_prisma_migrations`) | **`29`** |
| Owner of `v2_sync_location_onboarding_on_delete()` | **`yalla_owner`** |
| Active user backfill mismatch count | **`0`** (`u_t0=false`, `u_t2=true`, `u_f1=true`, `u_f0=false`) |
| Restricted `yalla_app` delete last location → flag reset | **`f`** |
| Restricted `yalla_app` re-insert location → flag updated | **`t`** |
| Temporary `yalla_migrator` dropped cleanly | **`true`** |

**Transaction & Lock Behavior:** `migration.sql` wraps the `UPDATE users ... WHERE ... IS DISTINCT FROM ...`, `CREATE FUNCTION`, and `CREATE TRIGGER sync_location_onboarding_on_delete` in a single `BEGIN; ... COMMIT;` transaction. On a `153 MB` database with a small `users` table, the `SHARE ROW EXCLUSIVE` lock from `CREATE TRIGGER` on `saved_locations` completes in milliseconds. No columns are dropped or altered; existing `2b60d50` backend continues serving safely throughout migration.

---

## 3. Authorized Production Execution Procedure (DO NOT RUN WITHOUT APPROVAL)

```bash
# 1. Source architecture/state configuration
set -a; source /etc/yalla5roga/database.conf; set +a
export YALLA_MIGRATION_IMAGE=yalla5roga-migration:production-amd64

# 2. Pre-migration encrypted backup (R2 + local SHA-256)
sudo systemctl start yalla-backup.service
sudo journalctl -u yalla-backup.service -n 25 --no-pager

# 3. Inspect migration status via ephemeral yalla_migrator (read-only)
sudo -E bash /opt/yalla5roga/deploy/db/manage migrate-status

# 4. Apply migration #29 via official Prisma CLI + re-apply grants.sql + cleanup
sudo -E bash /opt/yalla5roga/deploy/db/manage migrate-deploy

# 5. Post-migration verification (read-only)
sudo docker exec -u postgres yalla5roga-production-postgres-1 psql -XqAt -d yalla5roga_database_v2 \
  -c "SELECT count(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL;" \
  -c "SELECT count(*) FROM users WHERE status='active' AND location_onboarding_completed IS DISTINCT FROM EXISTS (SELECT 1 FROM saved_locations sl WHERE sl.user_id = users.id);" \
  -c "SELECT count(*) FROM pg_roles WHERE rolname='yalla_migrator';"
# Expected: 29, 0, 0
```

## 4. Rollback Compatibility

- Migration #29 is **expand-only** (additive trigger + backfill alignment of an existing boolean column).
- Rolling back the **backend application** (`sudo yalla5roga-rollback backend recover`) to `2b60d50` is **100% compatible** with the migrated 29-migration schema — and the PostgreSQL trigger keeps `location_onboarding_completed` accurate even when `2b60d50` deletes a user's last saved location.
- Only if the trigger itself must be reverted, apply a **forward corrective migration** (`DROP TRIGGER ...; DROP FUNCTION ...;`) via `yalla_migrator`; never mutate `_prisma_migrations` or reset the database.
