<p align="center">
  <img src="flutter/assets/logos/Yalla5roga%20logo.png" alt="Yalla 5roga logo" width="156">
</p>

# Yalla 5roga

**Social outing planning in Egypt, with venue discovery, group voting, and Smart Meetup powered by road-network reachability.**

The Flutter app uses an Express API, Neon PostgreSQL with PostGIS, and a private Valhalla routing service.

[![Flutter](https://img.shields.io/badge/Flutter-3.47%2B-02569B)](https://docs.flutter.dev/)
[![Node.js](https://img.shields.io/badge/Node.js-24%2B-339933)](https://nodejs.org/en)
[![PostGIS](https://img.shields.io/badge/Database-PostgreSQL%20%2B%20PostGIS-4169E1)](backend/prisma/schema.prisma)
[![Valhalla](https://img.shields.io/badge/Valhalla-3.9.3-6E40C9)](backend/routing/compose.yml)

[Local setup](#requirements-and-installation) · [Command reference](#command-reference) · [Deployment](#infrastructure-and-deployment) · [Documentation](#additional-documentation)

## Contents

- [Project overview](#project-overview)
- [Project information](#project-information)
- [Technology stack](#technology-stack)
- [System architecture](#system-architecture)
- [Flutter application](#flutter-application)
- [Backend architecture](#backend-architecture)
- [Database architecture](#database-architecture)
- [Smart Meetup architecture](#smart-meetup-architecture)
- [Routing engine — Valhalla](#routing-engine--valhalla)
- [Place discovery and import pipeline](#place-discovery-and-import-pipeline)
- [External services and integrations](#external-services-and-integrations)
- [Project structure](#project-structure)
- [Requirements and installation](#requirements-and-installation)
- [Command reference](#command-reference)
- [Environment variables](#environment-variables)
- [Running the complete system](#running-the-complete-system)
- [Infrastructure and deployment](#infrastructure-and-deployment)
- [Security and privacy](#security-and-privacy)
- [Testing and quality assurance](#testing-and-quality-assurance)
- [Feature status](#feature-status)
- [Troubleshooting](#troubleshooting)
- [Additional documentation](#additional-documentation)
- [Contribution guide](#contribution-guide)
- [License and data attribution](#license-and-data-attribution)

## Project overview

Yalla 5roga helps friends, families, and social groups in Egypt coordinate outings and special events. Discover shows a map and a catalog of physical venues with filters, branch details, photos where available, and first-party ratings. Users can save places, create groups, invite friends by phone, draft plans, vote on venues, RSVP, verify arrival with foreground GPS, and coordinate in an outing chat. Special events can have an occasion and an optional group. Invitations, changes to a plan, mentions, and reminders can appear in the app inbox and as push notifications.

Smart Meetup recommends places that participants can reach over the road network. It builds travel-time contours from eligible starting points, intersects the contours in PostGIS, and measures trips to qualifying venues before ranking them. Groups can use an existing roster. Quick Meetup supports a planner and manually entered guests without requiring them to create accounts. [Product scenarios](docs/PRODUCT_SCENARIOS.md) · [Smart Meetup runbook](docs/development/SMART_MEETUP_SEARCH.md)

## Project information

| Property | Details |
| --- | --- |
| Project name | Yalla 5roga |
| Project type | Social outing planner and geospatial meetup recommender |
| Supported platforms | Android build and run workflow. iOS native project and Firebase configuration present, with native acceptance pending. |
| Supported languages | English and Arabic with RTL layout |
| Mobile framework | Flutter and Dart |
| Backend framework | Express 5 on Node.js with TypeScript |
| Database | PostgreSQL with PostGIS, hosted on Neon for the recorded Database V2 target |
| ORM | Prisma 6.19.1, with parameterized SQL for spatial queries and specialized persistence |
| Routing engine | Valhalla 3.9.3 with a road graph built from the Geofabrik Egypt OpenStreetMap extract |
| Map engine | MapLibre Native through `maplibre_gl`. OpenFreeMap vector tiles and glyphs by default. |
| Authentication | Firebase Authentication for identity, OTP and sessions. The API owns phone/password validation, bcrypt credentials and custom-token issuance. |
| Real-time communication | Socket.IO on the API host. REST owns resource writes and reconciliation. |
| Hosting infrastructure | Managed Neon database and Firebase services, with R2 storage integration. The API and Valhalla have container configurations for a private-network deployment. |
| Development status | Active development. The December 4, 2026 audit records all eight migrations applied on the configured Neon target. Native and hosted application acceptance remain release gates. |

[Database and application verification](docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md)

## Technology stack

| Technology | Category | Purpose | Used in | Documentation |
| --- | --- | --- | --- | --- |
| Flutter ≥3.47.0, Dart ≥3.13.3 <4 | Mobile | Native UI, Material 3, accessibility and manual localization | App and platform projects | [Flutter](https://docs.flutter.dev/) · [Dart](https://dart.dev/guides) |
| Provider, ChangeNotifier, GetX | State and navigation | Feature state, dependency exposure and imperative navigation | Flutter presentation and app shell | [Provider](https://pub.dev/packages/provider) · [GetX](https://pub.dev/packages/get) |
| dartz, Equatable | Domain utilities | Typed failures/results and value equality | Flutter domain and state | [dartz](https://pub.dev/packages/dartz) · [Equatable](https://pub.dev/packages/equatable) |
| Dio, connectivity_plus | Networking | Configured HTTP client, cancellation, request diagnostics and network state | Flutter data/core | [Dio](https://pub.dev/packages/dio) · [connectivity_plus](https://pub.dev/packages/connectivity_plus) |
| SharedPreferences, sqflite, cached_network_image, flutter_cache_manager | Local persistence | Preferences, scoped snapshots, map and catalog records, chat queue and cached images | Flutter core and feature data | [Preferences](https://pub.dev/packages/shared_preferences) · [SQLite](https://pub.dev/packages/sqflite) · [Image cache](https://pub.dev/packages/flutter_cache_manager) |
| MapLibre GL 0.27.x, geolocator, permission_handler | Maps and device location | Native vector maps, offline regions, GPS fixes and permission handling | Discover, location pickers, Smart Meetup and arrival | [MapLibre Flutter](https://pub.dev/packages/maplibre_gl) · [geolocator](https://pub.dev/packages/geolocator) |
| intl, Google Fonts, app_links, flutter_contacts, image_picker | Localization and native integrations | Locale formatting, fonts, deep-link routing, invitation contacts and image selection | Flutter UI and core services | [Flutter manifest](flutter/pubspec.yaml) · [Flutter platform integration](https://docs.flutter.dev/platform-integration) |
| OpenFreeMap, OpenMapTiles, OpenStreetMap | Basemap and geographic data | Vector basemap and attribution. OSM also supplies road and venue inputs. | Flutter maps, graph builder, catalog | [OpenFreeMap](https://openfreemap.org/quick_start/) · [OSM](https://www.openstreetmap.org/copyright) |
| Node.js ≥24, TypeScript, tsx, pnpm 12.6.0 | Runtime and tooling | ESM API, build, dependency locking and scripts | Backend and root scripts | [Node.js](https://nodejs.org/en) · [TypeScript](https://www.typescriptlang.org/docs/) · [pnpm](https://pnpm.io/) |
| Express 5, CORS, Zod, libphonenumber-js | HTTP and validation | REST endpoints, origin policy, request schemas and phone normalization | Backend routing and middleware | [Express](https://expressjs.com/) · [Zod](https://zod.dev/) |
| Prisma 6.19.1, pg, PostgreSQL, PostGIS, Neon | Persistence | ORM, migrations, notifications from PostgreSQL, indexed geometry and managed database | API, catalog and migration tooling | [Prisma](https://www.prisma.io/docs/orm) · [PostGIS](https://postgis.net/documentation/) · [Neon](https://neon.com/docs/introduction) |
| Firebase SDK and Admin SDK, bcrypt | Authentication | Phone OTP, custom sessions, token verification and password hashing | Flutter and API | [Firebase Auth](https://firebase.google.com/docs/auth) · [Admin SDK](https://firebase.google.com/docs/admin/setup) |
| Firebase Cloud Messaging, flutter_local_notifications | Notifications | Device token registration, delivery, foreground alerts and tap handling | Backend outbox and Flutter | [FCM](https://firebase.google.com/docs/cloud-messaging) · [Local notifications](https://pub.dev/packages/flutter_local_notifications) |
| Firebase Analytics, Crashlytics and Performance | Mobile observability | Instrumented events, crash reports and request timing, configurable in the app | Flutter | [Firebase](https://firebase.google.com/docs) |
| Socket.IO 4, socket_io_client | Realtime | Authenticated rooms, domain invalidation and outing chat events | API and Flutter | [Socket.IO](https://socket.io/docs/v4/) |
| Valhalla 3.9.3, Geofabrik | Routing | Build and serve the Egypt road graph, compute reachability, matrices and routes | Private routing sidecar | [Valhalla](https://valhalla.github.io/valhalla/) · [Egypt extract](https://download.geofabrik.de/africa/egypt.html) |
| Python, DuckDB, pyosmium, Shapely, Overture Maps | Catalog and GIS | Read GeoParquet and OSM PBF, check polygons and stage imports | Operator CLI and source adapters | [Catalog guide](docs/development/PLACE_CATALOG.md) · [Overture Maps](https://docs.overturemaps.org/getting-data/) |
| Cloudflare R2, AWS S3 SDK, Sharp | Media | S3-compatible signed storage, file validation and image processing | API storage adapters and curator import | [R2](https://developers.cloudflare.com/r2/) · [Sharp](https://sharp.pixelplumbing.com/) |
| Swagger UI, swagger-jsdoc, OpenAPI | API documentation | Development explorer, JSON spec and route coverage checks | Backend | [OpenAPI](https://spec.openapis.org/oas/latest.html) · [Project API contracts](docs/API_CONTRACTS.md) |
| Docker Engine and Compose | Infrastructure | Linux API image, private routing graph services, disposable DB and optional monitoring | Root Dockerfile, routing and monitoring | [Docker Compose](https://docs.docker.com/compose/) |
| Pino, Prometheus 3.5.0, Grafana 12.1.1, k6 | Observability and load | Structured logs, optional local metrics/dashboard and fixture load tests | API and local monitoring | [Observability](docs/development/OBSERVABILITY.md) |
| Node test runner, Flutter test and integration_test | Verification | Unit, API/DB, Socket.IO, widget and native scenarios | Backend and Flutter tests | [Testing](docs/development/TESTING.md) |
| Gradle, Android SDK, Xcode | Build | Android flavors/signing and iOS native target | Flutter platform projects | [Android setup](docs/development/FLUTTER_ANDROID_SETUP.md) · [iOS setup](https://docs.flutter.dev/platform-integration/ios/setup) |
| Pelias, WhatsApp Cloud API, Shorebird | Optional integrations | Opt-in geocoding and outbound messages. Shorebird has app configuration metadata. | API adapters and Flutter release config | [Service setup](docs/SERVICE_SETUP_GUIDE.md) |

See the pinned [backend manifest](backend/package.json), [backend lockfile](backend/pnpm-lock.yaml), [Flutter manifest](flutter/pubspec.yaml) and [Flutter lockfile](flutter/pubspec.lock) for dependency versions.

## System architecture

```mermaid
flowchart LR
    subgraph Mobile["Flutter on Android or iOS"]
        UI["Feature UI and providers"]
        Client["Dio and shared Socket.IO client"]
        Cache["Scoped SQLite, preferences, and offline tile packs"]
        UI --> Client
        UI <--> Cache
    end
    subgraph Host["Long-lived Node process"]
        API["Express REST and development OpenAPI"]
        RT["Authorized Socket.IO rooms"]
        Core["Controllers, use cases, services, repositories"]
        Jobs["Scheduled jobs and delivery outbox"]
        API --> Core
        RT --> Core
        Core --> RT
        Jobs --> Core
    end
    Client -->|"HTTPS and Firebase ID token"| API
    Client <-->|"WebSocket or polling"| RT
    Client <-->|"Sign-in and OTP"| Auth["Firebase Authentication"]
    UI -->|"Vector tiles and glyphs"| Map["OpenFreeMap"]
    UI --> Telemetry["Firebase mobile telemetry"]
    API -->|"Verify identity"| Auth
    RT -->|"Verify session and room access"| Auth
    Core <-->|"Prisma and SQL"| DB[("Neon PostgreSQL and PostGIS")]
    DB -->|"Catalog change notification"| Core
    Core -->|"Private routing requests"| Valhalla["Valhalla sidecar and OSM tiles"]
    Core -->|"Optional geocoding"| Geocode["Pelias"]
    Core <-->|"Presign and authorize media"| R2["Cloudflare R2"]
    Client <-->|"Authorized media transfer"| R2
    Jobs --> FCM["Firebase Cloud Messaging"]
    FCM --> UI
    Jobs -->|"Optional outbound templates"| WA["Meta WhatsApp"]
    Sources["Geofabrik, Overture and approved enrichment"] --> Import["Operator catalog CLI"]
    Import --> DB
    Import --> R2
    API -->|"Restricted metrics"| Obs["Prometheus and Grafana"]
```

| Component | Responsibility | Inputs | Outputs | Dependencies |
| --- | --- | --- | --- | --- |
| Flutter | Render, cache, and reconcile feature state | Gestures, GPS, REST responses, push and socket events | UI, validated feature requests and selected telemetry | Native plugins, API, Firebase, basemap |
| REST API | Validate input and enforce resource access | HTTP payloads and Firebase ID tokens | Versioned feature data, errors and media URLs | Firebase, services, Prisma |
| Realtime | Deliver committed changes and support reconnection | Authorized joins, transaction effects, client replay cursor | Room events or instructions to refresh REST | Socket.IO, resource membership, process memory |
| PostgreSQL/PostGIS | Durable app and catalog records, constraints, spatial filtering | Prisma transactions, parameterized SQL and approved imports | Rows, catalog versions, exact spatial matches | PostgreSQL, PostGIS |
| Valhalla | Estimate travel on the loaded graph | Coordinates, costing and contour/matrix parameters | Reachable polygons, route geometry and time/distance | Private HTTP, active Egypt graph |
| Jobs | Close voting, complete outings, deliver notifications, clean media and advance deletion | DB timestamps, queued work and leases | Committed state transitions and provider delivery | Database, Firebase, optional R2/Meta |
| Catalog CLI | Stage and validate source observations and publish eligible branches | Pinned extracts, approved geography, rights metadata | Preview reports, source provenance, catalog changes | Python adapters, PostGIS, optional image sources |

REST carries authoritative data. Socket.IO pushes bounded change events after commits. The client reconciles from REST when its replay window is unavailable. Public Flutter builds contain a backend origin and allowlisted client values. Database, routing and provider secrets stay server-side. [System architecture](docs/SYSTEM_ARCHITECTURE.md) · [System design](docs/SYSTEM_DESIGN.md)

## Flutter application

The entry point in [main.dart](flutter/lib/main.dart) initializes Firebase and shared services. Manual dependency injection in [AppDependencies](flutter/lib/core/di/app_dependencies.dart) supplies repositories and app-scoped providers. Features use presentation, domain, and data boundaries. Pages and widgets call Provider/ChangeNotifier, domain interfaces return typed results, and data sources use the shared Dio client. GetMaterialApp owns imperative navigation and the shell preserves Home, Groups, Outings, Discover, and Settings state.

Manual L10n, Inter and Cairo fonts, and Material 3 tokens support English, Arabic RTL, light and dark themes, responsive layouts, and reduced motion. Firebase manages the native session. The app persists an account-scoped profile snapshot, obtains fresh ID tokens from the SDK, and clears private state on sign-out or account change. The Dio interceptor can retry one eligible 401 after refreshing the active account token. Typed failures map to localized messages and actionable UI states.

MapLibre supplies the shared map renderer and automatically caches eligible resources requested by visible maps. The app starts its public SQLite catalog job during startup alongside session restoration. The same job resumes interrupted transfers and reports first-install progress in Discover and through supported native notifications. Device-only pins remain account-scoped. Location pickers retain explicit selection and confirmation. One authenticated Socket.IO connection and REST reconciliation support realtime updates. Persistent sends cover supported chat recovery. FCM handles account notifications. Analytics, Crashlytics, Performance and opt-in request diagnostics instrument the client. [Flutter architecture](docs/FLUTTER_ARCHITECTURE.md) · [Notifications](docs/NOTIFICATIONS.md)

| Module | Features | Responsibilities | Backend integration | Status |
| --- | --- | --- | --- | --- |
| `splash` and `shell` | Startup and five main destinations | Restore session, bootstrap dependencies and keep tab state | Firebase and user sync | Implemented |
| `auth` | Phone/password, signup OTP, recovery, restore and sign-out | Firebase session, profile and account-aware requests | Auth and users | Implemented |
| `home` | Dashboard, invitations and outing entry points | Compose current account, plan and group summaries | Invitations, groups and outings | Implemented |
| `groups` | Groups, membership, profile and owner settings | Group management and Smart Meetup entry | Groups, invites and media | Implemented |
| `invitations` and `invites` | Pending/history actions and sharing | Accept/decline and phone or WhatsApp share flows | Group and user invitations | Implemented |
| `outings` | Drafts, occasions, venue voting/revotes, RSVP, arrival, bookmarks | Manage the plan and display server-resolved voting state | Outings, catalog, users and media | Implemented |
| `chat` | Outing chat, read state, edits, tombstones and queued sends | Merge REST, Socket.IO and scoped local data | Outing chat and authorized socket room | Implemented |
| `discover` | Map/list, filters, branches, bookmarked venues and cached map resources | Automatically recover the public catalog and browse indexed places | Catalog, places, place brands and users | Implemented, device acceptance pending |
| `place_reviews` | Venue ratings, reviews and reporting | Review state and audience-aware display | Place reviews | Implemented |
| `saved_locations` | Owned saved places and origins | Manage starting-location records | Saved locations and users | Implemented |
| `starting_location` | Temporary origin and transport picks | Edit session/outing-specific input and disclose routing consent | Context starting-location API | Implemented |
| `location_privacy` and `transportation` | Consent, defaults and mode preferences | Separate authorized routing from location sharing | User privacy, group overrides and transport APIs | Implemented |
| `smart_meetup` | Group/Quick Meetup, filters, incremental search, contours and optional road replay | Manage requester search and preserve active map selection | Smart Meetup and routing APIs | Implemented |
| `route_preview` | Personal route and travel summary | Display authorized GeoJSON and unavailable states | Caller-only meetup or outing route | Implemented |
| `notifications` | Inbox, push, reads, preferences and deep links | Reconcile delivery and open authorized content | Notifications, FCM and Socket.IO | Implemented |
| `setting` | Profile, preferences, theme, locale and account controls | Apply settings and account lifecycle actions | Users, preferences and account deletion | Implemented |

Module status describes source implementation. The release audit separately tracks native and hosted verification. Widget, provider, persistence and native test entry points are in [Testing and quality assurance](#testing-and-quality-assurance).

## Backend architecture

[server.ts](backend/src/server.ts) validates deployment targets, checks the V2 database contract, attaches Socket.IO, and starts jobs. [app.ts](backend/src/app.ts) builds Express independently for contract tests. Routes delegate through auth and validation middleware to controllers. Use cases and services enforce business rules and use repositories/data sources to persist state through Prisma or scoped SQL. Error middleware returns API envelopes and logs sanitized context with Pino request and correlation IDs.

Production applies revocation-aware Firebase bearer verification, resource-level permissions, a trusted-proxy allowlist, CORS, global API rate limiting, and route-specific limits for sensitive or expensive operations. Jobs check active voting-round deadlines, complete outings, schedule and dispatch notifications, prune invalid FCM tokens, expire unconfirmed media, and advance account erasure. The separate catalog CLI owns scheduled bulk synchronization. Health probes expose coarse public state and restricted dependency details. [Backend architecture](docs/BACKEND_ARCHITECTURE.md) · [API contracts](docs/API_CONTRACTS.md)

| API module | Base route | Responsibility | Authentication | Swagger reference |
| --- | --- | --- | --- | --- |
| Auth | `/api/auth` | Phone/password, signup and OTP-backed recovery | Public entry points with validation and throttling | [Auth routes](backend/src/routes/auth/index.ts) |
| Users and preferences | `/api/users` | Profile, sync, saved data, transport, privacy and erasure | Firebase, with self/resource checks | [Users routes](backend/src/routes/users/index.ts) |
| Groups | `/api/groups` | Groups, membership, group invitations and owner operations | Firebase with member/owner checks | [Group routes](backend/src/routes/groups/index.ts) |
| User invitations | `/api/invitations` | Pending/history and invitation decisions | Firebase with invitee checks | [Invitation routes](backend/src/routes/invitations/index.ts) |
| Outings and chat | `/api/outings` | Drafts, lifecycle, votes, attendance, GPS arrival, saved outings and chat | Firebase with participant/creator checks | [Outing routes](backend/src/routes/outings/index.ts) |
| Smart Meetup | `/api/smart-meetups`, `/api/groups/:groupId/smart-meetup` | Group and standalone sessions, preferences, manual guests, requested origins, calculations and incremental discovery | Firebase with current membership, ownership or requester scope | [Meetup OpenAPI](backend/src/config/meetup-openapi.ts) |
| Contextual starting location | `/api/smart-meetups/:sessionId/my-starting-location`, `/api/outings/:outingId/my-starting-location` | Caller-only temporary origins, modes and separate consent | Firebase with context participation/owner checks | [Context routes](backend/src/routes/users/starting-location-override.routes.ts) |
| Routing | `/api/routing/capabilities` and caller routes under `/api/smart-meetups` and `/api/outings` | Available modes, personal estimates and route previews | Public capabilities. Firebase and routing consent for personal results. | [Routing routes](backend/src/routes/routing.routes.ts) |
| Place catalog, brands and reviews | `/api/places`, `/api/place-brands` | Viewport, nearby, search, catalog feed, branches, licenses, reviews and curator operations | Public catalog reads. Auth and relevant role for protected operations. | [Places OpenAPI](backend/src/config/places-openapi.ts) · [Review OpenAPI](backend/src/config/place-reviews-openapi.ts) |
| Notifications | `/api/notifications` plus location requests and reminder actions under session/outing routes | Inbox, reads, device token registration, preferences and reminders | Firebase with owner/recipient checks | [Notifications routes](backend/src/routes/notifications/index.ts) · [Travel notification OpenAPI](backend/src/config/location-travel-notification-openapi.ts) |
| Media | `/api/media` | Signed upload, confirmation and asset access | Firebase and resource/curator scope | [Media routes](backend/src/routes/media/index.ts) |
| Operations | `/health`, `/health/live`, `/health/ready`, `/health/dependencies`, `/metrics`, `/monitoring/mobile` | Health, protected metrics and optional authenticated mobile telemetry | Public coarse checks, separate bearer for private monitoring, Firebase for telemetry | [Health](backend/src/monitoring/health.ts) · [Telemetry](backend/src/monitoring/mobile.ts) |
| Realtime | `/socket.io` | User, group and outing subscriptions, replay and reconciliation | Firebase handshake and server-authorized rooms | [Socket.IO implementation](backend/src/realtime/socket-server.ts) |

In development, open `/api-docs/` for Swagger UI or `/api-docs/openapi.json` for the machine-readable contract. Inspect the current route registrations when a historical API note differs.

## Database architecture

Database V2 stores application records in PostgreSQL. The geographic hierarchy is **Country → Governorate → Area → Place**. Each place has one required verified area and one primary category. Vibes add multiple evidence-backed tags. A place can optionally reference a brand. Branches have separate place IDs, coordinates, hours, images and related user activity. A brand carries shared identity, aliases, sources and market links.

PostGIS stores administrative boundaries and the generated `places.location` point in SRID 4326. GiST indexes support bounding-box filtering and indexed proximity. Exact `ST_Covers` checks respect polygon holes and include boundaries. Migration SQL owns spatial features, triggers, views, partial unique indexes, and deferred and composite foreign keys beyond Prisma's model definitions. Examples include deferred owner membership, one active voting round, and votes scoped to the outing, participant and option in the selected round. RSVP, ballot choices, and GPS arrival have independent records. [Schema](backend/prisma/schema.prisma) · [Migrations](backend/prisma/migrations/) · [Database guide](docs/DATABASE_ARCHITECTURE.md)

```mermaid
erDiagram
    COUNTRIES ||--o{ GOVERNORATES : contains
    GOVERNORATES ||--o{ AREAS : contains
    AREAS ||--o{ PLACES : locates
    BRANDS o|--o{ PLACES : groups
    PLACE_CATEGORIES ||--o{ PLACES : classifies
    PLACES ||--o{ PLACE_SOURCES : records
    PLACES ||--o{ PLACE_IMAGES : displays
    MEDIA_ASSETS ||--o{ PLACE_IMAGES : supplies
    USERS ||--o{ GROUP_MEMBERS : joins
    GROUPS ||--o{ GROUP_MEMBERS : includes
    GROUPS ||--o{ GROUP_INVITATIONS : issues
    GROUPS o|--o{ OUTINGS : hosts
    USERS ||--o{ OUTINGS : creates
    PLACES o|--o{ OUTINGS : selected_for
    OUTINGS ||--o{ OUTING_PARTICIPANTS : invites
    OUTING_PARTICIPANTS ||--o| OUTING_ATTENDANCE : responds
    OUTING_PARTICIPANTS ||--o| OUTING_ARRIVALS : checks_in
    OUTINGS ||--o{ OUTING_VOTING_ROUNDS : opens
    OUTING_VOTING_ROUNDS ||--o{ OUTING_VOTING_ROUND_OPTIONS : admits
    OUTING_VOTE_OPTIONS ||--o{ OUTING_VOTING_ROUND_OPTIONS : enters
    OUTING_VOTING_ROUND_OPTIONS ||--o{ OUTING_VOTES : receives
    OUTING_PARTICIPANTS ||--o{ OUTING_VOTES : casts
    OUTING_PARTICIPANTS ||--o{ CHAT_MESSAGES : sends
    USERS ||--o{ NOTIFICATIONS : receives
    USERS ||--o{ SAVED_LOCATIONS : owns
    GROUPS o|--o{ MEETUP_SESSIONS : scopes
    OUTINGS o|--o{ MEETUP_SESSIONS : links
    MEETUP_SESSIONS ||--o{ MEETUP_PARTICIPANTS : includes
    MEETUP_SESSIONS ||--o{ MEETUP_CALCULATIONS : computes
    MEETUP_CALCULATIONS ||--o{ MEETUP_RECOMMENDATIONS : ranks
    PLACES ||--o{ MEETUP_RECOMMENDATIONS : recommends
    MEETUP_RECOMMENDATIONS ||--o{ MEETUP_TRAVEL_ESTIMATES : measures
    MEETUP_PARTICIPANTS ||--o{ MEETUP_TRAVEL_ESTIMATES : receives
    MEETUP_SESSIONS ||--o{ MEETUP_DISCOVERY_SEARCHES : scopes
    MEETUP_DISCOVERY_SEARCHES ||--o{ MEETUP_DISCOVERY_BATCHES : paginates
    MEETUP_DISCOVERY_BATCHES ||--o{ MEETUP_DISCOVERY_RESULTS : returns
```

<details>
<summary>All 94 application tables</summary>

| Table | Purpose | Key columns | Relationships |
| --- | --- | --- | --- |
| `users` | Account and bcrypt credential | `id`, `phone`, `status` | Optional country and profile media |
| `user_notification_preferences` | Delivery settings and WhatsApp consent | `user_id`, `lock_screen_preview` | User |
| `user_fcm_tokens` | Push registrations | `id`, `user_id`, `token`, `renderer_version` | User |
| `password_recoveries` | Expiring hashed recovery requests | `request_hash`, `user_id`, `expires_at` | User |
| `password_recovery_limits` | Recovery throttling | `key`, `attempts`, `expires_at` | Standalone |
| `countries` | Country, currency, timezone and geometry | `id`, `iso2`, `boundary` | Geography root |
| `governorates` | Administrative regions | `id`, `country_id`, `administrative_code`, `boundary` | Country |
| `areas` | Verified local subdivisions | `id`, `governorate_id`, `area_type`, `boundary` | Governorate |
| `governorate_aliases` | Localized governorate lookup | `governorate_id`, `locale`, `normalized_name` | Governorate |
| `area_aliases` | Localized area lookup | `area_id`, `locale`, `normalized_name` | Area |
| `governorate_sources` | Region boundary provenance | `provider`, `object_type`, `external_id`, `governorate_id` | Governorate |
| `area_sources` | Area boundary provenance | `provider`, `object_type`, `external_id`, `area_id` | Area |
| `category_groups` | Taxonomy group | `id`, `is_active` | Parent of place categories |
| `place_categories` | Primary venue type and map pin | `id`, `category_group_id`, `map_pin_asset_key` | Category group |
| `vibes` | Atmosphere taxonomy | `id`, `is_active` | Parent of place vibes |
| `place_vibes` | Venue tags with evidence | `place_id`, `vibe_id`, `source`, `evidence` | Place and vibe |
| `brands` | Shared identity across physical branches | `id`, `identity_key`, `verification_status` | Parent of places and brand records |
| `brand_aliases` | Brand search aliases | `brand_id`, `locale`, `normalized_name` | Brand |
| `brand_sources` | Brand identity evidence | `provider`, `object_type`, `external_id`, `brand_id` | Brand |
| `brand_markets` | Country availability | `brand_id`, `country_id` | Brand and country |
| `brand_category_defaults` | Default taxonomy for a brand | `brand_id`, `category_id` | Brand and category |
| `places` | Individual physical venue or branch | `id`, `area_id`, `brand_id`, `category_id`, `location`, `publication_status` | Area, category and optional brand |
| `data_sources` | Provider registry and terms | `id`, `default_license`, `attribution` | Parent of catalog source records |
| `place_sources` | Source observation and branch match | `source_id`, `object_type`, `external_id`, `place_id` | Data source and place |
| `place_import_candidates` | Staged source decisions | `id`, `run_id`, `source_id`, `status`, `reason` | Run, source and optional place/area |
| `place_sync_runs` | Source batch and coverage status | `id`, `source_id`, `country_id`, `source_release`, `status` | Data source and country |
| `place_sync_regions` | Per-governorate source coverage | `run_id`, `governorate_id`, `status` | Sync run and governorate |
| `place_sync_logs` | Import diagnostics | `id`, `run_id`, `code` | Sync run |
| `place_sync_locks` | Fenced synchronization lease | `lock_key`, `token`, `expires_at` | Standalone |
| `place_status_history` | Operational status changes | `id`, `place_id`, `run_id`, `new_status` | Place and optional sync run |
| `place_eligibility_policies` | Versioned country discovery rules | `country_id`, `version`, `rules`, `is_active` | Country |
| `place_suppressions` | Publication blocks | `id`, `country_id`, `policy_version`, `place_id`, `physical_fingerprint` | Country, policy and optional source/place |
| `place_eligibility_history` | Eligibility audit trail | `id`, `country_id`, `policy_version`, `place_id`, `new_status` | Country, policy and optional place |
| `media_assets` | Stored and external assets | `id`, `owner_user_id`, `bucket`, `object_key`, `external_url` | Optional owner. Referenced by product entities. |
| `media_provenance` | License and provider evidence | `id`, `media_asset_id`, `provider_asset_id`, `rights_status` | Media asset |
| `place_images` | Venue images and publication | `id`, `place_id`, `media_asset_id`, `identity_status`, `publication_status` | Place and media asset |
| `brand_assets` | Brand, market or locale artwork | `id`, `brand_id`, `country_id`, `media_asset_id` | Brand, optional country and media asset |
| `place_budgets` | Per-person spend ranges | `place_id`, `min_per_person`, `max_per_person`, `currency` | Place |
| `place_prices` | Individual priced items | `id`, `place_id`, `amount`, `currency` | Place |
| `place_opening_days` | Weekly opening status | `place_id`, `weekday`, `day_status` | Place |
| `place_opening_intervals` | Regular opening windows | `id`, `place_id`, `weekday`, `opens_at`, `closes_at` | Opening day |
| `place_opening_exceptions` | Date-specific hours status | `id`, `place_id`, `local_date`, `day_status` | Place |
| `place_exception_intervals` | Exception opening windows | `id`, `exception_id`, `opens_at`, `closes_at` | Opening exception |
| `place_reviews` | First-party reviews and moderation | `id`, `place_id`, `user_id`, `rating`, `moderation_status` | Place and user |
| `place_rating_statistics` | First-party rating counters | `place_id`, `rating_sum`, `rating_count` | Place |
| `place_external_ratings` | Source-attributed ratings | `place_id`, `source_id`, `average_rating`, `rating_scale` | Place and data source |
| `place_review_reports` | Review moderation reports | `id`, `review_id`, `reporter_id`, `status` | Review and user |
| `place_review_blocks` | Per-viewer author blocks | `viewer_id`, `author_id` | Both users |
| `groups` | Social group and ownership | `id`, `owner_id`, `profile_media_id` | Owner, deferred owner membership and optional media |
| `group_members` | Accepted membership | `group_id`, `user_id` | Group and user |
| `group_invitations` | Phone invitation and explicit outcome | `id`, `group_id`, `invited_phone`, `invitee_user_id`, `status`, `resolved_at` | Group, inviter and optional invitee |
| `outings` | Event lifecycle and selected venue | `id`, `group_id`, `created_by`, `selected_place_id`, `current_round_number`, `winning_option_id` | Creator, optional group, place/category, media, voting round and option |
| `outing_participants` | Roster and invitation state | `outing_id`, `user_id`, `status` | Outing, user and optional inviter |
| `outing_attendance` | RSVP | `outing_id`, `user_id`, `status` | Outing participant |
| `outing_arrivals` | GPS verification result | `outing_id`, `user_id`, `arrived_at`, `verification_distance`, `location_accuracy` | Outing participant |
| `saved_outings` | Outing bookmarks | `user_id`, `outing_id` | User and outing |
| `outing_vote_options` | Catalog or manual venue snapshots | `id`, `outing_id`, `place_id`, `sort_order` | Outing and optional place/category/media |
| `outing_voting_rounds` | Voting deadline and status | `outing_id`, `round_number`, `status`, `ends_at` | Outing |
| `outing_voting_round_options` | Options admitted to a round | `outing_id`, `round_number`, `option_id` | Round and outing option |
| `outing_votes` | Per-option ballots | `outing_id`, `round_number`, `option_id`, `user_id` | Outing participant and scoped round option |
| `outing_drafts` | Owner-scoped drafts | `id`, `user_id`, `group_id`, `title` | User and optional group |
| `outing_draft_guests` | Draft roster | `draft_id`, `user_id` | Draft and user |
| `outing_draft_places` | Draft venue choices | `id`, `draft_id`, `place_id`, `sort_order` | Draft and optional place/category |
| `saved_places` | Venue bookmarks and mode preference | `user_id`, `place_id`, `preferred_transport_mode` | User and place |
| `saved_locations` | Owned address and location choices | `id`, `user_id`, `place_id`, `latitude`, `longitude` | User and optional place |
| `default_starting_locations` | Default starting choice | `user_id`, `saved_location_id`, `saved_place_id` | User and owned saved record |
| `starting_location_overrides` | Scoped temporary origins and transport | `id`, `user_id`, `meetup_session_id`, `outing_id`, `expires_at` | User, session or outing and optional saved record |
| `user_location_privacy` | Routing consent and revision | `user_id`, `automatic_routing_usage`, `authorization_revision` | User |
| `group_location_privacy_overrides` | Per-group routing consent | `group_id`, `user_id`, `routing_usage_override` | Group membership |
| `meetup_sessions` | Group, outing-linked or standalone session | `id`, `group_id`, `outing_id`, `created_by_user_id`, `input_version` | Owner and optional group/outing |
| `meetup_participants` | Members and accountless guests | `id`, `meetup_session_id`, `user_id`, `participation_status`, `location_status` | Session and optional user |
| `meetup_location_requests` | Requests to provide a starting point | `id`, `participant_id`, `requested_by`, `expires_at` | Meetup participant and user |
| `meetup_preferences` | Search country, scoring and filters | `meetup_session_id`, `country_id`, `optimization_mode`, `minimum_rating` | Session and country |
| `meetup_preference_governorates` | Allowed governorates | `meetup_session_id`, `governorate_id` | Preferences and governorate |
| `meetup_preference_categories` | Category filters | `meetup_session_id`, `category_id` | Preferences and place category |
| `meetup_preference_budgets` | Budget filters | `meetup_session_id`, `budget_level` | Preferences |
| `meetup_calculations` | Versioned attempt and shared polygon | `id`, `meetup_session_id`, `input_version`, `attempt`, `shared_area` | Session |
| `meetup_calculation_participants` | Authorization revision and routing status | `calculation_id`, `participant_id`, `authorization_revision` | Calculation and participant |
| `meetup_calculation_candidates` | Candidate order and routing state | `calculation_id`, `place_id`, `candidate_order`, `routing_status` | Calculation and place |
| `meetup_recommendations` | Venue rank and group aggregates | `id`, `calculation_id`, `place_id`, `rank`, `fairness_score` | Calculation and place |
| `meetup_travel_estimates` | Private participant travel measurements | `recommendation_id`, `participant_id`, `duration_seconds`, `distance_meters` | Recommendation and participant |
| `meetup_discovery_searches` | Requester-scoped searches and cursor | `id`, `meetup_session_id`, `requester_id`, `request_key`, `configuration_snapshot` | Session and requester |
| `meetup_discovery_batches` | Batch progress, continuation and claim lease | `id`, `search_id`, `calculation_id`, `previous_batch_id`, `sequence`, `lease_expires_at` | Search, optional calculation and previous batch |
| `meetup_discovery_results` | Durable ordered search matches | `search_id`, `batch_id`, `place_id`, `recommendation_id`, `position` | Search, scoped batch, place and recommendation |
| `chat_messages` | Outing history and tombstones | `id`, `outing_id`, `sender_id`, `client_message_id`, `deleted_at` | Outing participant |
| `chat_reads` | Conversation read pointer | `outing_id`, `user_id`, `last_read_message_id` | Participant and optional message from the same outing |
| `notifications` | In-app inbox | `id`, `user_id`, `event_key`, `read_at` | Recipient and optional group/outing |
| `notification_events` | Idempotent delivery outbox | `id`, `event_key`, `channel`, `status`, `next_attempt_at` | Optional user, group, outing and invitation |
| `notification_delivery_logs` | Provider delivery records | `id`, `event_id`, `provider_message_id`, `status` | Outbox event |
| `departure_reminders` | Route-bound timed reminders | `id`, `outing_id`, `user_id`, `scheduled_send_at`, `travel_input_version` | Outing participant and optional outbox event |
| `account_deletions` | Erasure progress and retry | `account_key`, `status`, `retry_after` | Parent of deletion media queue |
| `account_deletion_media` | Deferred object cleanup | `account_key`, `bucket`, `object_key`, `purge_after` | Account deletion |
| `catalog_state` | Public catalog generation and revision | `catalog_key`, `generation_id`, `revision` | Logical generation link |
| `catalog_changes` | Ordered catalog change feed | `id`, `generation_id`, `revision`, `entity_type`, `entity_id`, `operation` | Logical generation and polymorphic entity ID |

</details>

SQL also defines `discoverable_places`, `current_meetup_calculations`, `current_meetup_recommendations`, and `place_review_ranking` views. Prisma owns the `_prisma_migrations` ledger and PostGIS maintains extension metadata.

The tracked history contains the immutable V2 baseline and seven forward migrations. New changes use reviewed forward SQL, rehearsed against disposable PostgreSQL/PostGIS. Production uses a direct, target-verified connection, a separate migration role, and checksum/drift checks before and after release. Use encrypted provider backups or access-controlled PostgreSQL dumps, and test recovery against a separate target. The baseline-only validation tools describe earlier release evidence. [V2 verification](docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md) · [Deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md) · [Deletion policies](docs/database-v2/deletion-policies.md)

## Smart Meetup architecture

A group member starts a group session, optionally linked to an outing. Quick Meetup is owner-scoped and allows accountless manual guests. A temporary context choice takes precedence over an authorized saved default. Transport resolves from the context override, selected saved record, or user default. Readiness and permission to route from an exact point are separate. The backend checks current participation and explicit private-routing authorization before using an origin.

The **shared reachable region is dynamic geometry**. PostGIS intersects the network contours and can retain disjoint components and holes. The result may cross several areas or governorates. Administrative filters constrain eligible venues separately. Egypt is the default country and governorate selections are optional. The API also accepts area filters. The Flutter filter UI exposes governorates and other supported preferences.

| Step | Component | Input | Processing | Output |
| --- | --- | --- | --- | --- |
| 1. Start or resume | Flutter and authenticated API | Group/outing or Quick Meetup, request key | Verify session access, load roster and establish requester search | Session, readiness and search state |
| 2. Resolve origins | Context resolver and privacy services | Saved places/locations, temporary inputs, mode, consent and participant state | Select authorized exact points, record revisions, identify exclusions | Eligible points and statuses, with partial readiness when inputs are missing |
| 3. Expand reachability | Backend and Valhalla | Eligible points, costing and contour schedule | Request one contour per participant per round. Defaults are 15, 25, 40, 60 and 90 minutes. | Polygon or MultiPolygon per routed participant |
| 4. Find candidate branches | Spatial repository and PostGIS | Contours, active catalog and search filters | Intersect/validate polygons and match exact venue points. Filter by country, optional governorates/areas, category, budget, rating and optionally opening availability. | Bounded eligible candidates, or expansion at the next threshold |
| 5. Measure trips | Matrix adapter and Valhalla | Origins grouped by costing and batches of candidate venues | Fetch time and distance on graph. Require valid measurements for every routed participant in a ranked venue. | Time in seconds and distance in meters per qualifying participant and venue |
| 6. Rank and publish | Backend ranking and discovery repositories | Matrix data, optimization mode and optional preferences | Rank, recheck authorization, catalog, version and lease, then commit versioned results | Ordered physical branches, safe state and private estimates |
| 7. Continue or recover | Flutter, API and Socket.IO | Latest batch, cursor or reconnect | Poll or refresh after safe invalidation. Continue without repeating published places, cancel or restart when needed. | Appends or recovers venue pins and cards, capped at 10 per batch and 50 per search by default |
| 8. Explore or select | Flutter MapLibre and route preview | Selected recommendation and caller’s authorization | Render permitted road edges or contour fallback. Fetch the selected personal route separately. | Private travel details and an eligible physical venue for the outing or vote |

Ranking uses average and maximum time and distance. Fairness increases as travel times converge, using `1 − (maximum − minimum) / maximum` with full fairness when all times are zero. The default strategy balances those measures. The other strategies favor total time, distance or fairness. Optional Bayesian rating and budget utilities can each contribute 16% of the match score, then maximum time and stable place ID break ties. The search expands the contour thresholds when overlap or qualifying results are insufficient. It stops at configured limits and reports explicit empty, partial or unavailable states. A straight-line estimate never substitutes for an unreachable road trip. [Network search](backend/src/services/meetups/meetup-network-search.service.ts) · [Ranking](backend/src/services/meetups/meetup-candidate-ranking.service.ts)

The requester sees only their own estimates and route. A group requester can receive their permitted contour or graph replay. Shared geometry and aggregate metrics are restricted to the standalone owner or a group requester who is the sole routed input. Realtime events carry safe state, and request recovery revalidates access. Prior results can persist across batches, subject to current venue eligibility, calculation state and consent. Outing venue selection and voting use existing outing rules after a user chooses a recommendation.

```mermaid
sequenceDiagram
    participant F as Flutter
    participant A as Express API
    participant D as PostgreSQL and PostGIS
    participant V as Private Valhalla
    F->>A: Start or recover requester search
    A->>D: Verify roster, consent, scope and versions
    A-->>F: Search and batch state
    loop Bounded contour thresholds
        A->>V: Calculate consented participant isochrones
        V-->>A: Reachable polygons or unavailable status
        A->>D: Intersect polygons and select covered branches
        D-->>A: Eligible and bounded candidates
        opt Candidates found
            A->>V: Measure mode-grouped time and distance matrices
            V-->>A: Reachable and unavailable pairs
        end
    end
    A->>D: Recheck versions and commit ranked results
    A-->>F: Safe Socket.IO state notification
    F->>A: Read results, expansion, or continue
    A-->>F: Authorized venues and permitted map layers
    opt Selected venue and caller consent
        F->>A: Request personal route
        A->>V: Route for the requesting participant
        V-->>A: Travel summary and shape
        A-->>F: Private route preview
    end
```

[Smart Meetup API](backend/src/config/meetup-openapi.ts) · [Search limits and privacy](docs/development/SMART_MEETUP_SEARCH.md) · [Routing and graph operations](docs/development/VALHALLA_ROUTING.md)

## Routing engine — Valhalla

Valhalla builds a hierarchical routing graph and tiles from the full Egypt Geofabrik OSM PBF, plus administrative and time-zone data. Connected routes can cross governorate boundaries. Coverage depends on the input extract, graph connectivity and profile. The pinned graph uses static road data. The tile build has no GTFS, live traffic or elevation feed. Compose mounts the active graph read-only for serving, with a separate operator service to build, smoke-check, activate and roll back releases. [Graph builder](backend/scripts/valhalla-graph.py) · [Valhalla runbook](docs/development/VALHALLA_ROUTING.md)

Valhalla dynamically costs edges and turns at request time. Upstream route computation includes unidirectional A* for applicable time-dependent or trivial paths and bidirectional A* for applicable standard paths. Valhalla chooses the path algorithm internally. The backend owns search thresholds, overlap, catalog eligibility, fairness, ordering, versioning and privacy. [Valhalla routing internals](https://valhalla.github.io/valhalla/route_overview/) · [Dynamic costing](https://valhalla.github.io/valhalla/sif/dynamic-costing/)

| Routing capability | Algorithm or API | Purpose | Used by | Status |
| --- | --- | --- | --- | --- |
| Engine capabilities | `GET /status`, verbose `POST /status` | Check graph version, timestamp and usable data | Backend adapter and Docker health | Implemented |
| Isochrones | `POST /isochrone` | Generate per-origin travel-time polygons | Smart Meetup network search | Implemented |
| Time-distance matrix | `POST /sources_to_targets` | Measure valid pairs for ranking and estimates | Smart Meetup and personal estimates | Implemented |
| Personal route | `POST /route` with dynamic costing | Calculate time, distance and route shape, decoded to GeoJSON by the API | Meetup and confirmed outing route preview | Implemented |
| Road replay | `POST /expansion` on optional sidecar | Return bounded graph edges for authorized visualization | Flutter Smart Meetup map | Implemented |
| Metro | `multimodal` on eligible personal previews | Store mode preference. A preview requires verified transit tiles and a metro segment. | Preferences and personal preview | Not Configured for the Egypt road graph. Metro matrices are unsupported. |

Road modes map `CAR` → `auto`, `WALKING` → `pedestrian`, `BICYCLE` → `bicycle`, `MOTORCYCLE` → `motorcycle`, `MOTOR_SCOOTER` → `motor_scooter`, and `TAXI` → `taxi`. Taxi estimates cover in-vehicle travel. The backend bounds timeouts, concurrency, matrix pairs, payload size, retries and scoped cache reuse. Missing matrix cells remain unavailable. Failed road replay can fall back to authorized contours. When routing is disabled or unavailable, the rest of the API can still serve unrelated features.

## Place discovery and import pipeline

Discover uses an indexed local copy of the Database V2 public catalog for the map, multilingual search and grouped filters. A configured CDN distributes checksummed snapshots and deltas. The client can resume a partial archive with a validated byte-range request. Indexed rows and their revision become visible in one transaction. The version and change endpoints keep installed copies current. Bounded Places API reads cover incomplete installations and on-demand details. Public discovery selects eligible physical branches. [Discover architecture and verification](docs/development/DISCOVER_LOCAL_CATALOG.md)

The guarded development API serves the verified revision 8699 manifest from Cloudflare's R2 Public Development URL. An isolated Neon rehearsal verified scheduled publication after direct SQL changes. Production distribution and incremental activation on the Galaxy A56 still require acceptance. [Catalog infrastructure and device evidence](docs/audit/CATALOG_INFRASTRUCTURE_AND_PHYSICAL_DEVICE_ACCEPTANCE.md)

The MapLibre map fills Discover behind the search filters, floating navigation and horizontal place cards. Map Layers and Point Map North share a vertical pill below the filters, aligned with the current-location button. Short windows keep both map actions in one menu. The layout supports English and Arabic, light and dark themes, and reduced motion. [Discover design](DESIGN.md)

| Data source | Data provided | Import method | License or terms | Update strategy | Status |
| --- | --- | --- | --- | --- | --- |
| Geofabrik Egypt / OpenStreetMap | OSM venue features and administrative inputs. Separate PBF builds the routing graph. | Python/pyosmium over the extract | ODbL 1.0 and OSM attribution | Pinned snapshots, validated artifacts and incremental or full sync | Implemented |
| Overture Maps Places | Contributed venue names, categories, locations and source observations | STAC selection and DuckDB over GeoParquet | Contributor-specific. Preserve CDLA-Permissive 2.0, Apache/NOTICE, CC0 or other approved evidence per record. | Pin release and reprocess reviewed coverage | Implemented |
| Overpass | Targeted OSM details | Bounded exact-ID queries during optional enrichment | ODbL 1.0 and instance terms | Enrich selected rows with request limits | Implemented, opt-in |
| Wikidata | Linked venue/brand evidence and photo leads | Bounded lookups | CC0 for structured data | Recheck linked entities during enrichment | Implemented, opt-in |
| Wikimedia Commons | Venue/branch photos | Verify original and source page, identity, rights, dimensions and hash | Per file. Approved public-domain, CC0, CC BY or CC BY-SA evidence. | Reverify sources and withdraw on confirmed rights/source changes | Implemented, opt-in |
| Openverse | Candidate image landing pages | Optional name/address discovery, then authoritative Commons verification | Rights verified at original source | Bounded lookup on enrichment runs | Implemented, opt-in |
| Manual curator | Approved venue records and image assets with provenance | Curator routes and approved image importer | Source-specific authorization and attribution | Review-based publication | Implemented |

The Python adapters produce source artifacts and manifests. The sync CLI verifies release identity, region coverage, coordinate system, counts, checksums, and rights before applying reviewed observations. Boundary classification uses exact coordinates and verified polygons. Ambiguous geography or branches are withheld for review. Existing provider IDs take priority when identifying observations. Distance, normalized name/category, and branch-specific address or contact are supporting evidence. Venue UUIDs and manually managed fields survive source refreshes.

```mermaid
flowchart LR
    Sources["Pinned OSM and Overture inputs"] --> Artifacts["Source rows, coverage and manifest"]
    Artifacts --> Verify["Rights, hashes and region validation"]
    Verify --> Classify["PostGIS boundary and category checks"]
    Classify --> Match["Physical branch matching and eligibility"]
    Match -->|"Ambiguous"| Review["Operator review queue"]
    Match -->|"Eligible and approved"| Publish["Catalog write and revision feed"]
    Photos["Approved image evidence"] --> Publish
    Publish --> Revision["Commit-ordered public catalog revision"]
    Revision --> Export["Scheduled publisher"]
    Export --> R2["Verified R2 manifest, snapshots and deltas"]
    R2 --> Discover["Discover SQLite search, filters and map"]
    Revision --> Compact["Bounded compact API reconciliation"]
    Compact --> Discover
    Publish --> Meetup["Smart Meetup candidate query"]
```

Active country policies control publication, including exclusion of private or inaccessible venues and primary categories such as bars, pubs, nightclubs, alcohol shops, gambling and adult entertainment. An absent source observation alone does not withdraw a place. Image enrichment preserves author/license information, detects duplicate content, checks original-source rights and falls back to category artwork if necessary. PostGIS location indexes support both Discover and meetup candidate queries. Egypt-wide acquisition and dry-run evidence covers all 27 governorates. Publication depends on verified areas. Live scheduler execution, nationwide publication and native delivery have separate acceptance gates. [Catalog operations](docs/development/PLACE_CATALOG.md) · [Nationwide verification](docs/audit/NATIONWIDE_PLACE_SYNC_VERIFICATION.md) · [Data notices](backend/licenses/)

## External services and integrations

| Service | Purpose | Integrated with | Configuration | Deployment status |
| --- | --- | --- | --- | --- |
| Neon | Hosted application database | Prisma, SQL, catalog listener | Direct/runtime URLs, TLS and expected target | V2 migration rollout recorded |
| Firebase Authentication | Phone proof and native Firebase sessions | Flutter native SDK and backend Admin/custom-token exchange | Matched registrations, signer fingerprints, Auth settings, Admin principal | Integrated. Hosted/native session acceptance remains a release gate. |
| Firebase Cloud Messaging and APNs | Device push | Notification outbox and native clients | Admin send, device registrations, separate Apple/APNs setup for iOS delivery | Integrated. Live delivery acceptance pending. |
| Firebase Analytics, Crashlytics and Performance | Mobile telemetry | Flutter observability adapters | Matched Firebase app and `FIREBASE_TELEMETRY_ENABLED` | Integrated and configurable |
| Cloudflare R2 | Private media and optional public catalog images | S3 adapter, signed PUT/GET and import | Private bucket, scoped credentials, optional separate public bucket/CDN | Implemented with local mock. Hosted readiness and delivery depend on configuration. |
| MapLibre, OpenFreeMap and OpenMapTiles | Vector maps, styles, glyphs and offline regions | Flutter map views | Default public tile provider or approved `MAP_*` endpoints | Client integration present. Native acceptance pending. |
| Valhalla and Geofabrik | Road graph, reachability and journeys | Private API sidecar and tile builder | Pinned image, private origin, active graph volume | Local operation recorded. Hosted sidecar acceptance pending. |
| Geofabrik, Overture, Overpass, Wikidata, Commons and Openverse | Catalog and image inputs | Operator CLI and source adapters | Source rights, exact coverage, bounded request budgets | Configurable, with per-source evidence above |
| Pelias | Autocomplete/reverse geocoding | Backend place routes and location picker flows | Authorized HTTPS provider and attribution | Optional and disabled without configuration. Catalog search and manual map pin are available. |
| WhatsApp share and Meta Cloud API | Invite links and optional outbound templates | Mobile share flow and notification outbox | Share links use app setup. Hosted delivery needs a consented recipient, provider credentials and approved template. | Share flow implemented. Automated hosted delivery unverified. |
| Prometheus, Grafana and k6 | Local metrics, dashboards and fixture workloads | Health, monitoring endpoint and test tooling | Separate monitoring token, password and isolated fixtures | Optional local stack. Hosted monitoring provider not established. |
| GitHub, GHCR and Shorebird | Source/PR workflow, pinned Valhalla image, optional app patch metadata | Repository and builds | Repository access, image pull, separate Shorebird setup if used | GitHub and image configuration present. Shorebird release pipeline unverified. |

The app also uses native links, contacts, GPS and local notifications. Calendar and WhatsApp share links open the user's app. Private media goes through R2, while Firebase handles identity, push and optional telemetry. [Service setup](docs/SERVICE_SETUP_GUIDE.md)

## Project structure

```text
.
├── .github/                   Issue and pull request templates
├── AGENTS.md                  Canonical repository and agent instructions
├── CONTRIBUTING.md            Development and review workflow
├── DESIGN.md                  Existing visual system
├── SECURITY.md                Private security reporting and credential handling
├── .env.example               Blank profile template
├── Dockerfile                 Linux API image
├── package.json               Root development and build wrappers
├── backend/
│   ├── src/
│   │   ├── server.ts          API, Socket.IO and worker startup
│   │   ├── app.ts             Express application and development Swagger
│   │   ├── routes/            Public and private HTTP registration
│   │   ├── controllers/       HTTP adapters by domain
│   │   ├── usecases/          Application operations and authorization
│   │   ├── services/          Routing, ranking, import and provider behavior
│   │   ├── repositories/      Domain persistence
│   │   ├── datasources/       Prisma and SQL data access
│   │   ├── validators/        Input contracts
│   │   ├── middleware/        Auth, validation, throttling and errors
│   │   ├── config/            Runtime setup and OpenAPI specifications
│   │   ├── realtime/         Socket authentication, rooms and recovery
│   │   ├── jobs/             Lifecycle, inbox, media and account workers
│   │   ├── monitoring/       Health, logging, metrics and route checks
│   │   ├── cli/              Operator catalog sync entry point
│   │   ├── types/            Shared backend contract types
│   │   └── utils/            Shared backend helpers
│   ├── prisma/               Schema and immutable migration history
│   ├── routing/              Valhalla graph and device loopback Compose config
│   ├── monitoring/           Dashboards, load tests and plain PostgreSQL test Compose config
│   ├── scripts/              Operational checks, importer and graph tools
│   ├── tests/                Node, API, routing and PostgreSQL fixtures
│   └── licenses/             Third-party data notices
├── flutter/
│   ├── lib/
│   │   ├── core/             Shared infrastructure, DI, maps, caching and UI
│   │   ├── features/         Presentation, domain and data by feature
│   │   ├── app.dart          Providers, localization, theme and navigation
│   │   └── main.dart         Native bootstrap
│   ├── android/              Gradle flavors and Android application
│   ├── ios/                  Native Runner and Xcode project
│   ├── linux/, macos/, web/, windows/   Platform scaffolds
│   ├── assets/               Branding, covers, category pins and map assets
│   ├── test/                 Unit, widget, provider and persistence checks
│   ├── integration_test/     Native test entry points
│   └── tool/                 Map artwork, style and client-fixture tools
├── database/                 V2 seed, grants, catalog and recovery tooling
├── scripts/                  Profiles, builds, diagnostics and migration status
└── docs/
    ├── development/          Developer and operator runbooks
    ├── database-v2/          Schema reference, preservation and rollout evidence
    └── audit/                Dated verification and release evidence
```

| Directory | Responsibility | Important files |
| --- | --- | --- |
| [Backend](backend/) | API, tools and lockfile | [Manifest](backend/package.json) · [Startup](backend/src/server.ts) · [Routes](backend/src/routes/index.ts) |
| [Prisma](backend/prisma/) | Canonical persistence contract | [Schema](backend/prisma/schema.prisma) · [Migrations](backend/prisma/migrations/) |
| [Routing](backend/routing/) and [monitoring](backend/monitoring/) | Graph, metrics and local infrastructure | [Routing Compose](backend/routing/compose.yml) · [Test DB](backend/monitoring/compose.test.yml) |
| [Flutter](flutter/) | Native client project | [Manifest](flutter/pubspec.yaml) · [App entry](flutter/lib/main.dart) · [Features](flutter/lib/features/) |
| [Database](database/) | Reference seed, runtime grants and guarded utility SQL | [Seed](database/03_seed_reference_data.sql) · [Runtime grants](database/v2-runtime-grants.sql) |
| [Root scripts](scripts/) | Profile-aware tooling | [Android wrapper](scripts/flutter-android.mjs) · [Migration status](scripts/database-status.mjs) |
| [Documentation](docs/README.md) | Product rules, architecture, runbooks and dated evidence | [Product scenarios](docs/PRODUCT_SCENARIOS.md) · [Source map](docs/PROJECT_STRUCTURE.md) |

## Requirements and installation

| Requirement | Required version or scope | Purpose | Installation reference |
| --- | --- | --- | --- |
| Git | Git with repository access | Clone and review changes | [Git downloads](https://git-scm.com/downloads) |
| Node.js | 24 or newer | API runtime and operator wrappers | [Node.js downloads](https://nodejs.org/en/download) |
| pnpm | 12.6.0 pinned | Backend lockfile and scripts. Install with `npm install --global pnpm@12.6.0` if needed. | [pnpm installation](https://pnpm.io/installation) |
| Flutter and Dart | Flutter ≥3.47.0 with Dart ≥3.13.3 <4.0.0 | Native app and tests | [Flutter installation](https://docs.flutter.dev/install) |
| PostgreSQL and PostGIS | V2 migrations require PostGIS. Recorded native rehearsal uses PostgreSQL 18.7. | Application and spatial queries | [PostgreSQL downloads](https://www.postgresql.org/download/) · [PostGIS installation](https://postgis.net/documentation/getting_started/) |
| Firebase project | Isolated development project and native app registrations | Phone proof, session exchange and optional push/telemetry | [Firebase setup](docs/SERVICE_SETUP_GUIDE.md) |
| Android SDK, JDK and Gradle | Compile SDK 37, target SDK 36, checked-in Gradle 9.3.1 wrapper. JDK 21 documented for local tooling. | Physical Android development and APK builds | [Android setup](docs/development/FLUTTER_ANDROID_SETUP.md) |
| macOS/Xcode | iOS deployment target 15.0 in Xcode. Use Xcode compatible with the selected Flutter SDK. | iOS build and simulator with matching Firebase and signing setup | [Flutter iOS setup](https://docs.flutter.dev/platform-integration/ios/setup) |
| Docker Engine and Compose | Engine ≥28 and Compose with `up --wait` for the sidecar | Optional routing, local monitoring, test DB and API image | [Docker Engine](https://docs.docker.com/engine/install/) · [Routing setup](docs/development/VALHALLA_ROUTING.md) |
| Python and pinned packages | Optional for bulk imports. Use [the requirements file](backend/scripts/places-requirements.txt). | OSM/Overture inputs, boundaries and artifacts | [Catalog setup](docs/development/PLACE_CATALOG.md) |
| PostgreSQL clients, k6 | PostgreSQL utilities compatible with target. k6 optional. | Database administration, fixture benchmarks and load tests | [Deployment](docs/development/PRODUCTION_DEPLOYMENT.md) · [Observability](docs/development/OBSERVABILITY.md) |

1. Clone the repository with an authorized GitHub account. Install the backend lockfile and Flutter packages.

   ```sh
   git clone https://github.com/MohamedMSalah/yalla5roga.git
   cd yalla5roga
   pnpm --dir backend install --frozen-lockfile
   cd flutter
   flutter --version
   flutter pub get
   cd ..
   ```

2. Provision a fresh isolated development PostgreSQL database with PostGIS available. Prepare a separate disposable loopback database for tests. Copy [the blank template](.env.example) to an ignored root `.env.device` if needed. Set its development database URLs, Firebase Admin and server Auth settings, client Firebase options and device-reachable API origin. Register the matching native app and signer in Firebase. [Environment setup](docs/development/ENVIRONMENT_CONFIGURATION.md) · [Service setup](docs/SERVICE_SETUP_GUIDE.md)
3. Verify the isolated database and role. Export `DATABASE_URL` and `DIRECT_URL` for that database in the shell used by Prisma. Apply the tracked chain from `backend/`. For workflows requiring geography and taxonomy, review the reference seed and apply it from the root using an explicitly configured, isolated PostgreSQL service.

   ```sh
   cd backend
   pnpm exec prisma validate
   pnpm exec prisma migrate deploy
   cd ..
   psql --dbname=service=yalla_device -X -v ON_ERROR_STOP=1 -f database/03_seed_reference_data.sql
   ```

4. To test real travel, prepare and start Valhalla in its separate device Compose project and set the private routing origin in the backend profile. A fresh database can run the app with reference data. Discover and Smart Meetup need eligible venue rows for meaningful results. Use a reviewed fixture or operator catalog procedure for those rows. [Routing setup](docs/development/VALHALLA_ROUTING.md) · [Place catalog](docs/development/PLACE_CATALOG.md)
5. Start the API, check readiness, and run the client from a second terminal.

   ```sh
   pnpm dev:device
   ```

   ```sh
   curl -f http://127.0.0.1:3000/health/ready
   flutter devices
   pnpm run:android:device DEVICE_ID
   ```

Here and in the command tables, replace named placeholders such as `DEVICE_ID`, `CHANGE_NAME` and `RELEASE_ID` before running a command. [Local setup](docs/development/RUN_LOCAL_AND_PRODUCTION.md)

## Command reference

Commands use the repository root unless the table names another directory. The installation steps include schema and seed writes for a fresh development database. Production migrations, catalog publication, restores and service changes require the approved target and operation.

### Repository and backend

| Command | Working directory | Description | Environment | Prerequisites |
| --- | --- | --- | --- | --- |
| `git clone https://github.com/MohamedMSalah/yalla5roga.git` | Parent directory | Clone the monorepo | Developer | GitHub access |
| `pnpm --dir backend install --frozen-lockfile` | Root | Install pinned backend packages and generate Prisma Client via postinstall | Developer or CI | Node and pinned pnpm |
| `pnpm update` | `backend/` | Update dependencies within declared ranges and review lockfile changes | Dependency maintenance | pnpm and reviewed update scope |
| `flutter pub upgrade` | `flutter/` | Update Dart packages within constraints | Dependency maintenance | Compatible Flutter SDK |
| `pnpm dev:device` | Root or `backend/` | Watch and start the Express API | Isolated device/development | Device profile and V2 database |
| `pnpm build` | `backend/` | Generate Prisma Client and compile TypeScript | Build | Installed lockfile |
| `pnpm start:production` | Root or `backend/` | Run compiled API with the production launcher and jobs | Staging or production | Build, V2 contract, service settings and release approval |
| `pnpm typecheck` | `backend/` | Run TypeScript without emitting files | Developer or CI | Installed packages and generated client |
| `pnpm test` / `pnpm test:contract` | `backend/` | Run full or focused Node tests | Test | Disposable `yalla_test*` DB for DB-backed assertions |
| `pnpm audit:routes` | `backend/` | Compare route registration, Swagger and known consumers | Developer or test | Installed backend packages |
| `pnpm audit --prod` | `backend/` | Check runtime dependencies against registry advisories | Release | Registry access |
| `curl -f http://127.0.0.1:3000/health/ready` | Any | Check readiness. Use `/health/live` for liveness or `/health` for DB compatibility. | Running API | Reachable listener |
| `curl -f http://127.0.0.1:3000/api-docs/openapi.json` | Any | Get JSON spec. Browse `/api-docs/` for Swagger UI. | Development/test | Reachable API |

The backend manifest has no lint script. Type checking and route auditing have their own documented commands.

### Flutter

The standard Flutter CLI commands that read `CLIENT_DEFINES_JSON` require the path to an ignored JSON file containing only allowlisted mobile settings. Use the same Firebase project, native files and API origin as the selected flavor. The checked-in wrapper builds or runs with a temporary allowlisted file.

| Command | Working directory | Description | Environment | Prerequisites |
| --- | --- | --- | --- | --- |
| `flutter pub get` | `flutter/` | Install locked packages | Developer or CI | Compatible Flutter/Dart |
| `flutter devices` | Any | List available devices | Local | Native device/toolchain setup |
| `pnpm run:android:device DEVICE_ID` | Root | Run the debug `device` flavor on the specified physical Android device | Isolated development | Authorized USB or wireless ADB, matching native Firebase config and reachable API |
| `flutter run -d DEVICE_ID --flavor device --dart-define-from-file=CLIENT_DEFINES_JSON` | `flutter/` | Run on the verified physical Android device | Local/on device | Compatible SDK, client-only values and platform registration |
| `./scripts/optimize-dev-memory.ps1 -DryRun` | Root | Inspect Windows JVM memory and eligible idle Gradle daemons | Local | [Gradle memory runbook](docs/development/FLUTTER_ANDROID_SETUP.md#windows-gradle-memory) |
| `flutter analyze` | `flutter/` | Run Dart analysis and Flutter lints | Developer or CI | Dependencies |
| `flutter test` / `flutter test integration_test` | `flutter/` | Run host test suite or native integration tests | Test | Dependencies, compatible device for native tests |
| `dart run flutter_launcher_icons` | `flutter/` | Regenerate configured Android/iOS launcher assets | Asset maintenance | Review generated changes |
| `flutter build apk --debug --flavor device --dart-define-from-file=CLIENT_DEFINES_JSON` | `flutter/` | Build a debug APK | Device | Android tooling and development client settings |
| `pnpm build:apk:device` / `pnpm build:apk:production` | Root | Build signed release APKs split by ABI | Device or production | Profile and native Firebase setup. Production requires public HTTPS and validated release signing. |
| `flutter build apk --release --flavor device --dart-define-from-file=CLIENT_DEFINES_JSON` | `flutter/` | Build one release APK with the device flavor | Device | Android tooling and debug signer |
| `flutter build appbundle --release --flavor production --dart-define-from-file=CLIENT_DEFINES_JSON` | `flutter/` | Build Android App Bundle using existing production flavor | Production | Public HTTPS, release keystore, matching Firebase config and approved release |
| `flutter build ios --simulator --dart-define-from-file=CLIENT_DEFINES_JSON` | `flutter/` | Build native iOS simulator target via Flutter CLI | iOS development | macOS, Xcode and matching Firebase app. Native acceptance pending. |
| `flutter build ipa --release --dart-define-from-file=CLIENT_DEFINES_JSON` | `flutter/` | Build archive/IPA via Flutter CLI | iOS release | macOS/Xcode, Apple signing and provisioning. Native acceptance pending. |
| `flutter clean` | `flutter/` | Remove generated Flutter build and package artifacts | Local cleanup | Re-run `flutter pub get` afterward |

Localization is maintained in Dart and `flutter.generate` is disabled. The repo includes desktop/web scaffolds. The current Firebase bootstrap is configured for Android and iOS. [Android setup](docs/development/FLUTTER_ANDROID_SETUP.md) · [Flutter configuration](scripts/flutter-config.mjs)

### Database

| Command | Working directory | Description | Environment | Prerequisites |
| --- | --- | --- | --- | --- |
| `pnpm exec prisma validate` | `backend/` | Validate tracked Prisma schema | Development | Database URL env values for schema validation |
| `pnpm prisma:generate` | `backend/` | Generate Prisma Client | Development/build | Installed Prisma tooling |
| `pnpm exec prisma migrate status` | `backend/` | Inspect migration state | Selected target | Explicit environment and reachable DB |
| `node scripts/database-status.mjs device` / `node scripts/database-status.mjs production` | Root | Compare tracked and applied migration history and checksums. Inspect reported pending entries. | Device or hosted | Matching profile. Hosted mode uses the built deployment guard. |
| `pnpm exec prisma studio` | `backend/` | Open local Prisma Studio | Isolated development | Explicit development credentials. Studio supports writes. |
| `psql --dbname=service=yalla_device -X -c 'SELECT 1'` | Any | Confirm the selected connection responds | Development | PostgreSQL client with private service configuration |
| `pg_dump --dbname=service=yalla_backup --format=custom --file=backup.dump` | Secure backup directory | Create scoped custom-format logical backup | Approved backup target | Direct TLS service, backup role and secure destination |
| `pg_restore --list backup.dump` | Secure backup directory | Inspect contents of a custom-format dump | Recovery verification | PostgreSQL utilities and authorized backup |

### Place import and synchronization

| Command | Working directory | Description | Environment | Prerequisites |
| --- | --- | --- | --- | --- |
| `python -m venv .places-data/venv` | `backend/` | Prepare isolated Python environment | Operator | Python |
| `python -m pip install -r scripts/places-requirements.txt` | `backend/` | Install pinned source dependencies | Operator | Activated virtual environment |
| `python scripts/places_sources.py --boundaries-only --governorate=cairo` | `backend/` | Acquire boundary evidence for review | Operator | Python dependencies and approved local/network inputs |
| `python scripts/places_sources.py --source=osm --all-governorates` | `backend/` | Prepare OSM source artifacts nationwide | Operator | Python dependencies, source access and capacity |
| `pnpm run places:sync --help` / `pnpm run places:sync --list-sources` / `pnpm run places:sync --list-governorates` | `backend/` | Inspect CLI options and selections | Operator | pnpm |
| `pnpm run places:sync --status --source=overture` | `backend/` | Read source sync status | Selected V2 target | Verified operator target |
| `pnpm run places:sync --governorates=cairo,giza --sources=osm,overture --dry-run` | `backend/` | Preview geography, classification, duplicate decisions and eligibility | Isolated development | V2 target, approved coverage and source artifacts |
| `pnpm run places:sync --source=all --enrich=overpass,wikidata --photos --dry-run` | `backend/` | Preview enrichment and photo candidates | Isolated development | Source access, Python and verified origin/rights |
| `node --import tsx scripts/places-geography-review.ts --bundle=.places-data/geography-review.json` | `backend/` | Preview the reviewed boundary bundle | Isolated development | Review bundle and target configured in process |

Dry runs can write local artifacts and reports. Classification and duplicate evidence come from the importer and review tools. See [catalog operations](docs/development/PLACE_CATALOG.md) for accepted manifest and target formats.

### Routing, Docker and monitoring

Run routing commands with the same Compose project and overlays for a given graph volume. For host-run local development, add `-p yalla5roga-routing-device -f backend/routing/compose.device.yml` after the base filename and before the subcommand.

| Command | Working directory | Description | Environment | Prerequisites |
| --- | --- | --- | --- | --- |
| `docker compose -f backend/routing/compose.yml config --quiet` | Root | Validate sidecar configuration | Local or hosted | Docker with Compose |
| `docker compose -f backend/routing/compose.yml pull valhalla` | Root | Pull pinned engine image | Local or hosted | GHCR access |
| `docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph build RELEASE_ID` | Root | Build and smoke-check a new tileset without switching the active graph | Routing operator | Unique release ID, network and disk capacity |
| `docker compose -f backend/routing/compose.yml up -d --wait --wait-timeout 100 valhalla` | Root | Start sidecar from active graph | Routing host | Activated graph and Compose |
| `docker compose -f backend/routing/compose.yml exec -T valhalla python3 /opt/yalla/valhalla-graph.py smoke` | Root | Exercise graph health and query smoke checks | Routing host | Running sidecar |
| `curl -f http://127.0.0.1:8002/status` | Docker host | Check local sidecar graph/version | Development | Device loopback overlay |
| `docker compose -f backend/routing/compose.yml logs --tail 100 valhalla` | Root | Inspect recent routing logs | Routing host | Compose project and service |
| `docker build -t yalla5roga-api .` | Root | Build the checked-in Linux API image | Release build | Docker, dependencies and base image access |
| `docker compose -f monitoring/compose.test.yml up -d` | `backend/` | Start the plain loopback PostgreSQL 17 fixture | Test | Docker. V2 suites require a separate PostGIS-capable test target. |
| `pnpm monitoring:device` | Root | Start optional Prometheus and Grafana | Development | Local profile, monitoring token and Grafana password |

### Explicit write, destructive or availability-changing operations

Review the target, required approvals and recovery path in the linked runbooks before proceeding.

| Command | Working directory | Description | Environment | Prerequisites |
| --- | --- | --- | --- | --- |
| `pnpm prisma:migrate --name CHANGE_NAME` | `backend/` | Create and apply a development migration. Prisma can prompt to reset a drifted DB. | **Schema write** · isolated development | Device profile and disposable migration/shadow DB |
| `pnpm exec prisma migrate deploy` / `pnpm db:deploy` | `backend/` | Apply reviewed pending migrations with explicit DB env or hosted wrapper, respectively | **Schema write** · selected target | Direct URL, approved migration, fresh backup and verified target |
| `psql --dbname=service=yalla_device -X -v ON_ERROR_STOP=1 -f database/03_seed_reference_data.sql` | Root | Apply reference data | **Data write** · fresh isolated database | V2 schema and privately configured service |
| `pg_restore --dbname=service=yalla_restore --exit-on-error backup.dump` | Secure backup directory | Restore into separately verified empty target | **Data write** · isolated recovery | Private service configuration, compatible PostgreSQL, roles/extensions |
| `pnpm run places:sync --governorates=cairo,giza --sources=osm,overture` | `backend/` | Publish accepted observations | **Data write** · catalog operations | Reviewed dry run, rights, pinned artifacts and exact V2 target |
| `pnpm run places:sync --schedule --governorates=cairo,giza,alexandria --source=all --interval-seconds=86400` | `backend/` | Start separate periodic import worker | **Recurring writes** · catalog host | Explicit scheduler enablement and all source/target requirements |
| `pnpm project device tsx scripts/import-catalog-image.ts CURATOR_UID AUTHORIZED_HTTPS_URL` | Root | Stage approved image in configured storage | **Media write** · isolated device | Curator allowlist, authorized image host and R2 |
| `docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph activate RELEASE_ID` | Root | Switch active graph pointer after build and smoke checks | **Routing cutover** | Verified candidate and rollback graph |
| `docker compose -f backend/routing/compose.yml up -d --force-recreate --wait --wait-timeout 100 valhalla` | Root | Recreate router against active graph | **Service restart** · maintenance window | Active graph. Include both workers when running optional exploration. |
| `docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph rollback` | Root | Select previous graph before controlled restart | **Routing cutover** | Verified previous release |
| `docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph prune RELEASE_ID` | Root | Permanently remove a retired graph release | **Destructive** · routing maintenance | Explicitly identified unused release and required backups |

[Database release](docs/development/PRODUCTION_DEPLOYMENT.md) · [Valhalla operations](docs/development/VALHALLA_ROUTING.md) · [Catalog operations](docs/development/PLACE_CATALOG.md)

## Environment variables

The root [template](.env.example) lists profile settings. Keep populated profiles, service accounts, credentials, release keystores and database dumps in private storage. The Android wrapper passes only a client allowlist. Hosted startup accepts injected environment first, with `.env.production` as local fallback. The table groups settings by responsibility. See the [environment reference](docs/development/ENVIRONMENT_CONFIGURATION.md) for detailed bounds and all optional tuning.

| Variable | Component | Purpose | Required | Default or safe example |
| --- | --- | --- | --- | --- |
| `APP_ENV`, `API_BASE_URL` | Flutter/build | Client profile and bare API origin | Client builds | `development` / `production`, for example `http://192.168.1.20:3000` or `https://api.example.org` |
| `FIREBASE_PROJECT_ID`, `FIREBASE_ANDROID_API_KEY`, `FIREBASE_ANDROID_APP_ID` | Flutter/Auth | Match Android registration | Android wrapper | Firebase development app values |
| `FIREBASE_IOS_API_KEY`, `FIREBASE_IOS_APP_ID`, `FIREBASE_IOS_BUNDLE_ID`, `FIREBASE_IOS_CLIENT_ID`, `FIREBASE_WEB_CLIENT_ID` | Flutter | Shared native/OAuth options | Android wrapper; platform-specific values for direct builds | Matching Firebase project registration |
| `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_STORAGE_BUCKET` | Flutter | Firebase options metadata | Android wrapper | Sender/project values from matching registration |
| `API_CONNECT_TIMEOUT_MS`, `API_RECEIVE_TIMEOUT_MS`, `APP_DOWNLOAD_URL` | Flutter | HTTP timeouts and invite destination | Optional | 15000 ms each, app landing-page default |
| `API_DIAGNOSTICS`, `API_DIAGNOSTICS_LOG`, `API_DUPLICATE_WINDOW_MS`, `API_TELEMETRY_SAMPLE`, `FIREBASE_TELEMETRY_ENABLED` | Flutter | Diagnostics, bounded telemetry and Firebase collection | Optional | Request diagnostics opt-in; Firebase telemetry defaults on |
| `MAP_VECTOR_TILEJSON_URL`, `MAP_GLYPHS_URL`, `MAP_ATTRIBUTION`, `MAP_ATTRIBUTION_URL`, `MAP_LIGHT_STYLE_URL`, `MAP_DARK_STYLE_URL`, `MAP_RUNTIME_CACHE_MIB` | Flutter | Basemap, labeling, attribution and native cache size | Optional | OpenFreeMap style and a 50 MiB ambient cache |
| `IMAGE_UPLOAD_MAX_EDGE`, `IMAGE_UPLOAD_TARGET_BYTES`, `IMAGE_UPLOAD_QUALITY`, `PLACE_RECOMMENDATIONS_TTL_SECONDS` | Flutter/API | Client image sizing and recommendation caching | Optional | 1600 px, 358400 bytes and quality 80 for upload |
| `HOST`, `PORT`, `NODE_ENV`, `YALLA_ENVIRONMENT`, `DEPLOYMENT_ENV` | Backend | Listener, launcher profile and hosted environment | Hosted needs deployment environment | `0.0.0.0`, `3000`, launcher-selected runtime, `staging` or `production` |
| `DATABASE_URL`, `DIRECT_URL` | Backend/Prisma | Runtime DB and explicit migration endpoint | Runtime DB required. Set direct URL for Prisma migration commands. | Private database service references |
| `EXPECTED_DATABASE_HOST`, `EXPECTED_DATABASE_NAME`, `EXPECTED_FIREBASE_PROJECT_ID`, `EXPECTED_R2_ACCOUNT_ID`, `EXPECTED_R2_PRIVATE_BUCKET`, `EXPECTED_R2_PUBLIC_BUCKET` | Hosted startup | Independently assert intended service targets | Hosted, public bucket only if used | Approved identifiers in private profile |
| `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`, `FIREBASE_API_KEY` | Backend/Auth | Firebase Admin and server token exchange | Authenticated development and hosted | Private credential injection |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET_NAME`, `R2_ENDPOINT`, `R2_JURISDICTION` | Backend/media | Private S3-compatible storage | Private credentials for hosted, endpoint/region overrides optional | Default Cloudflare account endpoint; local mock when unconfigured |
| `R2_PUBLIC_BUCKET_NAME`, `R2_PUBLIC_BASE_URL`, `PLACE_IMAGE_SOURCE_HOSTS`, `PLACES_CURATOR_UIDS`, `PLACE_REVIEW_MODERATOR_UIDS` | Backend/catalog | Separate public origin, approved importer hosts and operator roles | Optional | Disabled or empty until configured |
| `PLACES_CATALOG_SNAPSHOTS_ENABLED` | Backend/catalog | Advertise a verified public catalog manifest and published revision | Set after publishing the first manifest | Disabled |
| `CATALOG_AUTO_PUBLISH_ENABLED`, `CATALOG_PUBLISH_INTERVAL_MS` | Backend/catalog | Automatically publish committed catalog changes on the approved backend | Independent of weekly imports | Disabled, 300000 ms |
| `DISCOVER_CATALOG_CHECK_MINUTES` | Flutter/catalog | Check for published catalog updates while the app is active | Optional | 15 minutes |
| `MEDIA_MOCK_BASE_URL`, `MEDIA_MAX_UPLOAD_BYTES`, `MEDIA_ALLOWED_MIME_TYPES`, `MEDIA_UPLOAD_URL_TTL_SECONDS`, `MEDIA_SIGNED_URL_TTL_SECONDS`, `MEDIA_CLEANUP_INTERVAL_MS` | Backend/media | Upload limits, signed capabilities and cleanup | Optional | Up to 10 MiB, 900 s upload and 300 s signing |
| `CORS_ORIGINS`, `TRUST_PROXY` | Backend/ingress | Allowed browser origins and authorized forwarded identity | CORS required in production. Trust proxy as appropriate for ingress. | `https://app.example.org`; no trusted proxies by default |
| `OUTING_ARRIVAL_MAX_ACCURACY_METERS`, `OUTING_ARRIVAL_RADIUS_METERS`, `OUTING_ARRIVAL_WINDOW_MINUTES` | Backend/arrival | Server-side GPS accuracy, venue distance and arrival time bounds | Optional | Server defaults |
| `NOTIFICATION_WORKER_INTERVAL_MS`, `NOTIFICATION_WORKER_BATCH_SIZE`, `NOTIFICATION_MAX_ATTEMPTS` | Backend/notifications | Worker cadence, batch and retries | Optional | 5000 ms, 20, 5 |
| `LOCATION_REQUEST_COOLDOWN_MINUTES`, `LOCATION_REQUEST_DAILY_LIMIT` | Backend/Meetup | Bound starting-location requests | Optional | 360 minutes and 5 per rolling day |
| `WHATSAPP_PROVIDER`, `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID`, `WHATSAPP_API_VERSION`, `WHATSAPP_INVITE_TEMPLATE`, `WHATSAPP_INVITE_TEMPLATE_LANG`, `WHATSAPP_SPECIAL_EVENT_TEMPLATE`, `INVITE_DEEP_LINK_BASE`, `FLUTTER_APP_SCHEME` | Backend/invitations | Optional outbound messaging, template and link configuration | Optional. Credentials required for Meta. | Unset provider for share links. Use a dedicated supported Meta version when enabled |
| `GEOCODING_PROVIDER`, `GEOCODING_BASE_URL`, `GEOCODING_ATTRIBUTION`, `GEOCODING_API_KEY`, `GEOCODING_CACHE_SECONDS`, `GEOCODING_REQUESTS_PER_MINUTE` | Backend/maps | Optional Pelias and rate/cache settings | Optional | Unset provider, 0 s cache |
| `VALHALLA_ENABLED`, `VALHALLA_BASE_URL`, `VALHALLA_TIMEOUT_MS`, `VALHALLA_ISOCHRONE_TIMEOUT_MS`, `VALHALLA_MAX_CONCURRENT_REQUESTS` | Backend/routing | Enable and bound private routing calls | URL required when enabled | Disabled; 4000 ms, at least 12000 ms for contours, 4 concurrent |
| `ROUTING_CACHE_TTL_SECONDS`, `ROUTING_MATRIX_BATCH_SIZE`, `ROUTING_EXPANSION_ENABLED`, `ROUTING_EXPANSION_BASE_URL`, `ROUTING_EXPANSION_MAX_EDGES`, `ROUTING_EXPANSION_MAX_PAYLOAD_BYTES` | Backend/routing | Matrix, cache and separate exploration limits | Optional | 60 s, 100 pairs, exploration off |
| `SMART_MEETUP_BATCH_SIZE`, `SMART_MEETUP_MAX_RESULTS`, `SMART_MEETUP_CONTOURS_MINUTES`, `SMART_MEETUP_MAX_ROUTED_CANDIDATES`, `SMART_MEETUP_MATRIX_CANDIDATE_BATCH`, `SMART_MEETUP_MAX_ROUTING_PARTICIPANTS`, `SMART_MEETUP_MAX_CONCURRENT_SEARCHES`, `SMART_MEETUP_SEARCH_DEADLINE_MS` | Backend/Meetup | Bound search rounds, concurrency and persistence | Optional | 10, 50, 15/25/40/60/90 min, 180, 40, 30, 8, 65000 ms |
| `PLACES_EXPECTED_TARGET`, `PLACES_ENVIRONMENT`, `PLACES_PYTHON`, `PLACES_BATCH_SIZE`, `PLACES_MIN_CONFIDENCE`, `PLACES_DUPLICATE_DISTANCE_METERS`, `PLACES_SYNC_QUIET`, `PLACE_RATING_PRIOR_WEIGHT` | Catalog/Contributors | Profile, target identity, interpreter, duplicate and ranking policy | Expected target for operator runs outside test | `device` profile, 200 batch size, 0.7 confidence, 60 m duplicate distance, 20 rating prior weight |
| `PLACES_SCHEDULER_ENABLED`, `PLACES_SYNC_INTERVAL_SECONDS`, `PLACES_ENRICHMENT_REQUEST_LIMIT`, `PLACES_OPENVERSE_DISCOVERY`, `OSM_OVERPASS_URL`, `OSM_OVERPASS_URLS`, `OSM_REQUEST_INTERVAL_MS` | Catalog sources | Opt in to scheduling and bound enrichment | Optional | Scheduler and Openverse off; 86400 s, 120 enrichment requests |
| `OBSERVABILITY_ENABLED`, `MONITORING_TOKEN`, `GRAFANA_ADMIN_PASSWORD`, `OBS_MOBILE_TELEMETRY`, `OBS_LOG_FORMAT`, `LOG_LEVEL`, `OBS_HTTP_LOG_SAMPLE`, `OBS_DUPLICATE_WINDOW_MS`, `OBS_HEALTH_TTL_MS`, `OBS_DB_WARN_MS`, `OBS_DB_CRITICAL_MS`, `OBS_ENDPOINT_THRESHOLDS` | Backend/monitoring | Logs, diagnostics, metrics protection and thresholds | Token required for protected metrics, Grafana password for local stack | Observability on. Private bearer ≥24 characters. Mobile sink off |
| `YALLA_TEST_DATABASE_URL`, `YALLA_TEST_VALHALLA_URL`, `OBS_ISOLATED_LOAD_TEST`, `RUN_FLUTTER_V2_SMOKE` | Test harness | Disposable DB, optional live router and test-only gates | Conditional | Loopback `yalla_test*` and local routing sidecar |
| `SHARED_PRODUCTION_SERVICES` | Development guard | Legacy opt-in to shared services | Leave blank for isolated work | Unset |

Keep Android signing in ignored `flutter/android/key.properties` and keep the keystore private. Native registration files and Dart options must identify the same app. The [Android guide](docs/development/FLUTTER_ANDROID_SETUP.md) covers per-flavor Firebase registration and signing.

## Running the complete system

| Scenario | Startup sequence | API connection |
| --- | --- | --- |
| Local API development | Prepare a fresh migrated/seeded V2 DB and device profile. Start any needed routing or monitoring sidecars. Run `pnpm dev:device` and check readiness before testing Swagger. | The API uses the selected database directly and its own server-side provider configuration. |
| Physical Android phone | Use isolated services and the same LAN, confirm the workstation API is reachable, enable USB debugging, run `flutter devices`, then `pnpm run:android:device DEVICE_ID`. For manual install, choose the device Release APK for the phone ABI. | Device flavor uses `http://WORKSTATION_LAN_IP:3000`. Allow only the intended LAN access. |
| iOS simulator/device | On macOS, select the configured Runner target, install the matching Firebase plist and set client-only defines. Use the platform build/run commands above. | Use a simulator-accessible or phone-accessible origin consistent with native transport policy. Verify native signing, permissions, links and push separately. |
| Production application | Verify database/artifact targets and restore readiness. After approved migrations, start the private router if enabled, then the single API process behind HTTPS ingress. Complete staging gates before creating signed public mobile artifacts. | Flutter calls the public bare HTTPS API origin using REST and Socket.IO. Only the backend reaches the application database and Valhalla. |

Flutter also calls Firebase for native sessions and push/telemetry, loads map tiles and glyphs from the configured basemap, and resolves media through authorized URLs or public catalog delivery. [Local runbook](docs/development/RUN_LOCAL_AND_PRODUCTION.md) · [Deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md)

## Infrastructure and deployment

| Component | Hosting provider | Deployment method | Environment | Status |
| --- | --- | --- | --- | --- |
| Application database | Neon PostgreSQL/PostGIS | Reviewed Prisma SQL with direct migration connection, private runtime role and target checks | Hosted V2 | December 4 rollout records eight matching migrations and no pending migrations |
| Express API and Socket.IO | Linux VPS or equivalent long-lived container host | Root Dockerfile or compiled Node process, one replica and graceful shutdown | Local/dev. VPS architecture documented for staging/production. | Public HTTPS origin and hosted app rollout pending in the release audit |
| Valhalla | Self-hosted Docker sidecar | Private bridge, persistent graph volume, versioned build/activation, optional separate replay worker | Local/device and proposed private production network | Local graph verification recorded. Hosted acceptance pending. |
| User media | Cloudflare R2 | Private bucket and signed URLs, development mock fallback | Development and configured hosted profiles | Adapter implemented. Hosted media acceptance pending. |
| Public catalog imagery | Separate configured R2 public bucket or approved source | Isolated bucket/CDN and verified rights | Optional hosted | Target and delivery require verification |
| Identity, push and telemetry | Firebase | Native app registrations and backend Admin credentials | Profile-specific | Integration implemented. Native and hosted acceptance tracked. |
| Ingress | Selected HTTPS reverse proxy / host ingress | TLS, WebSocket upgrades, polling, forwarded-header replacement and restricted direct access | Staging/production | Deployment runbook defines topology and checks |
| Observability | Local Pino, Prometheus and Grafana | Structured stdout, monitoring bearer and Compose dashboards | Local; hosted metrics deployment per operator | Configured locally. No committed hosted monitoring pipeline. |
| CI/CD | GitHub repository workflow and release runbooks | Focused commits/PRs, explicit builds and approvals | Repository/release | No GitHub Actions workflow is tracked. Release automation is unverified. |

A VPS deployment places the API and routing workers on a private network, exposes the API only through HTTPS ingress, and keeps PostGIS on managed Neon. One long-lived Node process serves REST, Socket.IO and worker loops. Process-local replay and limiters require an architecture decision before scale-out. Use separate development/staging identities, buckets and DB roles. Keep encrypted backups, rehearse restores, retain the previous Valhalla graph, and review service readiness and job health before promoting a release. [Deployment runbook](docs/development/PRODUCTION_DEPLOYMENT.md) · [Observability](docs/development/OBSERVABILITY.md) · [Release gates](docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md)

## Security and privacy

| Area | Current mechanism |
| --- | --- |
| Authentication | Firebase identity proof and sessions, bcrypt for server-managed application passwords, and time-limited recovery proof. Hosted REST verifies revocation and active account state. |
| Authorization | Server derives UID from verified identity. Membership, creator/owner scope, explicit invitation outcomes and separate curator/moderator allowlists gate resource actions. Sockets authenticate and authorize room subscriptions. |
| Token and cache handling | Firebase native SDK owns session persistence. App caches are account-scoped, legacy token keys are purged and sensitive media capabilities are short-lived. |
| Request protection | Zod validation, bounded bodies/routing payloads, shared and route-specific limits, CORS, ingress address trust, safe errors and sanitized logs. |
| Database and backups | Direct TLS target checks, least-privilege role split, scoped composite constraints and transactional writes. Keep dumps encrypted and verify isolated restore. |
| Location privacy | Separate permanent saved settings from temporary session/outing overrides. Exact coordinates require contextual routing consent. Public or shared responses expose permitted summaries only. GPS arrival stores verification information without retaining the submitted fix as coordinates. |
| Media | Confirm uploaded size and type, keep private objects behind authorization, and separate public catalog imagery and provenance. |
| Account deletion | Accept self-erasure, revoke access, scrub identity and private data, retain necessary scrubbed relational history, and retry provider/object cleanup durably. |
| Secret management | Use ignored profiles or host secret injection, separately scoped service credentials and allowlisted mobile build defines. |

[Authentication and authorization](docs/AUTHENTICATION_AND_AUTHORIZATION.md) · [Database deletion policies](docs/database-v2/deletion-policies.md) · [Security reporting](SECURITY.md)

## Testing and quality assurance

| Test category | Tool | Scope | Execution command |
| --- | --- | --- | --- |
| Backend static | TypeScript, Prisma validation | Types, generated client and schema | `pnpm typecheck` and `pnpm exec prisma validate` from `backend/` |
| Backend unit/API | Node test runner + tsx, served OpenAPI | Use cases, route validation, errors, auth seams, media and contract checks | `pnpm test` or `pnpm test:contract` from `backend/` |
| Database/PostGIS | Guarded loopback fixture | V2 migrations, constraints, filters, privacy and catalog cases | Set `YALLA_TEST_DATABASE_URL` then `pnpm test` from `backend/` |
| Routing | Valhalla contract tests and optional live graph | Mode mapping, matrices, contours, retry, availability and route previews | In `backend/`, `pnpm exec tsx --test --import ./tests/support/isolated-database.ts tests/routing-swagger.test.ts tests/valhalla.test.ts tests/meetup-network-live.test.ts` |
| Realtime | Socket.IO client and Node test runner | Commit ordering, access control, group/chat updates and reconnect | `pnpm test` from `backend/` includes realtime and meetup socket suites |
| Flutter host | Flutter analyzer and test runner | Widget, provider, repository, cache, routing layers and chat queue | `flutter analyze` and `flutter test` from `flutter/` |
| Flutter ↔ API/PostgreSQL | Node fixture and real Flutter HTTP adapters | Social workflows with synthetic Firebase verification | Set `RUN_FLUTTER_V2_SMOKE=1` and dedicated test DB, then in `backend/` use `pnpm exec tsx --test --import ./tests/support/isolated-database.ts tests/flutter-social-v2-smoke.test.ts` |
| Flutter native | integration_test and manual staging checks | Android/iOS permissions, Firebase, routes, MapLibre, FCM, accessibility and offline behavior | `flutter test integration_test` from `flutter/` with a compatible device and fixture configuration |
| Catalog adapters | Python unittest and Node/PostGIS | PBF/GeoParquet, boundary artifact, dry-run and import quality | In `backend/`, `python -m unittest discover -s tests -p 'test_places_sources.py'` plus isolated `pnpm test` |
| Performance | Built-in benchmarks and k6 | HTTP, DB and isolated API workloads | `pnpm benchmark:http`, `pnpm benchmark:database`, `pnpm load:local` from `backend/`. See fixture guards and prerequisites. |
| Security | Node contract tests and controlled staging | Authorization boundaries, input, deletion, storage and deployment configuration | `pnpm test:contract` from `backend/` and [staging checks](docs/development/PRODUCTION_DEPLOYMENT.md) |

The default test harness strips ambient provider credentials and skips database-dependent assertions when no eligible local fixture is present. Use a separate `yalla_test_v2_catalog` database for the catalog/curation suite. A private `YALLA_TEST_VALHALLA_URL` enables real routing cases. Review fixture compatibility before benchmarks or load tests. Current device and provider acceptance is recorded separately from unit, synthetic-identity, and isolated integration evidence. [Testing](docs/development/TESTING.md) · [Observability](docs/development/OBSERVABILITY.md)

## Feature status

**Implemented** means present in the current source. **Partially Implemented** identifies an incomplete layer or integration. **Planned** refers to documented follow-up work. **Not Configured** means no applicable implementation/configuration for that layer or target. Release acceptance is tracked separately.

| Feature | Flutter | Backend | Database | Integration status |
| --- | --- | --- | --- | --- |
| Phone/password, OTP signup/recovery and Firebase sessions | Implemented | Implemented | Implemented | Implemented. Native/hosted acceptance pending. |
| Account/profile settings and erasure | Implemented | Implemented | Implemented | Implemented. Hosted cleanup acceptance pending. |
| English/Arabic RTL, themes and responsive navigation | Implemented | Not Configured | Not Configured | Implemented |
| Groups, invitations, membership and share links | Implemented | Implemented | Implemented | Implemented |
| Outings, special events, drafts and bookmarks | Implemented | Implemented | Implemented | Implemented |
| Venue voting, deadlines, tie resolution and revoting | Implemented | Implemented | Implemented | Implemented |
| RSVP and verified foreground GPS arrival | Implemented | Implemented | Implemented | Implemented |
| Outing chat, read state and supported offline send recovery | Implemented | Implemented | Implemented | Implemented |
| Discover, place brands/branches, catalog delta and reviews | Implemented | Implemented | Implemented | Implemented |
| Automatic native map caching and scoped snapshots | Implemented | Not Configured | Not Configured | Cache coverage depends on previously loaded map resources. Native checks pending. |
| Group and standalone Smart Meetup with incremental batches | Implemented | Implemented | Implemented | Implemented. Hosted/native acceptance pending. |
| Saved origins, context overrides and private route preferences | Implemented | Implemented | Implemented | Implemented |
| Isochrones, shared region, matrix and ranked reachable branches | Implemented | Implemented | Implemented | Implemented. Requires configured Valhalla. |
| Map contour/road replay and caller-only route preview | Implemented | Implemented | Implemented | Implemented. Optional road sidecar and native acceptance separate. |
| Metro routes and meetup matrix | Implemented | Partially Implemented | Implemented | Not Configured for current road graph. Metro preferences can be stored. |
| Inbox, push, settings and departure reminders | Implemented | Implemented | Implemented | Implemented. Live FCM/native acceptance pending. |
| Automated WhatsApp delivery | Partially Implemented | Implemented | Implemented | Partially Implemented. Optional configuration and approved delivery pending. |
| Source imports, image enrichment and curator publishing | Not Configured | Implemented | Implemented | Partially Implemented across nationwide publication and hosted operation. |
| Public HTTPS release and complete native/hosted sign-off | Partially Implemented | Partially Implemented | Implemented | Planned release work. Database rollout recorded separately. |

## Troubleshooting

| Problem | Possible cause | Solution |
| --- | --- | --- |
| API readiness stays at 503 | Wrong target, pending V2 requirement or missing dependency | Check selected profile and database status. Inspect redacted logs and protected dependency health. |
| Prisma fails or reports drift | Missing generation, bad URL, insufficient role or applied migration bytes changed | Generate client, validate target/role and inspect ledger checksums. Use the release runbook to repair drift safely. |
| Flutter/Gradle build fails | SDK/JDK mismatch, rejected Android licenses or network dependency access | Check [Android tooling](docs/development/FLUTTER_ANDROID_SETUP.md), use the checked-in wrapper and resolve the first toolchain/download error. |
| Production build rejects configuration | Missing public HTTPS origin, signing or matching Firebase registration | Validate ignored profile and keystore. Register signer fingerprints and native app options. |
| Firebase auth fails | Wrong project, signer, Phone Auth region or server exchange setting | Compare client registration, Admin principal and expected project. Use a dedicated test identity. |
| Phone cannot reach API | Wrong origin, port, firewall or host binding | Use the workstation's reachable private LAN IPv4 address. Pass a bare origin through the device flavor. |
| Docker graph container is unhealthy | Inactive or partial graph, wrong Compose project or insufficient space | Inspect logs and active release. Build and smoke-check a candidate with the correct volume and overlay. |
| Smart Meetup returns few or no venues | Missing consent, unreachable profiles, sparse catalog or restrictive filters | Review readiness, backend capabilities, graph health and published branch coverage. Adjust supported filter selections. |
| Map is blank or region is missing offline | Tile/style mismatch, permission, unsupported provider settings or absent downloaded pack | Verify tile/glyph access, provider policy, native connectivity and pack status. Check the separate catalog cache and viewport coverage. |
| No push or socket refresh | Registration mismatch, inaccessible API, stale token or blocked socket upgrade | Check native tokens and inbox settings, verify API ingress and authorized connection, and allow REST reconciliation. |
| Hosted images fail | Wrong bucket role, unexpected public path or expired URL | Check media readiness, signed expiry and private/public bucket separation with authorized fixture objects. |

## Additional documentation

| Document | Description | Path |
| --- | --- | --- |
| Documentation index | Canonical entry points and historical evidence | [docs/README.md](docs/README.md) |
| Product scenarios and business rules | Approved behavior and workflow invariants | [Product scenarios](docs/PRODUCT_SCENARIOS.md) · [Business logic](docs/BUSINESS_LOGIC.md) |
| Architecture and design decisions | Component boundaries, data flows, process topology | [Architecture](docs/SYSTEM_ARCHITECTURE.md) · [System design](docs/SYSTEM_DESIGN.md) · [ADRs](docs/ARCHITECTURE_DECISIONS.md) |
| Source navigation and platform layers | Flutter and backend implementation map | [Structure](docs/PROJECT_STRUCTURE.md) · [Flutter](docs/FLUTTER_ARCHITECTURE.md) · [Backend](docs/BACKEND_ARCHITECTURE.md) |
| API and notifications | REST contracts, events and delivery | [API contracts](docs/API_CONTRACTS.md) · [Notifications](docs/NOTIFICATIONS.md) |
| Database V2 | Schema, relationships and compatibility evidence | [Architecture](docs/DATABASE_ARCHITECTURE.md) · [ERD](docs/database-v2/ERD.md) · [Cutover](docs/database-v2/application-impact-report.md) |
| Smart Meetup and routing | Search, ranking, privacy, graph and operations | [Search runbook](docs/development/SMART_MEETUP_SEARCH.md) · [Valhalla](docs/development/VALHALLA_ROUTING.md) |
| Catalog and media | Source acquisition, eligibility, reviews and images | [Place catalog](docs/development/PLACE_CATALOG.md) · [Nationwide evidence](docs/audit/NATIONWIDE_PLACE_SYNC_VERIFICATION.md) |
| Local development and services | Profiles, third parties and Android | [Local runbook](docs/development/RUN_LOCAL_AND_PRODUCTION.md) · [Environment](docs/development/ENVIRONMENT_CONFIGURATION.md) · [Services](docs/SERVICE_SETUP_GUIDE.md) · [Android](docs/development/FLUTTER_ANDROID_SETUP.md) |
| Release, tests and monitoring | Acceptance gates, fixture suites and observability | [Production](docs/development/PRODUCTION_DEPLOYMENT.md) · [Testing](docs/development/TESTING.md) · [Observability](docs/development/OBSERVABILITY.md) · [V2 release evidence](docs/audit/FLUTTER_DATABASE_V2_VERIFICATION.md) |
| Repository rules and design | Agent instructions, contribution workflow and visual language | [AGENTS.md](AGENTS.md) · [CONTRIBUTING.md](CONTRIBUTING.md) · [DESIGN.md](DESIGN.md) |

Read dated evidence in the context of its recorded revision. Use current source, schema and forward SQL for the implementation details that have changed since earlier phase documents.

## Contribution guide

1. Start from the agreed integration branch, create a focused topic branch for contributions, and check the working tree before editing.
2. Follow established feature layers and local naming. Reuse the app theme and manual L10n, preserve resource authorization and scoped caching, and keep PostgreSQL behavior in reviewed forward migrations.
3. Run the relevant analysis, contract or fixture checks on isolated targets. Record commands, results and any verification gaps. Update the owning documentation when changing a contract.
4. Write descriptive, focused commits. Review the staged paths, submit a pull request with verification and rollout implications, and request review before merge.
5. Follow canonical agent instructions and report security issues through a private maintainer channel. [Contribution workflow](CONTRIBUTING.md) · [Repository rules](AGENTS.md) · [Security policy](SECURITY.md)

## License and data attribution

The repository has no project-wide license file. The backend package manifest declares `ISC` for its package metadata. Contact the maintainers for repository-wide reuse or distribution permissions. Third-party dependencies retain their own terms.

- Credit **© OpenStreetMap contributors** for applicable basemap, routing and catalog data. Retain the ODbL notice and applicable derivative database obligations. Geofabrik distributes the Egypt extract. Valhalla software is MIT-licensed. Preserve OpenFreeMap and OpenMapTiles attribution where used. [OSM copyright](https://www.openstreetmap.org/copyright) · [Valhalla](https://valhalla.github.io/valhalla/) · [Basemap](https://openfreemap.org/quick_start/)
- Retain Overture provider attribution, per-source license and any notices, including approved Foursquare notices when applicable. The backend serves source rights metadata at `GET /api/places/licenses`. [Overture attribution](https://docs.overturemaps.org/attribution/) · [Bundled notices](backend/licenses/)
- Place photos require verified branch identity and approved rights. Keep the original source, author, license and attribution text, along with any share-alike obligations. Wikimedia Commons applies file-specific terms. Operator-curated assets require their own publication permission. [Image policy](docs/development/PLACE_CATALOG.md)

## Integration and configuration verification

The current audit records runtime connectivity, applicable host tests and physical-device verification separately. The environment template documents private profiles, isolated device testing and the optional catalog publisher. Review the current [application integration audit](docs/audit/FULL_APPLICATION_INTEGRATION_AND_SERVICE_VERIFICATION.md) and [environment inventory](docs/audit/ENVIRONMENT_CONFIGURATION_AND_SERVICE_AUDIT.md) before enabling cloud distribution or deploying a release.
