# Yalla 5roga

**Yalla 5roga** is a bilingual (Arabic and English) social outing planner for friends in Egypt. It brings place discovery, group invitations, outing planning, place voting, attendance, GPS check-ins, real-time outing chat, bookmarks, drafts and notifications together in one mobile app.

This monorepo contains a Flutter mobile client and a Node.js/TypeScript REST API, backed by Prisma and Neon PostgreSQL. Flutter uses feature-first Clean Architecture, Provider and Dio; the API uses Express, Firebase Authentication and Socket.IO. Maps use MapLibre and OpenFreeMap, notifications use Firebase Cloud Messaging, and cloud media uses Cloudflare R2 when configured.

## Database V2 and application compatibility

Database V2 is deployed on Neon. It is the sole application persistence contract. Read the [database architecture](docs/DATABASE_ARCHITECTURE.md) and [application cutover report](docs/database-v2/application-impact-report.md) before running services or fixtures. Backend synchronization, Flutter compatibility and hosted cutover must be verified separately; do not run legacy services against the shared V2 database. Preserve applied V2 migrations and existing account identities.

## Contents

- [Database V2 and application compatibility](#database-v2-and-application-compatibility)
- [Requirements](#requirements)
- [Installation](#installation)
- [Run — API](#run--api)
- [Useful API env knobs](#useful-api-env-knobs)
- [API scripts (from backend)](#api-scripts-from-backend)
- [Run — Mobile](#run--mobile)
- [Project structure](#project-structure)
- [Commands](#commands)
- [Documentation](#documentation)

## Requirements

| Component | Requirement |
| --- | --- |
| Source control | Git and access to this private repository |
| Backend | Node.js 24 or newer; pnpm 12.6.0 (pinned in `backend/package.json`) |
| Mobile | Flutter SDK compatible with Dart SDK `^3.13.3` |
| Android | Android SDK, platform tools (ADB), compatible JDK/Gradle tooling and a physical device or emulator |
| iOS | macOS and Xcode for iOS development |
| Database | Existing Neon PostgreSQL database and Prisma connection configuration |
| Identity and push | Existing Firebase project, Admin credentials and matching native app registrations |
| Media | Cloudflare R2 credentials for persistent cloud media; required for hosted production |
| Optional tools/services | Docker for container deployment; Python 3 for the structure audit and supported catalog tooling; WhatsApp Business credentials for automated invitations |

Run `flutter doctor` to check platform tooling before building. See [Flutter Android setup](docs/development/FLUTTER_ANDROID_SETUP.md) and the [service setup guide](docs/SERVICE_SETUP_GUIDE.md).

## Installation

Clone the repository and install the API and Flutter dependencies:

```bash
git clone https://github.com/MohamedMSalah/yalla5roga.git
cd yalla5roga

node --version
pnpm --version
flutter doctor

pnpm --dir backend install --frozen-lockfile
cd flutter
flutter pub get
cd ..
```

The backend install generates the Prisma client through its postinstall script.

### Configure environments

The root `.env.example` is a public, credential-free template. For a **new** setup only, create the required private profiles from it.

Bash:

```bash
cp -n .env.example .env.device
cp -n .env.example .env.production
```

PowerShell:

```powershell
if (!(Test-Path .env.device)) { Copy-Item .env.example .env.device }
if (!(Test-Path .env.production)) { Copy-Item .env.example .env.production }
```

| Profile | Purpose |
| --- | --- |
| `.env.device` | Local API and device-flavor mobile builds. Set `NODE_ENV=development`, `APP_ENV=development`, `HOST=0.0.0.0`, `PORT=3000` and `API_BASE_URL=http://<CURRENT_LAN_IP>:3000`. |
| `.env.production` | Hosted API and production-flavor mobile builds. Set `NODE_ENV=production`, `APP_ENV=production`, `DEPLOYMENT_ENV=production` and configure the public HTTPS API origin and trusted ingress before deployment. |

Fill in the existing service settings privately and preserve existing profiles. Both profiles intentionally share the configured cloud resources when `SHARED_PRODUCTION_SERVICES=true`. Local user actions can therefore mutate live data even though automatic mutation/cleanup jobs are disabled in device mode. Automated tests require a separate disposable loopback test database.

Never commit populated profiles, credentials, signing files or private backups. Never pass a full backend profile to Flutter. The supplied Android launcher forwards only allowlisted client settings.

```bash
pnpm check:environments
```

For the full configuration reference, see [Environment configuration](docs/development/ENVIRONMENT_CONFIGURATION.md).

## Run — API

All commands below start from the repository root unless otherwise noted.

### Local development

```bash
pnpm dev:device
```

The API runs with the device profile and TypeScript watch mode. The default port is 3000.

| Endpoint | Local URL |
| --- | --- |
| API origin | `http://localhost:3000` |
| REST API prefix | `http://localhost:3000/api` |
| Swagger UI | `http://localhost:3000/api-docs` |
| OpenAPI JSON | `http://localhost:3000/api-docs/openapi.json` |
| Liveness | `http://localhost:3000/health/live` |
| Readiness | `http://localhost:3000/health/ready` |
| Socket.IO | Same origin, path `/socket.io` |

Use a compatible V2 target and current runtime configuration; legacy profiles may still point to the retired database. Swagger is disabled in production. Protected REST endpoints and Socket.IO sessions require Firebase authentication. Monitoring endpoints require the configured monitoring credential.

### Production

```bash
pnpm --dir backend install --frozen-lockfile
pnpm --dir backend typecheck
pnpm --dir backend build
pnpm start:production
```

These commands assume the production profile or host-injected configuration is ready and the database schema has already been prepared through the approved release procedure. Do not run production migrations automatically during startup. Review the [production deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md) for target verification, backups, rehearsal, TLS ingress and readiness checks.

A hosting-neutral Docker build is also available:

```bash
docker build -t yalla5roga-api:candidate .
```

The current real-time architecture uses a single long-lived API process; do not assume horizontal scaling is configured.

## Useful API env knobs

These are variable names and documented defaults, not credentials. See `.env.example` for the complete inventory.

| Variable(s) | Purpose / default |
| --- | --- |
| `HOST`, `PORT` | Bind address and port; default `0.0.0.0:3000`. |
| `NODE_ENV`, `APP_ENV`, `DEPLOYMENT_ENV` | Runtime mode; use the selected profile. |
| `API_BASE_URL` | API origin used by mobile builds; no trailing `/api`. |
| `DATABASE_URL`, `DIRECT_URL` | PostgreSQL connection and optional direct migration URL. |
| `EXPECTED_DATABASE_HOST`, `EXPECTED_DATABASE_NAME` | Production database target checks. |
| `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`, `FIREBASE_API_KEY` | Firebase identity and Admin configuration. |
| `EXPECTED_FIREBASE_PROJECT_ID` | Production Firebase target check. |
| `CORS_ORIGINS`, `TRUST_PROXY` | Allowed HTTPS browser origins and exact trusted ingress IPs/CIDRs. |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET_NAME` | Private cloud media storage; hosted production also checks expected account/bucket IDs. |
| `R2_PUBLIC_BUCKET_NAME`, `R2_PUBLIC_BASE_URL` | Optional separate public catalog image storage. |
| `MEDIA_MAX_UPLOAD_BYTES` | Maximum accepted upload size; default/cap 10 MiB. |
| `MEDIA_UPLOAD_URL_TTL_SECONDS`, `MEDIA_SIGNED_URL_TTL_SECONDS` | Upload and private read URL expiration; caps 900s and 300s. |
| `NOTIFICATION_WORKER_INTERVAL_MS`, `NOTIFICATION_WORKER_BATCH_SIZE`, `NOTIFICATION_MAX_ATTEMPTS` | Notification worker controls; defaults 5000ms, 20, 5. |
| `OUTING_ARRIVAL_RADIUS_METERS`, `OUTING_ARRIVAL_MAX_ACCURACY_METERS`, `OUTING_ARRIVAL_WINDOW_MINUTES` | GPS arrival policy settings. |
| `WHATSAPP_PROVIDER`, `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID` | Optional Meta WhatsApp sender; blank provider uses share links. |
| `GEOCODING_PROVIDER`, `GEOCODING_BASE_URL`, `GEOCODING_API_KEY` | Optional configured geocoding service. |
| `PLACES_BATCH_SIZE`, `PLACES_DUPLICATE_DISTANCE_METERS`, `PLACES_MIN_CONFIDENCE` | Operator catalog import settings. |
| `OBSERVABILITY_ENABLED`, `LOG_LEVEL`, `MONITORING_TOKEN` | Logging, observability and protected metrics; token minimum 24 characters. |
| `YALLA_TEST_DATABASE_URL` | Disposable loopback database for automated tests; never the shared live database. |
| `SHARED_PRODUCTION_SERVICES` | Explicit acknowledgment of shared cloud resources. |

## API scripts (from backend)

The API workspace is `backend/` (not `apps/api/`). Enter it before running these scripts:

```bash
cd backend
```

| Command | Purpose |
| --- | --- |
| `pnpm dev` / `pnpm dev:device` | Run the local API in watch mode. |
| `pnpm build` | Generate Prisma Client and compile TypeScript. |
| `pnpm start` / `pnpm start:production` | Run the compiled API with production configuration. |
| `pnpm typecheck` | TypeScript static checks. |
| `pnpm prisma:generate` | Generate the Prisma client. |
| `pnpm prisma:migrate` | Development migration command; use only a disposable compatible target, never shared live services. |
| `pnpm db:deploy` | Deploy migrations after explicit approval, backup and target checks. |
| `pnpm test` | Backend tests with isolated database support. |
| `pnpm test:contract` | Focused observability, security, release and media contract tests. |
| `pnpm audit:routes` | Audit API consumer/route coverage. |
| `pnpm benchmark:http` | HTTP benchmark. |
| `pnpm benchmark:database` | Database outing-access benchmark. |
| `pnpm load:local` | Local load-test tooling. |
| `pnpm places:sync` | Operator catalog synchronization CLI. |

Use only authorized isolated targets for benchmarks and load testing. Review the CLI arguments, target configuration and operational documentation before running migration or catalog-write commands.

## Run — Mobile

Start the device API in a separate terminal first. Configure `.env.device` with the workstation's current LAN IP (reachable from the phone), Firebase client settings and matching native Firebase registration. For a physical Android device, enable USB debugging and authorize the computer.

From the repository root:

```bash
flutter devices
adb devices
pnpm run:android:device <device-id>
```

The launcher runs the device flavor in debug mode with a temporary allowlisted client configuration.

### Build Android release APKs (split per ABI)

```bash
pnpm build:apk:device
pnpm build:apk:production
```

Use the device flavor for local API testing and the production flavor for a configured public HTTPS API. Both release builds require valid Android release signing via ignored `flutter/android/key.properties` and the associated private keystore.

Output directory: `flutter/build/app/outputs/flutter-apk/`.

Each flavor produces three APKs:

- `app-<flavor>-armeabi-v7a-release.apk`
- `app-<flavor>-arm64-v8a-release.apk`
- `app-<flavor>-x86_64-release.apk`

For a compatible ARM64 Android phone, install the device build from the repository root:

```bash
adb install -r "flutter/build/app/outputs/flutter-apk/app-device-arm64-v8a-release.apk"
```

The build scripts do not install or launch APKs. The iOS project is included, but the root build/run helpers currently target Android; follow the platform-specific Firebase and signing setup for iOS.

### Flutter checks

```bash
cd flutter
flutter pub get
flutter analyze
flutter test
```

Run these checks in an appropriate development/test environment, respecting the current verification scope in [AGENTS.md](AGENTS.md).

## Project structure

```text
yalla5roga/
├── backend/                    # Express / TypeScript API
│   ├── src/                    # Server, routes, middleware and business logic
│   ├── prisma/                 # Database schema and migrations
│   ├── scripts/                # API and database operator tools
│   ├── tests/                  # Backend tests
│   └── package.json
├── flutter/                    # Flutter mobile client
│   ├── lib/
│   │   ├── core/               # Shared infrastructure, DI, network and UI
│   │   ├── features/           # Feature-first data/domain/presentation
│   │   ├── main.dart
│   │   └── app.dart
│   ├── assets/                 # Mobile branding, covers, map pins and more
│   ├── android/
│   ├── ios/
│   ├── test/
│   └── pubspec.yaml
├── docs/                       # Product and architecture documentation
│   ├── audit/                  # Verification evidence
│   ├── development/            # Environment and deployment guides
│   └── system-design/          # Historical technical references
├── database/                   # V2 deployment, seeds, catalog and recovery tools
├── logos/                      # Brand reference images
├── scripts/                    # Root development/build/operations helpers
├── .env.example                # Public configuration template
├── Dockerfile                  # API container build
├── package.json                # Root command aliases
├── AGENTS.md                   # Canonical project/agent rules
└── README.md
```

Private root profiles `.env.device` and `.env.production` are intentionally untracked. The backend and Flutter directories retain their separate project boundaries and original commit history.

## Commands

Quick reference from the repository root:

| Command | Purpose |
| --- | --- |
| `pnpm dev:device` | Start local API. |
| `pnpm start:production` | Start compiled hosted API. |
| `pnpm test` | Run backend tests. |
| `pnpm check:environments` | Offline configuration/profile checks. |
| `pnpm build:device` / `pnpm build:apk:device` | Build device release ABI splits. |
| `pnpm build:production` / `pnpm build:apk:production` | Build production release ABI splits. |
| `pnpm run:android:device <device-id>` | Run the Android device flavor in debug mode. |
| `pnpm monitoring:device` | Local monitoring helper. |
| `pnpm project <device\|production> <prisma\|tsx> <arguments>` | Select a profile for an operator command. |
| `node scripts/database-status.mjs production` | Target-checked, read-only migration status. |
| `python scripts/audit-project-structure.py` | Static structure/reference audit; writes only its public audit report. |

For historical pre-V2 OpenAPI/auth-boundary checks with an unreachable verification database target, run `node --import tsx scripts/phase7-openapi-verification.ts` from `backend/`. See the [Phase 7/8 evidence and limits](docs/audit/PHASE_7_8_FINAL_REPORT.md).

### Commit workflow

Read [AGENTS.md](AGENTS.md) before coding and open the monorepo root in agent tools. Stage backend and Flutter changes separately where appropriate:

```bash
git add backend/
git commit -m "Describe the backend change"

git add flutter/
git commit -m "Describe the Flutter change"

git add README.md
git commit -m "Update project documentation"
```

## Documentation

| Reference | Description |
| --- | --- |
| [Product overview](docs/PROJECT_OVERVIEW.md) | Product purpose and main features. |
| [Product scenarios](docs/PRODUCT_SCENARIOS.md) | Canonical product behavior. |
| [System architecture](docs/SYSTEM_ARCHITECTURE.md) | Components and boundaries. |
| [Backend architecture](docs/BACKEND_ARCHITECTURE.md) | API architecture. |
| [Flutter architecture](docs/FLUTTER_ARCHITECTURE.md) | Mobile architecture. |
| [Database architecture](docs/DATABASE_ARCHITECTURE.md) | V2 PostgreSQL schema and data model. |
| [Application cutover](docs/database-v2/application-impact-report.md) | V2 compatibility work and verification limits. |
| [API contracts](docs/API_CONTRACTS.md) | API endpoints and contracts. |
| [Project structure](docs/PROJECT_STRUCTURE.md) | Detailed source map. |
| [Environment configuration](docs/development/ENVIRONMENT_CONFIGURATION.md) | Complete environment reference. |
| [Service setup](docs/SERVICE_SETUP_GUIDE.md) | External service configuration. |
| [Production deployment](docs/development/PRODUCTION_DEPLOYMENT.md) | Deployment and migration safety. |
| [Repository scripts](scripts/README.md) | Operational helper documentation. |

This README describes the checked-in repository and its configuration requirements; it does not certify a successful production deployment or runtime readiness.
