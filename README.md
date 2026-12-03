# Yalla 5roga

Yalla 5roga is an Arabic and English mobile app for planning outings in Egypt. Friends can form groups, send invitations, choose venues through voting, RSVP, check in, and chat. Discover provides a map and place catalog. Smart Meetup uses consented starting points to recommend venues.

The Flutter client calls a Node.js/TypeScript Express API. Prisma and Neon PostgreSQL with PostGIS store application data. Firebase provides identity and push notifications, Socket.IO carries realtime updates, MapLibre renders maps, Valhalla measures road journeys, and Cloudflare R2 stores configured media.

## Start here

1. Install Git, Node.js 24+, pnpm 12.6.0, and Flutter with Dart compatible with [pubspec.yaml](flutter/pubspec.yaml). Install Android SDK tools or Xcode for your target platform. Run `flutter doctor`.
2. From the repository root, run `pnpm --dir backend install --frozen-lockfile`. Run `flutter pub get` from `flutter/`.
3. Prepare an isolated V2 PostgreSQL/PostGIS database and working development credentials using the [local setup](docs/development/RUN_LOCAL_AND_PRODUCTION.md) and [environment reference](docs/development/ENVIRONMENT_CONFIGURATION.md).
4. Start the API with `pnpm dev:device`. For Android, use `pnpm run:android:device <device-id>` from the root. Follow the [Android setup](docs/development/FLUTTER_ANDROID_SETUP.md) for signing and connectivity.
5. Check the [test guide](docs/development/TESTING.md) before running any fixture or integration commands.

The backend startup check requires Database V2. Use the [Flutter and API verification report](docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md), [cutover status](docs/database-v2/application-impact-report.md) and [deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md) for release gates.

## Repository map

| Path | Contents |
| --- | --- |
| [backend](backend/) | Express API, Prisma schema and migrations, ingestion, routing and server tests |
| [flutter](flutter/) | Mobile client, platform projects, assets and Flutter tests |
| [database](database/) | V2 seed, release, catalog and recovery tooling |
| [scripts](scripts/) | Environment, build, and development commands |
| [docs](docs/README.md) | Product requirements, architecture, API reference, runbooks and historical evidence |

Read [CONTRIBUTING.md](CONTRIBUTING.md) for branching and pull requests, [AGENTS.md](AGENTS.md) for repository guidance, and [SECURITY.md](SECURITY.md) for private reporting and credential handling.
