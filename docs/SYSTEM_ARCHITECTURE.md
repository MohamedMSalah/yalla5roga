# Yalla 5roga — System Architecture

The main backend requires V2 migrations and hosts HTTP, realtime and jobs in one process. See the [database architecture](DATABASE_ARCHITECTURE.md) and [cutover report](database-v2/application-impact-report.md) for schema and release evidence. Use the [environment guide](development/ENVIRONMENT_CONFIGURATION.md) for isolated local and hosted setup.

## 1. Major components

| Component | Location | Role |
|-----------|----------|------|
| Flutter app | `flutter/` | Mobile client |
| Express API | `backend/src/` | HTTP API + jobs |
| Prisma | `backend/prisma/schema.prisma` | Schema + client |
| Neon PostgreSQL | External | Application data |
| Firebase Auth | External | Identity |
| Firebase Admin | `backend/src/config/firebase.ts` | Token verify + FCM admin |
| Notification worker | `backend/src/jobs/notification-worker.job.ts` | Outbox consumer |
| Voting deadline job | `backend/src/jobs/close-voting-deadline.job.ts` | Closes overdue voting |
| Outing completion job | `backend/src/jobs/complete-outings.job.ts` | Marks confirmed → past |
| Media storage | `backend/src/services/media/` | Presigned uploads, signed delivery, cleanup |
| Cloudflare R2 / CDN | External | Image binaries + public place media |
| Prometheus and Grafana | `backend/monitoring/` | Optional local metrics collection and dashboards |
| Valhalla | `backend/routing/` | Private isochrones, matrices and routes using graph releases built from Egypt OSM data |

## 2. Overall system architecture

```mermaid
flowchart TB
  subgraph Client
    UI[Flutter UI]
    Providers[ChangeNotifier providers]
    Repos[Repositories]
    Dio[ApiClient / Dio]
    FA[Firebase Auth SDK]
    FM[FCM SDK]
    Map["MapLibre and native resource cache"]
  end

  subgraph Backend
    Express[Express app.ts]
    IO[Socket.IO realtime]
    MW[authMiddleware + validate]
    Ctrl[Controllers]
    UC[Use cases]
    Svc[Services]
    DS[Datasources / Prisma]
    Jobs[Interval jobs]
    Observability[Request context and metrics]
  end

  subgraph Data
    Neon[(Neon PostgreSQL)]
  end

  subgraph Routing
    Valhalla[Private Valhalla sidecar]
    RoadGraph[(Persistent Egypt graph releases)]
    GraphJob[Operator graph build and smoke checks]
  end

  subgraph External
    FAuth[Firebase Auth]
    FCM[FCM]
    WA[WhatsApp API]
    Tiles["Vector tiles and glyphs"]
    R2[Private media and public catalog R2 buckets]
  end

  UI --> Providers --> Repos --> Dio --> Express
  UI --> Map --> Tiles
  Providers --> Transport[One session Socket.IO client]
  Transport --> IO
  Providers --> Sync[AppSyncProvider]
  Sync --> Repos
  Dio --> Cache[(Account-scoped snapshots)]
  Repos --> Queue[(Durable chat send queue)]
  IO --> Sync
  FA --> FAuth
  Providers --> FA
  FM --> FCM
  Express --> MW --> Ctrl --> UC --> Svc --> DS --> Neon
  UC --> IO
  Jobs --> UC
  Jobs --> Svc
  Svc --> FAuth
  Jobs --> FCM
  Jobs --> WA
  Jobs -->|Account media deletion| R2
  Svc -->|Presign object operations| R2
  Svc -->|Private routing| Valhalla
  RoadGraph -->|Read-only mount| Valhalla
  GraphJob -->|Verified Graph Release| RoadGraph
  Express --> Observability
  DS --> Observability
  IO --> Observability
  Jobs --> Observability
  Prometheus[Optional Prometheus] -->|Protected scrape| Observability
  Grafana[Optional Grafana] --> Prometheus
```

## 3. Flutter ↔ backend communication

- Protocol: HTTPS JSON REST under `/api/*`, plus Socket.IO on the same host/port (`/socket.io`) for chat delivery and scoped invalidations. Cached views hydrate before REST revalidation; only idempotent chat sends support offline replay (ADR-014).
- Auth header: `Authorization: Bearer <Firebase ID token>` via Flutter `AuthInterceptor`; sockets use handshake `auth.token` (same ID token).
- Envelope convention (backend): `{ success: boolean, data?: T, message?: string }` (errors via `errorMiddleware`).
- Flutter paths are defined in `flutter/lib/core/constants/api_constants.dart` and include the `/api` prefix; `API_BASE_URL` is host-only (also the Socket.IO base URL).

```mermaid
sequenceDiagram
  participant W as Widget
  participant P as Provider
  participant R as Repository
  participant D as RemoteDataSource
  participant A as ApiClient/Dio
  participant B as Express
  participant N as Neon

  W->>P: user action
  P->>R: domain call
  R->>D: Either-wrapped remote
  D->>A: HTTP
  A->>A: AuthInterceptor attaches ID token
  A->>B: REST
  B->>N: Prisma
  N-->>B: rows
  B-->>A: JSON
  A-->>P: mapped entity
  P-->>W: notifyListeners
```

The API propagates request and correlation IDs and returns server time up to headers. Sampled Flutter observations can reach the backend through an optional authenticated monitor. Metrics and logs stay outside the application database. See [observability and API verification](development/OBSERVABILITY.md).

## 4. Authentication flow

```mermaid
sequenceDiagram
  participant U as User
  participant F as Flutter AuthProvider
  participant FB as Firebase Auth
  participant API as Express
  participant Neon as Neon

  alt Phone/password signup
    U->>F: name, phone, password, OTP
    F->>FB: phone OTP sign-in
    FB-->>F: verified UID and ID token
    F->>API: POST /api/auth/signup with phoneVerificationToken
    API->>FB: verify recent phone proof
    API->>Neon: create or enroll user under OTP UID and link pending groups
    API->>FB: custom token exchange
  else Phone/password login
    U->>F: phone and password
    F->>API: POST /api/auth/login
    API->>Neon: verify password hash
    API->>FB: custom token exchange
    API->>FB: read canonical identity phone
    API->>Neon: link pending groups for the verified phone
  end
  API-->>F: idToken + customToken + user
  F->>FB: signInWithCustomToken
  Note over F,API: Cached shell renders first, deferred users/sync precedes online group revalidation
  F->>API: subsequent calls with Bearer ID token
  API->>API: verify a Firebase phone or custom-session ID token
  opt First OTP profile sync
    API->>FB: check the current phone against the token claim
    API->>Neon: provision profile and link pending groups
  end
```

## 5. Main data flow (outing + vote)

1. Owner creates outing → `POST /api/outings` → `CreateOutingUseCase` → `outings` + owner `outing_attendance=going`.
2. Owner adds candidates → `POST|PUT /api/outings/:id/vote-options` → clears votes; may move `draft` → `voting`.
3. Members submit/change their current-round ballot → `PUT /api/outings/:id/votes` → atomic round-scoped selections.
4. Deadline job → `vote-resolution.ts` → confirmed / tie_pending with persisted round results.
5. Tie/zero votes → creator chooses `POST /api/outings/:id/tie-break` or `/voting/revote` using persisted candidates.

## 6. Notification flow

```mermaid
flowchart LR
  UC[Use case / resolution] --> Pub[notification publisher / outing-notifier]
  Pub --> InApp[notifications table]
  Pub --> Outbox[notification_events]
  Outbox --> Worker[notification-worker.job]
  Worker --> Push[PushChannel FCM]
  Worker --> WA[WhatsAppChannel]
  Worker --> Log[notification_delivery_logs]
  Push --> Renderer[Android event icon and system notification]
  Renderer --> Flutter[Flutter notification tap handlers]
  Push --> Flutter
  InApp --> Flutter
  Flutter --> API[Authenticated destination and read APIs]
```

## 7. Layer responsibilities

### Flutter

- Presentation: pages/widgets + Provider
- Domain: entities + repository interfaces (`Either` failures)
- Data: remote datasources + repository impls
- Core: Dio, theme, localization, DI (`AppDependencies`)

### Backend

- Routes → Controllers → Use cases → Repositories/Datasources → Prisma
- Cross-cutting: `authMiddleware`, Zod `validate`, `errorMiddleware`
- Domain services: `vote-resolution`, `outing-participants`, `outing-access`, `outing-notifier`

### Database

Neon holds all durable application state. See [`DATABASE_ARCHITECTURE.md`](DATABASE_ARCHITECTURE.md).

## 8. External services

| Service | Used for | Not used for |
|---------|----------|--------------|
| Firebase Auth | Sign-in, ID tokens | App domain data |
| FCM | Push delivery | Business decisions |
| WhatsApp | Group invite messages (when configured) | Chat |
| Cloudflare R2 + CDN | Private staged uploads and private signed delivery. Verified curator place images can use a separate public bucket and CDN. | Application data (Neon remains authoritative) |
| OSM tiles and optional geocoder | Shared Flutter map loads OSM tiles. The backend brokers configured autocomplete and reverse lookup. | Cached catalog search and manual pins remain available |

## 9. Dependencies Flutter ↔ Backend

Flutter depends on backend contracts listed in [`API_CONTRACTS.md`](API_CONTRACTS.md). Backend does not depend on Flutter. Shared concepts: Firebase UID as `users.id`, outing UUIDs, snake_case API bodies (Flutter maps via `api_payload` helpers).

## Related

- [`SYSTEM_DESIGN.md`](SYSTEM_DESIGN.md) — workflow-level design
- [`FLUTTER_ARCHITECTURE.md`](FLUTTER_ARCHITECTURE.md)
- [`BACKEND_ARCHITECTURE.md`](BACKEND_ARCHITECTURE.md)

The visible outing route requests bounded foreground GPS fixes and submits nearby samples to the authenticated API. The backend validates membership and the confirmed venue, persists the first verified arrival in Neon and sends a roster invalidation over the participant’s authenticated Socket.IO user room. Group phone invitations use the existing pending membership and notification outbox. The Meta channel is separate from Firebase authentication and membership claim.


## Scoped realtime recovery — 2026-11-11

The same authenticated Socket.IO connection now delivers domain invalidations as well as chat. A bounded in-process journal lets reconnect/resume recover missed invalidations for that UID; an unavailable cursor falls back to stale list caches and mounted details/active chats. No periodic polling, global banner, new transport or database is introduced. API notification writes publish inbox invalidations. Account synchronization is separated from ordinary profile reads.

## Session synchronization refinement — 2026-11-11

The diagram now explicitly shows one shared client transport. `AppSyncProvider`, chat and arrivals reuse it; authorized user/group/outing rooms do not create feature-specific connections. Complete attendance rows update Provider/repository caches directly, while incomplete domain events use targeted REST reads. Replay acknowledgement, live deduplication and session generations prevent skipped gaps and stale account callbacks. See [contracts and validation](audit/CENTRALIZED_REALTIME_SYNC.md). No database topology or schema change is required.

## Recovery communication — 2026-11-11

Password recovery uses the existing Flutter → auth repository → Dio → Express controller/use case → Prisma/Neon path. Firebase Phone Authentication supplies OTP proof in a secondary client Auth instance; Admin SDK validation binds it to the canonical existing UID. Neon retains the existing bcrypt authority plus hashed short-lived recovery state and shared limits. No new service, identity provider or password store is introduced. See [workflow](SYSTEM_DESIGN.md#password-recovery-workflow--2026-11-11) and [verification report](audit/PASSWORD_RECOVERY_REPORT.md).

## Realtime journal and HTTP protection — 2026-11-13

`backend/src/realtime/data-changes.ts` maintains a **512-entry in-memory journal** with **10-minute retention**. Each authenticated `data:reconcile` request carries an epoch/sequence cursor. Valid cursors replay only invalidation identifiers addressed to that UID; REST rechecks current access. Restarted/expired/out-of-range cursors return reset, and Flutter revalidates affected providers/active resources. Attendance payloads replay as outing invalidations. Audience lookup failures advance the recovery floor.

The journal, Socket.IO adapter and global HTTP limiter are **single-process**. There is **no Redis adapter** or shared replay store. Multiple independent API processes cannot provide a shared journal/rate budget. No Redis was introduced. The HTTP limit is 300 requests/IP/minute under `/api`, with existing stricter authentication/recovery limits preserved; `/socket.io` is outside that middleware. Untrusted forwarded IP headers do not expand proxy trust.

PostgreSQL is canonical for authenticated form drafts; the existing SharedPreferences draft cache stores account/origin-scoped snapshots and pending edit/delete metadata. AppSyncProvider invokes serialized recovery at reconnect/resume. UUID create idempotency and row-locked version checks prevent duplicate creates and stale overwrite. Closed outing reads use domain access separately from chat send policy. Catalog mutations retain the existing server curator allowlist and fail closed when absent.


## Android external notification path — 2026-11-14

The existing notification outbox remains the delivery boundary. Domain transactions persist inbox records and outbox events together. The worker sends Firebase Admin Android data messages; a shared local-native renderer handles foreground/background/terminated delivery and Direct Reply/invitation decisions using the existing authenticated REST APIs. PostgreSQL remains authoritative, Provider handles app state and the same Socket.IO transport carries live invalidations. No second inbox, socket, state framework or Firebase database is introduced.

```mermaid
flowchart LR
  Domain[Domain transaction] --> Neon[(Neon inbox + outbox)]
  Neon --> Worker[Existing delivery worker]
  Worker --> Admin[Firebase Admin FCM]
  Admin --> Native[Android native notifications]
  Native --> Actions[Account-bound action dispatcher]
  Actions --> REST[Existing authenticated REST endpoints]
  REST --> Domain
  Domain --> Socket[Existing Socket.IO invalidations]
  Socket --> Providers[Existing Flutter Providers]
  Neon --> Providers
```


## Nationwide free-source catalog boundary

The standalone places CLI and authenticated curator API share the V2 import service. Geofabrik Egypt and Overture supply geographically scoped artifacts for any of the 27 governorates. Python uses the shared registry and boundary snapshots. TypeScript verifies checksums and actual geographic scope before importing. PostGIS verifies the governorate and area for each publishable place. PostgreSQL holds source provenance, diagnostics, checkpoints and one fenced lease. The optional scheduler uses the same CLI and starts independently from the API. It is disabled by default. [Place catalog runbook and data flow](development/PLACE_CATALOG.md)

```mermaid
flowchart LR
  Operator[Explicit manual CLI or curator request] --> Lease[Target verification and fenced lease]
  Lease --> Sources[Official Overture and Geofabrik extracts]
  Sources --> Validate[Administrative polygons, quality, licenses and deduplication]
  Validate --> Tx[Chunked Prisma transaction and checkpoint]
  Tx --> Neon[(Places, taxonomy, evidence and run logs)]
  Tx --> Signal[PostgreSQL NOTIFY after commit]
  Signal --> APIs[Direct LISTEN in each API instance]
  APIs --> Socket[Existing Socket.IO connection]
  Socket --> Providers[Shared Flutter catalog providers]
  Providers --> REST[Catalog version and compact changes]
  REST --> Neon
```

NOTIFY is a public catalog invalidation signal, not a second domain datastore/replay system; clients repair gaps with persisted catalog revision reads. Other existing process-local Socket.IO replay limitations remain. [Operating guide](audit/PLACES_MANAGEMENT.md).


## Discover catalog and vector map rendering

MapLibre renders vector tiles and glyphs from the configured basemap and retains eligible requested resources in its native store. Neon remains the authority for eligible physical places. App startup launches public catalog reconciliation in parallel with session restore. The API exposes the committed revision and bounded changes. The CDN supplies immutable snapshots and contiguous deltas for resumable transfers. Discover reads SQLite for cards and clustered markers even when the area has no cached basemap.

```mermaid
flowchart LR
  Tiles[Free or self-hosted vector tiles and glyphs] --> Map[YallaMapView / MapLibre]
  Neon[(Neon and PostGIS)] --> Changes[Transactional catalog changes]
  Changes --> Export[Automatic publisher with a consistent export boundary]
  Export --> CDN[Verified public R2 snapshots, deltas and manifest]
  Neon --> API[Places version and compact changes]
  CDN --> API
  Startup[App startup, reconnect and active freshness] --> Data[Shared catalog job]
  CDN --> Transfer[Persistent transfer and verification]
  Transfer --> Data
  API --> Data
  Data --> Progress[Discover status and system notification]
  Data --> Catalog[(Origin-scoped SQLite public catalog)]
  Catalog --> State[Discover viewport, search and filters]
  State --> Map
  Map --> Discover[Discover cards and focus]
  Map --> Picker[Outing picker explicit confirmation]
  Map <--> Offline[Bounded native runtime cache]
```


Discover retains its map/controller and selected place ID as the user switches tabs. The local query path is independent of Smart Meetup, whose isochrones and matrix-based recommendations run through the backend's PostGIS and Valhalla services. [Implementation and acceptance](development/DISCOVER_LOCAL_CATALOG.md)

## On-demand realtime ownership — 2026-11-15

The shared Socket.IO transport is demand-driven. Account startup, cached list views and REST recovery alone do not acquire it. Current group details/info/history and outing detail routes hold independent owner leases through AppSyncProvider; chat holds reference-counted outing-room demand; the visible started arrival section holds its own lease. Covered/disposed routes release ownership. Only visible group IDs enter group rooms. Final release disposes the transport; other owners keep it available. Inactive/hidden/paused/detached lifecycle and offline connectivity suspend it, cancelling retries/listeners while preserving active intent and the replay cursor. Resume/network recovery reconnect only with demand. Logout clears intent/cursor and retains existing account cache cleanup. FCM remains independent.

```mermaid
flowchart TD
  Views[Current group / outing routes, chat viewers, active arrivals] --> Demand[Shared owner / room demand]
  Demand --> Gate{Foreground, online and demand?}
  Gate -->|yes| IO[One authenticated Socket.IO transport]
  Gate -->|no| Stop[Dispose transport and cancel retries]
  IO --> Recovery[Scoped invalidation replay and active chat REST catch-up]
  Lists[Home / Groups / Outings visits] --> REST[Cached content then REST revalidation]
```

This supersedes the earlier always-connected session interpretation. No database or deployment/topology change. Implementation is statically verified; live socket/lifecycle behavior remains unverified. See [verification and file map](audit/SOCKET_LIFECYCLE.md).


## Multi-branch places — 2026-11-15

V2 catalog rules and provenance are maintained in the [database architecture](DATABASE_ARCHITECTURE.md). Preserve place identity and provider attribution within V2. Historical place IDs need cache invalidation when the catalog generation changes.
GET /api/places accepts brand_id; GET /api/place-brands/:id and /:id/branches expose metadata and paginated physical branches. Nearby and detail DTOs carry brand/branch metadata. Flutter reuses catalog Provider/repository/cache queries for explicit branch selection; map pins and outing payloads retain physical IDs and coordinates. No category/vibe defaults are inherited. Existing manual import operation is retained; no weekly scheduler is restored.

Verification: ten requested scenarios passed through served Swagger/HTTP against local PostgreSQL/WASM, migration applied twice, 15 catalog logic tests passed, TypeScript and Prisma validation passed. Targeted Dart analysis has no errors/warnings and three existing style infos. Flutter runtime, themes/locales/sizes/input states and device/realtime behavior were not exercised. See audit/PLACE_BRANCHES_OPENAPI_RESULTS.json and audit/PLACE_BRANCHES_MIGRATION_DEPLOYMENT.json for deployment status.


## Location voting state synchronization — 2026-11-15

The existing single Node process retains the deadline job and notification worker. `vote-resolution.ts` owns locked current-round transitions; no second voting pipeline or scheduler is introduced. Realtime emits `outing:voting_tie_detected`, `outing:voting_revote_started`, `outing:voting_round_updated`, and `outing:location_confirmed` with outing/round IDs, state, relevant IDs and updated timestamp to the existing authenticated participant audience. Existing `data:changed` invalidations remain the Flutter integration and reconnect journal; Flutter does not trust event-supplied winners or apply old-round payloads. REST revalidates the current round. Physical socket/FCM behavior remains unverified; local HTTP and source evidence are distinct.

## Personal starting locations

Flutter reads and writes personal locations and the starting preference through authenticated REST. PostgreSQL owns both records and clears a preference when the selected source is removed. These values stay outside shared outing, notification, and realtime payloads. The owner can pick a point through the shared map or request a one-time foreground fix.

The authenticated location provider supplies the personal MapLibre layer independently of public viewport requests. The effective Saved Place is resolved by the existing bookmark relation and stays in the owner projection.

Transportation values are stored on the account and the owner's saved starting sources. The public routing capability contract reports provider availability independently. Planning can call the uncached effective resolver with a selected starting source and an optional temporary mode.

## Location privacy boundaries

Authenticated owner APIs hold exact saved starting points. The group-area API projects verified districts or a status after checking both current memberships. The internal authorization service loads exact calculation inputs only after consent and exclusion checks. A coordinate-free revision allows subsequent publication, result and reminder work to detect revocation. The settings feature does not emit location data through notifications or Socket.IO.

## Group Smart Meetup

The existing notification worker delivers versioned Meetup hints on the shared Socket.IO server. The projection remains in authenticated REST, and reconnecting clients reconcile by reading current state. Session rooms authorize current group membership or Quick Meetup ownership without inheriting the broader outing chat audience.

Both session types use adaptive network search and canonical geography filters. Flutter renders authorized graph edges when the optional expansion engine is available, with permitted contours as a fallback. [Client handoff](development/SMART_MEETUP_SEARCH.md#flutter-handoff)

The API resolves consented routing inputs, asks Valhalla for individual contours, intersects the contours in PostGIS and retrieves place points covered by the shared geometry. Country, governorate and administrative area filters apply to venues. The matrix supplies measured time and distance for ranking. PostgreSQL stores up to ten new venues per batch, 50 unique venues per search, and the shared geometry for the calculation's input version.

```mermaid
flowchart LR
  Client[Authorized client] --> API[Smart Meetup API]
  API --> Auth[Session access, consent and effective inputs]
  Auth --> Search[Adaptive meetup search]
  Search -->|One origin per isochrone| Valhalla[Private Valhalla]
  Valhalla -->|Participant polygons| Search
  Search -->|Intersection and indexed point coverage| PostGIS[(Neon Database V2 and PostGIS)]
  PostGIS -->|Eligible place branches| Search
  Search -->|Batched costing profiles| Valhalla
  Valhalla -->|Time and distance cells| Rank[Backend ranking]
  Rank -->|Versioned calculation and discovery ledger| PostGIS
  Search --> Socket[Requester stage hints over Socket.IO]
  API -->|Optional coarse authorized origins| Expansion[Private Valhalla expansion]
  Expansion -->|Bounded graph edges| API
  API -->|Ranked venues and authorized map geometry| Client
```

The API process runs the job after it reserves a requester-scoped batch. PostgreSQL is authoritative for the ledger and reconnect status. The authenticated expansion endpoint projects permissible contour history from a bounded process cache. Group members receive their own travel estimates. Group shared geometry and metrics are withheld when another member contributed a route origin.

The outing API accepts an optional Smart Meetup selection on the existing create command. The command checks the current result and saves canonical venues in the regular outing and vote-option records. The normal voting lifecycle owns venue resolution.

The Express planning API scopes meetup sessions to their group and optional outing in Neon. Session reads resolve the current roster and consent before projecting readiness. The response exposes a verified district when shareable and uses private, non-cacheable headers.

Quick Meetup extends the same API, session table, versioning and routing coordinator with an owner-only standalone flow. Neon holds temporary guest inputs under the session FK. The existing scheduler expires sessions and removes guest rows. Flutter keeps the owner projection and guest points in route memory.

Both session types use the same preference API and session-owned rows. A preference update and its calculation input version advance together. The private routing service groups resolved participant inputs by costing profile and measures shortlisted destinations before publication.

## Temporary planning inputs

The app's reusable starting-location editor reads and writes private, versioned inputs through the meetup and outing APIs. PostgreSQL stores one override per owner and context. Smart Meetup readiness resolves effective inputs from current authorization and the stored references. The outing version is available to a future travel-estimate consumer.


## Place ratings and reviews

PostgreSQL keeps branch reviews and running aggregates in sync using triggers. The ratings API, catalog reads and outing voting reads share the aggregate source. The app displays server-provided values and applies committed mutation responses to its mounted cards. Catalog invalidation uses the existing PostgreSQL notification and Socket.IO recovery channel.

The Places API computes Top Rated pages from the catalog-wide prior and branch aggregates in PostgreSQL. Installed Discover clients receive the same prior and branch aggregates through the compact catalog. The bounded legacy fallback uses the server's ranked pages.


## Personal route preview

Flutter requests the caller's preview from the API. The API authorizes the context, resolves the starting point and destination from existing records, and calls the provider-independent routing boundary. The API obtains explicit contextual routing permission before calling the Valhalla provider. Flutter can present the endpoints and launch external navigation using the verified destination coordinates.


## Group activity sync

```mermaid
sequenceDiagram
    participant App as Flutter GroupsProvider
    participant Sync as AppSyncProvider
    participant API as Express
    participant DB as PostgreSQL
    App->>Sync: Queue a displayed activity receipt
    Sync->>API: PATCH outing read or view
    API->>DB: Commit participant receipt
    API-->>Sync: Authenticated group_activity invalidation
    Sync->>API: GET groups/cuser?ids=…
    API->>DB: Read caller activity projection
    API-->>App: Scoped counters and deadlines
```

Creation, cancellation, deletion and normal deadline jobs publish through the existing realtime path. Authoritative reads exclude expired activities immediately. The client projects the next known deadline locally while offline or awaiting the periodic job. [Scope and receipt rules](API_CONTRACTS.md#group-activity-counters-and-receipts)
