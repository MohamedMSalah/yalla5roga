# Repository scripts

Database V2 is deployed on Neon. Start with the [database architecture](../docs/DATABASE_ARCHITECTURE.md) and [pending application cutover](../docs/database-v2/application-impact-report.md). Run legacy services and fixture scripts only in a compatible isolated environment.

Run these from the repository root.

- `pnpm docker:yalla5roga:*` manages the unified Docker API and routing container. See the [Docker command reference](../docs/development/RUN_LOCAL_AND_PRODUCTION.md#unified-docker-stack).
- `production-config-audit.mjs`: checks the ignored production profile without printing values. `--inventory` records variable names and source references; `--remote-readonly` checks Neon and Firebase without starting jobs; `--configure-defaults` fills only empty application-managed secrets and supported defaults. See `docs/audit/PRODUCTION_SERVICE_CONFIGURATION.md`.

- `audit-project-structure.py`: read-only local source imports, screen inventory,
  consolidated rule sections and moved-document references. Writes only the
  public JSON report under `docs/audit/`; no network, Flutter execution or DB work.
- `dev-physical-android.ps1` delegates to `pnpm build:apk:device` or, with a device ID, `pnpm run:android:device`. Both read the shared-service device profile through the client allowlist; APK builds are signed device Release ABI splits.
- `optimize-dev-memory.ps1` reports Windows process memory and Gradle
  daemon status. Start with `./scripts/optimize-dev-memory.ps1 -DryRun`.
  See the [Android memory runbook](../docs/development/FLUTTER_ANDROID_SETUP.md#windows-gradle-memory).
- Use the [V2 release tools](../docs/database-v2/verification-report.md) for deployed migration and catalog verification. Review the environment profile and target before using older database wrappers.

Feature and API scripts remain under `backend/scripts/`; Flutter developer
tools remain under `flutter/tool/`. Their existing paths and imports are stable.
