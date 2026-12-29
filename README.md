<p align="center">
  <img src="flutter/assets/logos/Yalla5roga%20logo.png" alt="Yalla 5roga logo" width="156">
</p>

# Yalla 5roga

**Plan a group outing in Egypt, discover places, and find a venue people can actually reach.**

[![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B)](flutter/pubspec.yaml)
[![Node.js](https://img.shields.io/badge/Node.js-Express-339933)](backend/package.json)
[![PostGIS](https://img.shields.io/badge/PostgreSQL-PostGIS-4169E1)](backend/prisma/schema.prisma)
[![Valhalla](https://img.shields.io/badge/Routing-Valhalla-6E40C9)](backend/routing/compose.yml)

**Status** · Active development. See [release evidence](docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md) for deployment and device acceptance.

## Download for Android

Choose **one APK** for your device. Most Android phones use **ARM64**. GitHub and Google Drive offer identical files for [v1.0.10](https://github.com/MohamedMSalah/yalla5roga/releases/tag/v1.0.10).

| Device | Architecture | GitHub | Google Drive |
| --- | --- | --- | --- |
| Most Android phones | `arm64-v8a` | [Download APK](https://github.com/MohamedMSalah/yalla5roga/releases/download/v1.0.10/Yalla5roga-v1.0.10-arm64-v8a.apk) | [Download APK](https://drive.usercontent.google.com/download?id=1r9LNRtlkiM_rpcy2_HDhlowlunHD-8IB&export=download&confirm=t) |
| Older 32-bit ARM devices | `armeabi-v7a` | [Download APK](https://github.com/MohamedMSalah/yalla5roga/releases/download/v1.0.10/Yalla5roga-v1.0.10-armeabi-v7a.apk) | [Download APK](https://drive.usercontent.google.com/download?id=1oAMwfyjjlwTKdTIQ-QMB5CcC59ZR23Jm&export=download&confirm=t) |
| 64-bit x86 devices and emulators | `x86_64` | [Download APK](https://github.com/MohamedMSalah/yalla5roga/releases/download/v1.0.10/Yalla5roga-v1.0.10-x86_64.apk) | [Download APK](https://drive.usercontent.google.com/download?id=1PJStBYmNUqsqE6_i013-Szdu3zOPQnWl&export=download&confirm=t) |

## Overview

Friends and families can plan where to go without coordinating invitations, venue choices, and attendance in separate chats. The Flutter app supports English and Arabic with right-to-left layouts. An Express API coordinates shared plans, while the app keeps supported catalog and outing data available locally.

## Key features

| Feature | What it does |
| --- | --- |
| [Account setup](docs/USER_SCENARIOS.md#142-account-and-authentication) | Sign in with a phone number and password, or verify your phone by SMS when creating an account. New accounts save a private default starting location before entering Home. |
| [Groups](docs/USER_SCENARIOS.md#144-invitation-and-membership) | Create groups, invite people by phone, view member avatars and latest message previews, and manage membership. |
| [Outings and special events](docs/USER_SCENARIOS.md#143-outing-creation) | Draft a plan, choose venues, and coordinate around a group or standalone occasion. |
| [Voting, RSVP and check-in](docs/USER_SCENARIOS.md#145-place-voting) | Vote on venue options, record attendance intentions, and verify eligible arrivals using foreground GPS with permission. |
| [Smart Meetup](docs/development/SMART_MEETUP_SEARCH.md) | Rank venues reachable from eligible group starting points with Group Smart Meetup. |
| [Discover](docs/USER_SCENARIOS.md#1410-discover-and-suggestions) | Browse venue branches and Egyptian landmarks on the unified `AppMap`, create outings directly from landmarks, filter the catalog, save places, and see reviews. |
| [Offline access](docs/development/DISCOVER_LOCAL_CATALOG.md) | Silently sync installed catalog coverage to SQLite with cached map regions and supported offline snapshots. |
| [Outing chat](docs/VOICE_NOTES.md) | Coordinate in an authorized chat with live updates, hardened Socket.IO voice notes (LRU disk cache, retry queue, interruption handling), cached history, and queued sends. |
| [Notifications](docs/NOTIFICATIONS.md) | Receive invitation and outing updates in stacked, expandable chat notification cards and eligible push notifications. |
| [Location privacy](docs/AUTHENTICATION_AND_AUTHORIZATION.md#smart-meetup-location-authorization) | Manage saved or temporary starting locations and control their use for meetup routing. |

## Technology stack

| Layer | Implementation |
| --- | --- |
| Mobile | Flutter, Dart, Provider, Dio, Material 3 |
| API | Node.js, TypeScript, Express, Zod, OpenAPI |
| Database | Self-hosted PostgreSQL 18.7, PostGIS 3.6.4, Prisma (Oracle Cloud). [Deployment guide](VPS_DEPLOYMENT.md) |
| Local storage | SQLite with sqflite, SharedPreferences, native map cache |
| Identity | Firebase Authentication and Admin SDK, server-managed bcrypt passwords |
| Realtime and push | Socket.IO, Firebase Cloud Messaging, backend outbox |
| Maps and routing | MapLibre Native, OpenFreeMap basemap, private Valhalla routing |
| Infrastructure | Docker, Compose, Cloudflare R2 integration |
| Monitoring | Pino, Prometheus, Grafana, Firebase Crashlytics |
| Testing | Node test runner with tsx, Flutter host tests, optional PostgreSQL/PostGIS fixtures and k6 |

## Architecture

Flutter reads installed Discover coverage locally and uses REST for shared state and reconciliation. The API verifies Firebase identity and applies resource-level authorization before writes, room joins, or access to private location data. PostgreSQL owns application state, and Valhalla supplies optional personal travel estimates after a member opens a Smart Meetup place. [System architecture](docs/SYSTEM_ARCHITECTURE.md) · [System design](docs/SYSTEM_DESIGN.md)

```mermaid
flowchart LR
    App["Flutter app"] --> Local["SQLite and local caches"]
    App -->|"REST and Socket.IO"| API["Express API"]
    App -->|"Identity and push"| Firebase["Firebase Auth and FCM"]
    API -->|"Identity verification and push"| Firebase
    API --> DB["PostgreSQL 18.7 + PostGIS (Oracle Cloud)"]
    API --> Router["Private Valhalla routing"]
    API --> Media["Cloudflare R2"]
```

## Engineering highlights

- **Local catalog updates.** Verified snapshots and cursor-based deltas populate SQLite. Viewport queries and ordinary search use installed coverage, with a bounded API fallback when coverage is unavailable. [Catalog synchronization](docs/development/DISCOVER_LOCAL_CATALOG.md#synchronization-and-storage)
- **Smart Meetup.** PostGIS finds venue branches and ranks them by geographic distance and fairness. Place details can show personalized transportation estimates. [Database design](docs/DATABASE_ARCHITECTURE.md#smart-meetup-spatial-discovery)
- **Realtime with REST recovery.** Authorized Socket.IO rooms notify active clients. Reconciliation through REST repairs missed events, and message IDs deduplicate chat delivery. [Backend architecture](docs/BACKEND_ARCHITECTURE.md)
- **Account-scoped persistence.** Cached state is scoped to the current account and API origin. The public catalog, private pins, and native map packs have separate storage lifecycles. [Mobile architecture](docs/FLUTTER_ARCHITECTURE.md#maps-and-offline-storage)

## Getting started

With the project’s [Node and pnpm versions](backend/package.json) and a [compatible Flutter SDK](flutter/pubspec.yaml), run these commands from the repository root:

```sh
pnpm --dir backend install --frozen-lockfile
cd flutter
flutter pub get
```

Follow the [local development guide](docs/development/RUN_LOCAL_AND_PRODUCTION.md) to configure a disposable PostGIS database and matching Firebase development registration before starting the API or connecting a physical Android device.

### Backend and routing in Docker

Start Docker Desktop in Linux-container mode, then run `pnpm docker:yalla5roga:start` from the repository root. The `yalla5roga:latest` image runs the Express API and Valhalla together with the existing Egypt graph mounted read-only. The API and Swagger are available at `http://127.0.0.1:3000` and `http://127.0.0.1:3000/api-docs`. See the [Docker command guide](docs/development/RUN_LOCAL_AND_PRODUCTION.md#unified-docker-stack) for environment setup, status checks and rebuilds.

## Documentation

| Start here | Details |
| --- | --- |
| [Documentation index](docs/README.md) | Main references and evidence by topic |
| [Development](docs/development/RUN_LOCAL_AND_PRODUCTION.md) | Local setup, commands, and troubleshooting |
| [Architecture](docs/SYSTEM_ARCHITECTURE.md) | Runtime boundaries and design references |
| [Product and features](docs/USER_SCENARIOS.md) | User journeys, lifecycle, and verification status |
| [Database V2](docs/DATABASE_ARCHITECTURE.md) | Schema, migration authority, and spatial design |
| [API](docs/API_CONTRACTS.md) | REST and Socket.IO conventions with links to OpenAPI source |
| [Security](SECURITY.md) | Private reporting and application security references |
| [Testing](docs/development/TESTING.md) | Host tests, optional fixtures, and device acceptance |
| [Deployment](docs/development/PRODUCTION_DEPLOYMENT.md) | Staging, migration, ingress, and Android release gates |

## Project status

The repository contains the Android build workflow and an iOS project scaffold. Verify hosted API, native push and GPS, routing coverage, and offline behavior on the intended release target. Current implementation and release evidence are tracked in the [verification index](docs/audit/README.md). [Contributing](CONTRIBUTING.md)

## Author

[Mohamed Mohamed Salah](https://github.com/MohamedMSalah)

## License and data attribution

Project-wide licensing is unspecified. The backend package declares ISC in its [manifest](backend/package.json). Map and venue data retain their source terms, including © OpenStreetMap contributors where applicable. [Data sources and rights](docs/development/PLACE_CATALOG.md#sources-and-rights) · [Bundled notices](backend/licenses/)
