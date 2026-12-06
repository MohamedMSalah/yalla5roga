# Backend development scripts

The backend verification scripts use Database V2. Run fixture scripts against disposable loopback PostgreSQL. [Database architecture](../../docs/DATABASE_ARCHITECTURE.md) · [Application cutover](../../docs/database-v2/application-impact-report.md)

## Live service readiness probes

Run these from `backend/` with the selected ignored profile. They print status and timings, never credentials, device tokens or signed URLs.

- `node --import ../scripts/device-environment.mjs node_modules/tsx/dist/cli.mjs scripts/fcm-validate-only-probe.ts` mints a Firebase Admin OAuth token and sends an FCM HTTP v1 `validate_only` request to the newest active device token. No notification is created or delivered, so a pass proves credentials and token acceptance only, not device delivery.
- `node --import ../scripts/device-environment.mjs node_modules/tsx/dist/cli.mjs scripts/r2-service-verification.ts` exercises signed HEAD, PUT, GET, LIST and DELETE and the presigned upload/download path on isolated `_audit/` objects in both scoped buckets, checks anonymous public read and private denial, verifies the published manifest and every archive with HEAD, ETag `304` and Range, resumes an interrupted archive transfer, then deletes its test objects and confirms absence. The catalog checks are read-only.

## Catalog V2 verification

Create a disposable loopback PostgreSQL database named `yalla_test_v2_catalog` with PostGIS, apply the current Prisma migrations, then apply `database/03_seed_reference_data.sql`. Set `YALLA_TEST_DATABASE_URL` to that database and run `pnpm exec tsx scripts/places-ingestion-verification.ts` from `backend/`. The suite exercises the served OpenAPI, real Express routes and a synthetic provider manifest. Firebase token verification is injected and media uses local mock storage. The fixture removes its rows and temporary source files. Drop the disposable database after verification.

The existing place-branch and place-review verification entry points run this same V2 suite. The V2 readback scripts print aggregate catalog counts using the reviewed target. Historical `deploy-places-*` scripts reference retired migrations. Use the current migration runbook for V2 deployments.

## Outings and chat V2 verification

Use a migrated disposable loopback database named `yalla_test*` with the V2 reference seed and set `YALLA_TEST_DATABASE_URL`. The chat, location-tie, RSVP and phase 3 HTTP launchers exercise the served OpenAPI and actual Express routes with synthetic Firebase identities. They remove their fixtures. Location-tie verification also runs the real PostgreSQL deadline and concurrent ballot tests. The old hosted chat and routing probes and phase 3 deployment utilities are gated as historical evidence.

`pnpm benchmark:database` compares the current V2 outing projection with a V2 refetch after access verification. `pnpm load:local` uses the same disposable database setup and requires k6 on PATH or at `K6_EXECUTABLE`. It seeds a group, a current outing with valid candidates and discoverable fixture venues. The load audit removes the fixtures after the k6 process exits.

Run from `backend/` using the installed Node/tsx toolchain. Read
[root AGENTS.md](../../AGENTS.md) first. Existing script paths are preserved so
historical reports and development commands stay usable.

| Purpose | Scripts / evidence |
|---|---|
| Live FCM readiness | `fcm-validate-only-probe.ts`; Firebase Admin OAuth plus FCM HTTP v1 `validate_only` for the newest registered token. Non-delivering; token acceptance is not delivery. |
| Live R2 and catalog readiness | `r2-service-verification.ts`; isolated signed/presigned object checks, anonymous access boundaries, public archive integrity, ETag and resumed Range, with cleanup |
| Current no-data HTTP audit | `phase7-openapi-verification.ts`; serves Swagger locally, probes missing/malformed authentication, forces an unreachable DB target, starts no jobs/socket server |
| Route/contract consistency | `validate-api-docs.ts`; checks operation IDs, refs and Express/OpenAPI parity; explicitly classifies the two local media binary transports |
| Feature HTTP verification | `*-openapi-verification.ts`, `phase*-openapi-*.ts`; read each before use—older scripts may create authenticated fixtures or disposable database schemas |
| Places import/source inspection | `places-*`, `places_sources.py`, `places-requirements.txt`; source/worker/deployment behavior documented in `docs/audit/PLACES_*.md` |
| Database audit/deployment | `database-*`, `deploy-*`, `*-database*`, `neon-sync-deploy.ts`, `review-neon-release.ts`; task authorization, target checks and backup/rehearsal requirements apply |
| Earlier probes/integration evidence | `auth-roundtrip.ts`, `backend-full-integration.ts`, `*-probe.ts`, `*-audit.ts`; retain historical evidence, never assume read-only |

Phase 7/8 runs only the current Swagger/OpenAPI audit. It does not run historical
fixtures, migration/deployment/import scripts or production database commands.
Credentials/private row backups must never enter public reports.
