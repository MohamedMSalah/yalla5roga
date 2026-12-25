# Yalla 5roga — Backup & Restore Verification Report

**Date:** 2026-12-25  
**Source of Truth:** Self-hosted PostgreSQL `18.7` + PostGIS `3.6.4` (`yalla5roga_database_v2`)

---

## 1. Recovery & Secret Audit of `r2-backup.mjs`

- **Recovered read-only** from production VPS `/opt/yalla5roga/deploy/db/r2-backup.mjs` (`3,209` bytes, `sha256: b54a4cf62535682c2394e148c2bae80932f876ad430fe4e619884bb9cdcdb321`).
- **Secret audit:** **PASS — 0 embedded credentials, tokens, bucket names, account IDs, or endpoints.** All R2 settings are loaded dynamically from `R2_ENV_FILE`.
- **Improvement applied:** Default `R2_ENV_FILE` updated to prefer `/etc/yalla5roga/selfhosted/backend.env` (falling back to `/etc/yalla5roga/production.env` only if absent/overridden).
- **Stored in two locations:**
  - `scripts/ops/r2-backup.mjs` (version-controlled canonical copy)
  - `deploy/db/r2-backup.mjs` (runtime copy matching VPS `/opt/yalla5roga/deploy/db/r2-backup.mjs`; `.gitignore`d under `/deploy/`)
- **Note on AWS SDK v3 checksums:** During mock S3 testing, AWS SDK v3 defaulted to `aws-chunked` trailing checksum framing; live Cloudflare R2 already accepted the existing script on `2026-12-25` (verified drill in `PRODUCTION_READINESS_20261225.md`). Adding `requestChecksumCalculation: "WHEN_REQUIRED"` is recommended as a minor future hardening if any S3-compatible proxy rejects `aws-chunked`.

---

## 2. Automated Verification Results

### 2.1 `r2-backup.mjs` End-to-End Mock S3/R2 Verification (`verify-r2-backup.mjs`)

Executed strictly against a local loopback HTTP mock S3 server (zero cloud writes):
- `upload`: Uploaded `.dump.age` + `.age.sha256` — **PASS**
- `HeadObject` size verification: Exact byte-length match enforced — **PASS**
- Retention pruning (`R2_RETENTION_DAYS=14`): Seeded 20-day-old archive was automatically pruned — **PASS**
- `list`: Returned exact 2 active backup objects — **PASS**
- `download` + SHA-256 verification: Downloaded bytes matched original SHA-256 exactly — **PASS**

### 2.2 Isolated PostgreSQL 18.7 `pg_dump` / `pg_restore` Drill

Executed inside `rehearse-migration-and-backup.ps1` after applying migration #29:

| Metric | Measured Value |
|---|---|
| Format | `pg_dump -Fc -Z 6` |
| Archive size | `831,952` bytes (rehearsal DB with 29 migrations + test fixtures) |
| Archive SHA-256 | `c26771900a1ad70562b3e99f1871586ecdb4c6d9de42ca345a430fe65df0381e` |
| TOC entries (`pg_restore --list`) | `2,050` |
| Decode check (`pg_restore -f /dev/null`) | **PASS** |
| Total dump + verify + scratch restore time | `4,539 ms` |
| Original vs restored base tables | **`108` / `108`** |
| Restored applied migrations | **`29`** |
| Restored `sync_location_onboarding_on_delete` trigger | **`1`** |
| Restored `users` / `saved_locations` rows | **`4` / `3` (exact match)** |

### 2.3 Existing Production VPS Backup Status (Read-Only Verified)

- `yalla-backup.timer`: **`active`** (daily `02:30 UTC`; last run `2026-12-25 02:32:03 UTC`, next `2026-12-26 02:32:05 UTC`).
- Two verified local dumps present in `/var/backups/yalla/` (`19,685,096` bytes each).
- `age` public recipient configured (`AGE_RECIPIENT=age1...`); private decryption key held **strictly off-host** (never stored on VPS or in Git).
- `R2_BACKUP_PREFIX=backups/postgres`, `R2_RETENTION_DAYS=14` active; local retention `7` days.
- Prior live R2 restore drill (`20261225T022621Z.dump.age`, `19,690,096` bytes) documented in [PRODUCTION_READINESS_20261225.md](PRODUCTION_READINESS_20261225.md#8-encrypted-off-host-backups--restoration-drill).

---

## 3. Disaster Recovery Procedure

1. Download `<timestamp>.dump.age` and `<timestamp>.age.sha256` from private R2 bucket `<private-r2-bucket>/backups/postgres/`.
2. Verify ciphertext integrity: `sha256sum --strict -c <timestamp>.age.sha256`.
3. Decrypt using the **off-host** private `age` key (never copy the key permanently to the VPS):  
   `age -d -i /dev/stdin -o /tmp/restore.dump <timestamp>.dump.age < /path/to/yalla-backup.age.key`
4. Verify `pg_restore --list /tmp/restore.dump` and `pg_restore -f /dev/null /tmp/restore.dump`.
5. Restore into a **fresh scratch database** (`createdb -T template0 drill_restore` + `pg_restore -1 --no-owner --no-acl -d drill_restore /tmp/restore.dump`). Never restore over a live populated database.
6. Compare table counts, `_prisma_migrations` (`29`), triggers (`sync_location_onboarding_on_delete`), and key row counts.
7. Shred temporary decrypted dump (`shred -u /tmp/restore.dump`) and drop scratch DB after verification.
