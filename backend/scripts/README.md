# Backend development scripts

Database V2 is deployed on Neon. Start with the [database architecture](../../docs/DATABASE_ARCHITECTURE.md) and [pending application cutover](../../docs/database-v2/application-impact-report.md). Run legacy services and fixture scripts only in a compatible isolated environment.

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
| Current no-data HTTP audit | `phase7-openapi-verification.ts`; serves Swagger locally, probes missing/malformed authentication, forces an unreachable DB target, starts no jobs/socket server |
| Route/contract consistency | `validate-api-docs.ts`; checks operation IDs, refs and Express/OpenAPI parity; explicitly classifies the two local media binary transports |
| Feature HTTP verification | `*-openapi-verification.ts`, `phase*-openapi-*.ts`; read each before use—older scripts may create authenticated fixtures or disposable database schemas |
| Places import/source inspection | `places-*`, `places_sources.py`, `places-requirements.txt`; source/worker/deployment behavior documented in `docs/audit/PLACES_*.md` |
| Database audit/deployment | `database-*`, `deploy-*`, `*-database*`, `neon-sync-deploy.ts`, `review-neon-release.ts`; task authorization, target checks and backup/rehearsal requirements apply |
| Earlier probes/integration evidence | `auth-roundtrip.ts`, `backend-full-integration.ts`, `*-probe.ts`, `*-audit.ts`; retain historical evidence, never assume read-only |

Phase 7/8 runs only the current Swagger/OpenAPI audit. It does not run historical
fixtures, migration/deployment/import scripts or production database commands.
Credentials/private row backups must never enter public reports.
