# Run Yalla 5roga locally

## Prepare an isolated environment

1. From the root, install the locked backend dependencies with `pnpm --dir backend install --frozen-lockfile`. From `flutter/`, run `flutter pub get`.
2. Provision an empty PostgreSQL database with PostGIS available and verify the database name, server, and role. Use a separate disposable loopback database for tests. Review [Database V2](../DATABASE_ARCHITECTURE.md) and its [seed and utility procedures](../../scripts/README.md).
3. Copy [the example](../../.env.example) to `.env.device` if the file does not exist. Configure the isolated `DATABASE_URL`, the matching direct URL if needed, and development Firebase credentials. Set `API_BASE_URL` to `http://<workstation-lan-ip>:3000` for the physical phone. Use [the environment reference](ENVIRONMENT_CONFIGURATION.md) and [service setup](../SERVICE_SETUP_GUIDE.md).
4. After confirming both connection URLs resolve to the disposable target, apply migrations from `backend/` using `pnpm exec prisma migrate deploy` with that database's URLs in the process environment. Review and apply [the V2 reference seed](../../database/03_seed_reference_data.sql) to the same disposable database where the workflow requires reference data. Use [the testing guide](TESTING.md) for test-only target and bootstrap requirements.
5. From the root, run `pnpm dev:device`. Check `/health/live`, `/health/ready`, and development Swagger at `/api-docs`. Run `pnpm run:android:device <device-id>` in a second terminal with the exact ID of the authorized physical phone. [Android setup](FLUTTER_ANDROID_SETUP.md)

The optional [Valhalla sidecar](VALHALLA_ROUTING.md) is needed to exercise actual road-network calculations. Check the graph and provider status before testing recommendations.

## Development commands

Run these from the root unless a command specifies a package directory.

| Task | Command |
| --- | --- |
| Check API liveness and readiness | `curl -f http://127.0.0.1:3000/health/live` and `curl -f http://127.0.0.1:3000/health/ready` |
| Read the development OpenAPI document | `curl -f http://127.0.0.1:3000/api-docs/openapi.json` |
| Audit routes against OpenAPI and client consumers | `pnpm --dir backend audit:routes` |
| Check the isolated migration ledger | `node scripts/database-status.mjs device` |
| Validate the Valhalla Compose model | `docker compose -f backend/routing/compose.yml config --quiet` |
| Run Flutter quality checks | From `flutter/`, use `flutter analyze` and `flutter test` |
| Build the device-profile APK | `pnpm build:apk:device` |
| Inspect proposed Windows Gradle memory actions | `./scripts/optimize-dev-memory.ps1 -DryRun` |

Test prerequisites and fixture boundaries belong to the [testing guide](TESTING.md). Use the [script index](../../scripts/README.md) for environment and database tools, [backend scripts](../../backend/scripts/README.md) for diagnostics, and [catalog operations](PLACE_CATALOG.md#command-reference) for imports. Use the linked release and routing runbooks before commands that change a database, service, or published artifact.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| API starts but readiness fails | Confirm the V2 migration history and dependency readiness. Inspect redacted server logs. |
| Phone cannot reach API | Check the LAN address, host firewall, API listener and selected device flavor. A physical phone has its own loopback. |
| Authentication fails | Match backend and native Firebase project registrations, enabled providers, and signer fingerprints. |
| No routing results | Check participant readiness, consent, supported modes, graph coverage and configured provider. |
| Environment check reports service targets | The root environment check supports differing profiles and reports missing settings by name. Verify live targets independently. |

## Release

Use the [production deployment runbook](PRODUCTION_DEPLOYMENT.md) for migration, ingress and acceptance checks. Use the [Android release commands](FLUTTER_ANDROID_SETUP.md) for APKs.
