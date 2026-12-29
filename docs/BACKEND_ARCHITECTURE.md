# Yalla 5roga — Backend Architecture

The API boundary now applies staged App Check and an explicit session policy before business routing. Each resource still validates membership, role, lifecycle and response fields. See the [policy inventory](audit/SECURITY_AUTHORIZATION_MATRIX.md).

> **V2 status.** The backend maps existing API DTOs to V2 normalized storage. Startup checks the applied migration chain before listening. Local contract and integration verification use disposable PostgreSQL/PostGIS and synthetic provider boundaries. [Database V2 architecture](DATABASE_ARCHITECTURE.md) · [Application cutover](database-v2/application-impact-report.md).

The single process loads account deletion digests before listening and runs the restart-safe deletion worker alongside existing jobs. Successful migration and account deletion reads seed database health without a redundant startup `SELECT 1`; the readiness route resumes timed probes after its cache TTL. Transient connection retries reset the Prisma pool. Express requires explicit production resource targets. Socket.IO independently rechecks Firebase revocation during established connections. [Deployment and readiness](development/PRODUCTION_DEPLOYMENT.md) · [Performance audit](audit/PRISMA_NEON_PERFORMANCE_2026-12-05.md)

| Metadata | Value |
|----------|-------|
| Entry | `backend/src/server.ts` → `app.ts` |
| Needs verification | Hosted observability retention and load; WhatsApp provider credentials per env |

## 1. Style

The API runs on Node.js 24 and uses TypeScript, Express, Prisma and Neon PostgreSQL with PostGIS. Follow the layered request path through the use-case boundary.

```
Route → Middleware (auth, validate) → Controller → UseCase → Repository/Datasource → Prisma → Neon
```

Domain helpers live under `services/` (access control, vote resolution, notification fan-out).

## 2. Folder structure

```
backend/src/
  app.ts                 # Express app, CORS, JSON, health, swagger, routes, errorMiddleware
  server.ts              # prisma connect, listen, start jobs
  config/                # database, firebase, swagger, notifications
  routes/                # HTTP mounts under /api/*
  controllers/
  usecases/
  repositories/ + datasources/
  services/              # auth, outings, notifications, chat, groups, whatsapp, media
  validators/            # Zod schemas
  middleware/            # auth, validate, error
  jobs/                  # voting deadline, outing completion, notification worker, media cleanup
  types/
  utils/                 # errors, helpers
backend/prisma/schema.prisma
backend/tests/           # lifecycle, authz, concurrency, etc.
```

## 3. Application initialization

Before the listener opens, the API validates the completed migration ledger and schema markers and reads all deletion denial keys in one PostgreSQL statement. This read remains required when mutation workers are disabled. CLI readiness can validate the schema alone. See the [startup measurements](audit/STARTUP_AND_PERFORMANCE_2026_12.md).

`server.ts`:

1. Explicit root profile selection before loading Express
2. Connect Prisma and verify the V2 baseline and required forward migrations.
3. `http.createServer(app)` + `attachRealtime(httpServer)` (Socket.IO on `/socket.io`)
4. `httpServer.listen(PORT, HOST)` (default `0.0.0.0:3000`)
5. `startOutingCompletionJob()`, `startVotingDeadlineJob()`, `startNotificationWorker()`

`app.ts` installs request monitoring and security headers before allowlisted CORS → `/api` rate limiter → `express.json()` → `/` + `/health` → `/api-docs` → mounted routes → `errorMiddleware`. Browser origins come from `CORS_ORIGINS`; native clients without an `Origin` header remain supported.

Realtime modules: `src/realtime/` (`socket-server`, `socket-auth`, `chat.gateway`, `chat-emitter`, `rooms`). In-memory Socket.IO adapter only (single Node process; no Redis).

`data-changes.ts` emits post-write `data:changed` invalidations to deduplicated, server-resolved user rooms. Controllers publish group/outing/profile hints, invitation linking publishes membership changes, and vote resolution/completion jobs invalidate outing state. Audience lookup failures are logged without undoing committed state; clients repair missed events via REST on reconnect/resume. Chat delivery checks the current participant audience even if a socket remains in an old outing room. Chat client UUIDs reuse the existing PostgreSQL unique key for offline replay; no generic replay endpoint exists.

## 4. Request lifecycle

```mermaid
sequenceDiagram
  participant C as Client
  participant R as Route
  participant A as authMiddleware
  participant V as validate Zod
  participant Ctrl as Controller
  participant UC as UseCase
  participant S as Service / Repo
  participant DB as Prisma/Neon

  C->>R: HTTP /api/...
  R->>A: Bearer verifyIdToken
  A->>V: req.user set
  V->>Ctrl: typed body/params
  Ctrl->>UC: execute(...)
  UC->>S: business + authZ
  S->>DB: query / transaction
  DB-->>Ctrl: entity
  Ctrl-->>C: { success, data }
  Note over Ctrl,C: errors → errorMiddleware
```

## 5. Routes (modules)

Mounted from `routes/index.ts`. Feature folders compose responsibility routers; each index preserves static-before-dynamic order (`cuser`, `drafts`, `saved`, `nearby`, `sync`, FCM).

| Mount | Folder / modules |
|-------|------------------|
| `/api/auth` | `auth/index.ts` |
| `/api/users` | `users/` — profile, sync, FCM (`/cuser/fcm-token`) |
| `/api/groups` | `groups/` — crud, members, invitations |
| `/api/outings` | `outings/` — crud, drafts, saved, participants, voting, chat |
| `/api/places` | `places/` — crud, meta (hours/images/prices), saved |
| `/api/invitations` | `invitations/` |
| `/api/notifications` | `notifications/` (inbox, preferences and travel notifications) |
| `/api/smart-meetups` | `meetups/meetup.routes.ts` (sessions, preferences, search and results) |
| `/api/routing` | `routing.routes.ts` (capabilities and personal routing endpoints) |
| `/api/media` | `media/` — presigned upload, confirm, signed delivery, delete |

Chat lives under `/api/outings/:outingId/messages` and `/read` (not a separate `/api/chat` mount).

Full endpoint list: [`API_CONTRACTS.md`](API_CONTRACTS.md).

## 6. Controllers and use cases

Controllers are thin HTTP adapters (e.g. `OutingController`). Business logic lives in use cases such as:

- `CreateOutingUseCase`, `UpdateOutingUseCase`, `DeleteOutingUseCase`
- Voting: classes in `usecases/outings/voting.usecase.ts`
- `UpsertAttendanceUseCase`, guests invite/accept/decline, and `OutingArrivalsUseCase` for participant-scoped check-ins
- Special-event create writes registered guest invitations in the outing transaction and returns manual WhatsApp links for supplied, opted-in phone numbers. Group invitation fan-out has a separate consent-gated automatic channel.
- Chat send / mark read
- Auth login/signup; user sync
- FCM register/unregister
- Group invite / members

Phone membership binding uses `services/phone/phone-identity.ts`. Signup verifies recent Firebase OTP proof and retains its UID. Login links pending associations for the canonical identity’s verified phone. Authenticated sync can repair an unused legacy OTP identity after fresh proof without changing Neon IDs. Pending membership linking uses locked rows, a bulk insert and a bulk status update in one transaction. Group creation inserts the owner and their membership in one transaction. The roster reads active profiles and pending associations from one repeatable-read snapshot. REST and Socket.IO accept Firebase phone and custom-session ID tokens. `GroupDatasource` accepts an optional Prisma transaction client so HTTP/database regression tests can exercise production membership queries in a rolled-back fixture transaction.

## 7. Authentication middleware

`middleware/auth.middleware.ts`:

- Extracts Bearer token (tolerates Swagger paste quirks).
- Verifies Firebase ID tokens through the Admin SDK and checks the active V2 account and deletion journal. The designated provisioning middleware allows an unprovisioned Firebase identity.
- Sets `req.user = { uid, email, name, phone, signInProvider }`.
- Does **not** upsert Neon users — that is `POST /api/users/sync`.

Public: `POST /api/auth/login`, `POST /api/auth/signup`, health, some place GETs.

## 8. Authorization

Resource checks in services/use cases, not global roles:

- `assertIsOutingCreator` — Owner-only (`outings.created_by`)
- `assertEligibleVoter` and `listEligibleVoterIds` use the accepted V2 participant roster. Group admissions enroll eligible users in ongoing outings.
- V2 group owner via `groups.owner_id` and active membership via `group_members`. The HTTP role is a projection.
- Owner attendance forced to `going`

## 9. Validation

Zod schemas in `validators/**` applied by `validate` middleware (`body` / `params` / `query`).

## 10. Prisma and transactions

- Single Prisma client from `config/database.js`.
- Critical mutations use `prisma.$transaction` (candidate replace, vote resolution with row locks, create outing + attendance).
- The current-user outing feed reads current ballots and participant rosters in batches from the same database snapshot. Ballot creation and replacement read candidate venues together and bulk-insert options and round links.
- V2 group creation relies on the deferred owner-membership constraint. Group owner mutations recheck the owner under a row lock. Catalog reads use the discoverability view and fetch related details for the selected page.
- Vote resolution: `services/outings/vote-resolution.ts`.

## 11. Error handling

Custom errors in `utils/errors.ts` (`ValidationError`, `UnauthorizedError`, `ForbiddenError`, `NotFoundError`, `ConflictError`, …). `errorMiddleware` maps to HTTP status + JSON error body.

## 12. Background jobs

| Job | File | Interval behavior |
|-----|------|-------------------|
| Voting deadline | `close-voting-deadline.job.ts` | ~30s; closes `status=voting` with `vote_ends_at <= now` |
| Outing completion | `complete-outings.job.ts` | Moves due confirmed outings to `past` |
| Notification worker | `notification-worker.job.ts` | Claims `notification_events`, delivers via channels |
| Media cleanup | `media-cleanup.job.ts` | Removes expired pending upload intents and failed assets (storage object and row) |
| Notification retention | `notification-worker.job.ts` | Purges invalid FCM registrations |
| Meetup expiry | `MeetupSessionRepository.cleanupExpired()` | Periodic expiry and cleanup |
| Account deletion | `account-deletion.job.ts` | Retries deferred provider cleanup |
| Catalog listener | `catalog-notifications.ts` | Listens for catalog changes and refreshes process state |
| Places API | [Compact discovery](architecture/PLACES_ARCHITECTURE.md) | PostGIS, revision-scoped cells and account history. Publishing to R2 is retired. |

The API process owns these background components. Keep application startup and migration rollout separate.

The dependency report keeps separate R2 private and public media checks. No worker probes catalogue objects. [API release and recovery](deployment/PLACES_API_CUTOVER.md)

## Routing service boundary

Smart Meetup uses PostGIS for geographic search and ranking.

## 13. Notifications

- Fan-out helpers: `outing-notifier.ts`, `notification-publisher.ts`
- Channels: `PushChannel`, `WhatsAppChannel`
- Outbox tables: `notification_events`, `notification_delivery_logs`
- In-app: `notifications` with unique `event_key`
- Invitation decisions and ready group Smart Meetup results carry detailed display types through existing outbox event families. `resolvePush` revalidates eligibility before delivery. [Notification mappings](NOTIFICATIONS.md#android-notification-icons)

## 14. File / image storage

Object storage is Cloudflare R2 behind the `MediaStorageAdapter` interface in `services/media/`:

- `config/media.ts` resolves the provider from env: valid `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET_NAME` → `r2`; otherwise `mock` for local development. Switching providers is env-only.
- `r2-storage.adapter.ts` uses `@aws-sdk/client-s3` + `@aws-sdk/s3-request-presigner` (R2 S3-compatible endpoint). `mock-storage.adapter.ts` keeps bytes in memory and backs the dev-only upload/download routes.
- `media.service.ts` issues a short-lived PUT for the private staging object. On confirm, the backend reads and validates the image, transforms it, writes a server-owned delivery key and marks the asset ready.
- `media-access.ts` holds upload and view policy. Public `place` media may resolve through `R2_PUBLIC_BASE_URL`; private media always uses signed GET URLs.
- PostgreSQL stores object references and metadata. Clients upload directly to R2 in R2 mode. The confirmation worker reads the staged bytes for image validation and processing. The development mock transports bytes through Express.
- Entity use cases accept `media://<uuid>` alongside legacy http(s) URLs and link the asset after create/update. Existing default covers remain untouched.
- `jobs/media-cleanup.job.ts` reaps abandoned pending intents and failed assets.

Production startup requires R2 credentials, the private bucket and matching expected resource identifiers. Serving public catalog assets over a CDN additionally requires a separate public bucket and an HTTPS `R2_PUBLIC_BASE_URL`. Refer to the [environment guide](development/ENVIRONMENT_CONFIGURATION.md) for settings and [API contracts](API_CONTRACTS.md#media--apimedia) for client delivery.

## 15. Logging / env

- HTTP, startup, job and dependency diagnostics use the shared Pino structured logger in [monitoring/logger.ts](../backend/src/monitoring/logger.ts). Monitor liveness, readiness and optional protected metrics separately.
- [Root environment profiles](development/ENVIRONMENT_CONFIGURATION.md) select the API, database, Firebase and R2 settings. Production validates its resource targets and keeps readiness unavailable when the private bucket is unreachable.
- OpenAPI at `/api-docs` and JSON at `/api-docs/openapi.json` in development and test, generated by `config/swagger.ts`.

## 16. Response conventions

Success typically `{ success: true, data }`. Create often `201`. Errors `{ success: false, message, ... }` via middleware.

## 17. Testing

Under `backend/tests/` — notably `outing-lifecycle.test.ts`, `resource-authz.test.ts`, `voting-concurrency.test.ts`. Prefer extending these for lifecycle regressions.

## Related

- [`API_CONTRACTS.md`](API_CONTRACTS.md)
- [`DATABASE_ARCHITECTURE.md`](DATABASE_ARCHITECTURE.md)
- [`AUTHENTICATION_AND_AUTHORIZATION.md`](AUTHENTICATION_AND_AUTHORIZATION.md)

The places datasource uses `services/places/nearby-search-bounds.ts` to select geographic candidates, including searches near a pole or the date line. PostgreSQL applies the final distance and category filters.

### Geocoding provider configuration

Geocoding is disabled by default. Set `GEOCODING_PROVIDER=pelias` and `GEOCODING_BASE_URL` to the HTTPS base URL of a Pelias-compatible service that supports autocomplete and reverse lookup. Set `GEOCODING_ATTRIBUTION` to the operator-required credit and `GEOCODING_API_KEY` only when required. Keep that key server-side, scope it to these APIs and restrict it by server egress IP where supported. The authenticated endpoint enforces a process-wide `GEOCODING_REQUESTS_PER_MINUTE` budget (default 60). Set an aggregate limit at the gateway when running several replicas. Requests time out after five seconds and disconnects abort upstream fetches.

Set `GEOCODING_CACHE_SECONDS` only if the provider permits it (0 by default, max 300). Verify that the operator permits selection metadata to be persisted with outings and displayed on the OSM map. Do not configure the public Nominatim endpoint. Verify upstream Arabic label coverage and required attribution with the configured provider before enabling it.

### Outing RSVP, venue, arrivals, and chat

Attendance uses a PostgreSQL conflict update on the existing outing/user key. A duplicate state preserves its timestamp. Explicit creator venue confirmation uses the same row lock and winning-option persistence as automatic resolution. Actual Attendance validates the authenticated current participant’s fresh GPS fix against the confirmed venue. The arrival table stores the first valid timestamp, GPS method, distance and accuracy. A committed arrival invalidates the roster for current participants over authenticated Socket.IO user rooms. Chat repositories attach a narrow sender projection to history and send results. Cursor paging uses the existing outing, timestamp and ID index.


## Chat mentions and reconnect reconciliation — 2026-11-11

`services/chat/chat-mentions.ts` validates stable inline mention IDs against chat participation (creator, group members, pending/accepted outing guests), canonicalizes labels from Neon, and enforces the 2000-character stored-text limit. Send retries reuse committed text and IDs. Mention and ordinary chat recipients share `chat_message:<messageId>:<recipientId>` notification keys, with one distinct body per recipient and no self-notifications.

`realtime/data-changes.ts` retains up to 512 invalidations for ten minutes in the existing single Node process. Authenticated `data:reconcile` returns only the caller's missed invalidations plus a cursor. Restart, expiry or an invalid cursor requests stale-cache reconciliation. This buffer is not durable application storage; PostgreSQL remains authoritative. Notification fan-out and read mutations emit inbox invalidations after persistence.


## Centralized session transport — 2026-11-11

`group.gateway.ts` adds authorized group join/leave to the existing `attachRealtime` server. It does not instantiate another server. User-room assignment uses the verified Firebase UID; outing authorization retains `assertChatParticipant`; group authorization uses `assertGroupMember`. Domain mutations continue to publish only after their awaited persistence/transaction resolves. Attendance now emits a complete committed row to its narrower attendance-authorized audience before the follow-up roster read. Chat read receipts, like messages, filter current recipients rather than trusting old room membership.

`data-changes.ts` keeps the existing bounded, process-local journal (512 events / ten minutes); replay entries carry their original sequence. It replays identifiers for attendance rather than historical rows, requiring REST authorization after a reconnect. This is best-effort post-commit publication, not a transactional event outbox. See [event matrix and tests](audit/CENTRALIZED_REALTIME_SYNC.md).

## Password recovery — 2026-11-11

The auth router exposes start/verify/reset and can be constructed with a controller for HTTP integration fixtures. `AuthController` delegates to `PasswordRecoveryUseCase`; `PasswordRecoveryRepository` persists opaque-secret digests and shared rate limits through Prisma. `FirebasePhoneIdentity.verifyRecoveryProof` extends the existing phone-proof validation with the sign-in time without changing `verifyProof`'s existing signup/sync return contract. Grant consumption plus compare-and-update of the existing password run in one transaction. No Firebase user creation, credential transfer, session issuance or Neon profile provisioning occurs in the recovery use case.

Recovery limits are PostgreSQL upserts and apply across workers/restarts. V2 provides recovery digests and rate-limit tables. Port the recovery repository and verify expiry, replay protection and atomic writes before release. Only expired security state is opportunistically cleaned, with replay markers retained past proof acceptance. Verification uses the real router/use cases/repository/bcrypt and a disposable schema via HTTP/OpenAPI; the Firebase SDK boundary is controlled. See [report](audit/PASSWORD_RECOVERY_REPORT.md).

## Confirmed API fixes — 2026-11-13

The existing layered architecture and route mounts are preserved. Shared middleware applies a bounded 300 requests/IP/minute limit only to `/api`; stricter auth limits stay in their router. The existing Swagger UI initializer exposes the generated spec; no endpoint was added. Invocation headers Idempotency-Key and If-Match are allowed by CORS for existing draft endpoints. Malformed headers return the standard 400 error envelope.

Invitation decisions lock the row and accept membership in the same transaction, while verified-phone claiming only links inbox identity. General outing reads use outing-access, with chat checks retained for chat. Draft create retries use the existing UUID and updates/deletes lock and compare the existing updated_at. Notifications use bounded, per-user cursor reads. Existing curator guards, safe user summaries and creator lifecycle rules are retained. No production schema migration, alternate database, new role system or chat-media endpoint was introduced. See the current implementation/OpenAPI report for runtime limits.

## Phase 2 group roster projection — 2026-11-13

The existing members route/controller/use case/repository/datasource chain also returns group-scoped invitation history. ListGroupMembersUseCase still requires active group membership; GroupDatasource reads active members and persisted invitation rows in its existing repeatable-read snapshot. It projects linked and unlinked pending invitations separately from active membership and includes inviter/invitee display names for history. The additive response is documented in Swagger; no schema migration, new endpoint, worker, notification or realtime protocol was introduced.


## Phase 3 atomic ballots — 2026-11-14

The existing outing voting router/controller now exposes PUT /api/outings/:id/votes through ReplaceBallotUseCase. An outing-row lock serializes full selection replacement with resolution; eligible members, candidate ownership and deadline are checked before writes. Existing datasource POST/DELETE vote writers share the same lock and closure guard. Resolution/tie RNG stays in the existing service; notification/invalidation publication is post-commit. No new transport or database abstraction is introduced. Prisma expands outing_votes uniqueness to include option_id. HTTP-only OpenAPI verification uses disposable schemas and a controlled Firebase verifier; deployment uses the normal Prisma migration history.


## Create deadline validation — 2026-11-14

Existing create validation and CreateOutingUseCase share services/outings/voting-deadline.ts. It resolves either an explicit instant or a server-relative duration, rejects nonfuture timestamps and timestamps at/after scheduled_at, and validates duration metadata in 1–168 hours. The use case checks before work and again at persistence, protecting direct callers and elapsed preparation time. Existing create/draft/update duration validators and OpenAPI bounds match the database range. No new controller, endpoint, table or column is added.


## Complete RSVP read roster — 2026-11-14

ListAttendanceUseCase merges persisted responses with the existing accepted-participant definition and phone-free profiles from outing-participants.ts. Missing RSVP rows yield a read-only no_response view, leaving GET free of writes. Controller summaries count it explicitly. Existing upsert persistence, creator Going enforcement and post-write realtime events remain unchanged. No new database enum/table/column is required.


## Phase 5 chat mutations — 2026-11-14

The existing outing chat router validates PATCH/DELETE message operations. ChatController delegates to MutateMessageUseCase, which checks participant, open window and sender ownership, canonicalizes edited mentions, then persists through ChatRepository/ChatDatasource before using the existing participant-filtered `emitOutingMessage`. Deletion is an empty-text tombstone to preserve retry idempotency and cursors. Editing checks sent_at + 60 seconds in the use case and atomic updateMany predicate; expiration returns MESSAGE_EDIT_WINDOW_EXPIRED. Delete has no edit-age restriction. No schema, Socket.IO room/event or Firebase-token changes. The shared chat access guard now enforces scheduled_at + two hours as well as past/cancelled status. PushChannel adds only the matching APNs chat-action category; worker/token handling and delivery retries remain unchanged.


## Durable system push extension — 2026-11-14

NotificationStateUseCase extends the existing notification repository/datasource for summary/preferences/current system display; the controller stays an HTTP adapter. persistNotifications and group/outing event helpers are reused inside existing mutation transactions. PushChannel revalidates current audience/state/content/preferences and sends through Firebase Admin after commit. Silent read/edit/delete/invitation controls use the existing outbox without adding inbox history spam.

The existing interval notification worker now enqueues paged due reminders, claims/reclaims delivery leases, logs attempts, backs off bounded retries and drains on shutdown. Successful token IDs in delivery-log JSON prevent partial-multicast resend to already-delivered devices. No Redis queue or Firebase application database is introduced. WhatsApp channel and service implementations are unchanged. Existing realtime invalidations publish after commit and drive the same Flutter coordinator; notification creation never calls FCM inside the business transaction.

Notification rollout compatibility: the existing token registration accepts notificationVersion=2 from updated clients; existing Android registrations default to 1 and retain OS-visible delivery. The additive migration includes this token capability field alongside inbox metadata and user preferences.


## Places import and catalog — 2026-11-14

The existing places route remains canonical. `catalog.controller` → `CatalogUseCase` → `CatalogRepository` → `CatalogDatasource` adds bounded parameterized PostgreSQL filtering, pagination and taxonomy. Existing create/update routes support category/vibes and lifecycle fields through the place datasource; curator updates mark records manually managed. Delete archives instead of cascading user references. Existing nearby reads exclude unavailable places.

`services/places/places-sync.ts` re-exports the single ingestion service. Its nationwide CLI uses the shared Egyptian governorate registry and v3 artifacts produced by `scripts/places_sources.py`. PostGIS validates polygon geometry and exact area assignment. The service normalizes, classifies and matches physical places through existing V2 tables. Each batch atomically persists changes, provenance, diagnostics and checkpoints under a fenced lease. Dry runs use read-only transactions. The opt-in schedule runs as an independent CLI process and is disabled by default. [Place catalog runbook](development/PLACE_CATALOG.md)

`catalog-notifications.ts` publishes transactional PostgreSQL NOTIFY and maintains one direct LISTEN session per API process. It forwards public revision invalidations through the existing Socket.IO connection, including CLI imports and multiple API instances; reconnect revision reads repair missed signals. Listener reconnect timers only recover transport, never schedule imports. Existing chat/group replay remains process-local. Operations: [Places Management](audit/PLACES_MANAGEMENT.md).

PostgreSQL triggers record changes. The [compact API](audit/PLACES_API_CUTOVER.md) reads the current catalogue revision and serves cells, national search and nearby membership changes. The separate authenticated history endpoint recomputes participation and arrival evidence. Existing change feeds remain available. Legacy publication fields are null.


## Saved place cards and filter — 2026-11-14

The existing saved-place list datasource includes related place/category/vibe data in one Prisma query, avoiding a request per saved item. Existing saved-place routes, authentication and per-user ownership remain unchanged.


## Sole-owner deletion guard — 2026-11-14

DeleteGroupUseCase threads callerUid through the existing group repository to GroupDatasource.delete. Within the existing transaction/group row lock the datasource rechecks caller owner membership and requires exactly one active member, then applies the existing no-outings guard. Concurrent invited membership activation uses the same group lock. No endpoint, schema or migration is added; Swagger documents the additional 409 condition. Notification preference persistence and delivery filtering retain the existing NotificationStateUseCase/repository/resolvePush path.


## Phase 7 verification tooling — 2026-11-15

`backend/scripts/phase7-openapi-verification.ts` imports the existing Express app without server/jobs/Socket.IO startup, binds a temporary localhost listener, verifies served Swagger and all documented protected API missing/malformed-token boundaries, and closes resources. Its process overrides DATABASE_URL with an unreachable localhost target and disables development keepalive via NODE_ENV=production. It loads the existing configured auth adapter but supplies no authenticated account fixture. No application data query/write or deployment is needed.

The existing `validate-api-docs.ts` checks every JSON application route against OpenAPI. In mock-media configuration it additionally asserts the exact presence of PUT mock-upload and GET mock-download binary-storage transports before excluding those two from application-contract parity; R2 configuration permits neither exclusion. All other undocumented routes still fail. This corrects the audit tool, not application routing or API behavior.

## On-demand client cleanup — 2026-11-15

Chat/group gateways keep only pending join intent per socket/resource. Leave invalidates it synchronously; disconnect clears the intent map. Authorization completion checks connected state and the current intent before joining/acknowledging, preventing a late query from resurrecting a closed room. The installed Socket.IO disconnect implementation leaves all rooms and removes the socket from its namespace/client automatically; no per-client polling or extra worker is introduced. Chat read fan-out returns before the participant query when the outing room has no connected viewers; current participant authorization remains enforced whenever viewers exist. Existing verified-token handshake, audience filtering, REST persistence and single-process topology remain unchanged. [Served Swagger evidence](audit/SOCKET_LIFECYCLE_OPENAPI_RESULTS.json) verifies HTTP compatibility/authentication boundaries only, not these socket races.


## Multi-branch places — 2026-11-15

V2 catalog rules and provenance are maintained in the [database architecture](DATABASE_ARCHITECTURE.md). Preserve place identity and provider attribution within V2. Historical place IDs need cache invalidation when the catalog generation changes.
GET /api/places accepts brand_id; GET /api/place-brands/:id and /:id/branches expose metadata and paginated physical branches. Nearby and detail DTOs carry brand/branch metadata. Flutter reuses catalog Provider/repository/cache queries for explicit branch selection; map pins and outing payloads retain physical IDs and coordinates. No category/vibe defaults are inherited. Existing manual import operation is retained; no weekly scheduler is restored.

Verification: ten requested scenarios passed through served Swagger/HTTP against local PostgreSQL/WASM, migration applied twice, 15 catalog logic tests passed, TypeScript and Prisma validation passed. Targeted Dart analysis has no errors/warnings and three existing style infos. Flutter runtime, themes/locales/sizes/input states and device/realtime behavior were not exercised. See audit/PLACE_BRANCHES_OPENAPI_RESULTS.json and audit/PLACE_BRANCHES_MIGRATION_DEPLOYMENT.json for deployment status.


## Location voting round extension — 2026-11-15

Existing voting routes/controllers/use cases and `OutingDataSource` now scope ballots/results to the authoritative round. `startRevote` joins the existing vote-resolution service; validation uses existing Zod/error middleware. Row locks and database constraints serialize closure, ballots, random/revote and cancellation. Notification producers persist with the state transaction; delivery retries remain in the existing outbox worker. Legacy route names remain supported. See [contract](API_CONTRACTS.md#location-tierevote-contract--2026-11-15) and [HTTP evidence](audit/LOCATION_TIE_OPENAPI_RESULTS.json).

Outing updates check venue and deadline locks after acquiring the same row lock used for resolution. Named Socket.IO voting events read the current outing revision and its round in one database statement. Generic outing invalidations continue to use the existing account-scoped sync path.

## Request observability

Express installs one completion recorder before CORS and parsing. AsyncLocalStorage associates measured Prisma Client operations and selected service, authorization and external spans. Prisma engine events aggregate SQL counts and timings. Pino sends structured JSON in production and pretty output in development. Health/readiness use a shared lightweight probe. Protected metrics, route inventory and the optional Prometheus/Grafana profile are described in the [operator guide](development/OBSERVABILITY.md).
## Production operations

See [Public backend deployment](development/PRODUCTION_DEPLOYMENT.md) for independent startup and migration commands, proxy trust, media storage isolation and health checks.

## Saved Locations

The authenticated users router mounts `/me/saved-locations` and `/me/default-starting-location` ahead of the dynamic profile route. The controller passes the verified UID and Zod-validated request to focused use cases, an ownership-scoped repository and the Prisma datasource. It returns explicit projections with private no-store headers. Default writes validate the owned source and upsert the one preference row inside a transaction. Parent deletions cascade at the database. `EffectiveStartingLocationResolver.resolveForOwner` serves the verified owner context and reads the current source without a server cache.

Location responses derive `is_default` from the existing default relation. The effective lookup projects marker type and catalog reference from the selected source. A bookmark resolves through the existing catalog association. Personal marker data stays on the authenticated users routes.

Saved-location writes can set the owner's default in the same transaction. Stable create IDs and guarded edits support retries through the existing routes. Edit replay checks the last accepted client edit ID and rejects writes when the server record has changed since the editor loaded.

## Calculated travel times

The caller's private route and departure estimates require routing authorization. The server compares available Valhalla road routes by duration. No account, bookmark, saved point or outing stores a preferred mode.

## Smart Meetup location privacy

`LocationPrivacyPolicy` owns consent validity and the shared district projection. Authenticated controllers pass owner settings to the location privacy use cases and shared area requests to `LocationUsageAuthorizationService`. The Prisma repository locks the necessary users, group and membership rows and reads the selected source with narrow projections. Private labels and addresses stay in the owner API.

Calculation code uses `ResolveAuthorizedStartingLocationUseCase` or the service's batch entry point and retains only the coordinate-free authorization. Publication, result and cache reads, and reminder work use `withCurrentAuthorization` at consumption time. The callback runs inside the guarded transaction. The current implementation supplies these boundaries for a future planner.

## Group Smart Meetup

`SmartMeetupRealtimeService` registers an authorized session room on the existing transport. `MeetupEventPublisher` delivers its event type through an internal channel of the existing notification outbox worker. It checks the current audience and version before delivery and skips superseded input versions. The existing calculation invalidation service, session mutations and database triggers share the same outbox transaction boundary.

The search expands a common geographic area around members' default **My Locations** (`saved_locations`) entries. The ranking service orders eligible branches by geographic burden and fairness. Group exclusions and per-location `private` privacy modes remain enforced without requiring a separate Smart Meetup consent gate or `starting_location_overrides` row.

The candidate filter combines administrative joins and the GiST-indexed place point with an exact geography distance check. Optional catalog priorities use Bayesian ratings and budget levels. Each branch remains a distinct candidate.

Incremental discovery reserves and publishes each batch under the session row lock. PostGIS candidate discovery and geographic ranking run outside that transaction. Publication revalidates the actor, input version, lease, venue eligibility and coordinates. A cancelled, expired or superseded reservation cannot publish. An expired lease allows recovery after interruption. Current members read the same persisted branch order. The worker publishes a batch-ready event with IDs and counts for group members to reconcile through REST.

The standalone use cases check creator ownership before reading or mutating guest rows. Mutations reserve the next input version on the session before touching participants. This serializes competing guest edits and keeps the count limit and returned snapshot consistent. Both session types resolve through the shared workflow and coordinator.

`ValidateMeetupSelectionService` reuses that workflow and the current-result reader inside the outing creation transaction after the existing creator-key lookup. It verifies source scope, current membership or Quick Meetup ownership, current published attempt, and catalog eligibility. The datasource copies canonical venue fields into the existing snapshot columns and commits the usual outing, options and creator RSVP together.

## Context-specific planning inputs

The starting-location override controller delegates to set, get-effective and clear use cases for outing contexts. For Group Smart Meetup, `ContextStartingLocationResolver` resolves each non-excluded member's default **My Locations** (`saved_locations`) entry directly (recovering the earliest valid non-private saved location if the default pointer is missing/invalid; explicit `private` defaults fail closed) without requiring a separate consent gate or `starting_location_overrides` record. Database function `v2_routing_allowed(participant)` enforces the same rule while honoring group exclusions and per-location privacy modes. Database triggers invalidate versions and handle lifecycle and access revocation across write paths, and `publishMeetupLocationChange` notifies all active group meetup sessions for the user's memberships.

Meetup preference read, update and reset use cases reuse the session workflow and authorization. A change locks and increments the session's input version before replacing preference rows, clears the old calculation state and prepares the current version in the same transaction. The catalog candidate service takes a shortlist of place IDs and returns hard-filtered candidates with rating and price evidence. Ranking consumes candidates and geodesic distances before publication.


## Place ratings and reviews

The Places router mounts the ratings, review, report, block, and moderation operations. The review controller adapts requests to use cases and repositories. Ownership comes from the authenticated UID. The statistics repository batches aggregate hydration for saved places, recommendations, and voting DTOs. Recommendation sampling keeps its existing cache and reads statistics after retrieving the sample. Dedicated per-account write budgets protect ratings and review safety actions alongside the shared request limiter. Moderation uses its own server allowlist.

`BayesianRatingService` provides the validated prior configuration and reusable PostgreSQL statistics and score expressions for catalog ranking and future Smart Meetup venue scoring. Catalog result hydration reads rating statistics in the ranking statement and reuses the same public DTO mapper as saved places, recommendations and voting. One global aggregate pass and set-based joins produce each ranked page. Ranked cursors carry an internal sort key and version, and ranked responses bypass shared caching.


## Personal route preview boundary

The meetup and outing route use cases prepare the caller's own effective inputs and validate the current destination in a transaction. RoutePreviewAuthorizationPolicy delegates to the contextual starting-location use case. The configured provider runs after that transaction. `RouteService` requests the caller’s geometry through `RoutingProvider`. `TravelMatrixService` groups by routing profile and batches missing origin-destination cells. `RoutingHealthService` verifies graph identity, enabled operations and transit tiles. The adapter owns costing names, payloads, parsing and unit conversion. `RoutingCacheService` reuses measurements within a bounded, account-scoped in-memory TTL. Routes are never written to Neon. The adapter bounds concurrent requests and response bytes, batches matrix pairs, and gates internal expansion behind an independent switch. [Valhalla runbook](development/VALHALLA_ROUTING.md)


## Location request and departure reminder use cases

The request use case locks the sender and recipient in stable order, evaluates the group policy and checks the existing outbox for cooldown and rate history. Both writes reuse `persistNotifications` in that transaction. Push resolution reuses the policy before sending.

Departure preferences and explicit scheduling use the outing's existing access and starting-location resolver. The scheduling use case accepts a trusted backend estimate source through its internal contract. The HTTP composition currently leaves that source unconfigured. No personalized job poller is registered.


## Group activity projection

The group listing datasource loads all requested memberships with one set-based activity projection. The query looks up unread chat ranges with the existing cursor and joins each eligible outing to its current voting round and caller receipt. Outing lifecycle publishers and chat use cases reuse the authenticated invalidation journal. Read and view writes run through authenticated REST transactions. [API contract](API_CONTRACTS.md#group-activity-counters-and-receipts)

## Outing chat voice notes — 2026-12-29

- `src/services/media/audio-validation.ts` validates allowed chat audio MIME types (`audio/mp4`, `audio/m4a`, `audio/aac`, `audio/mpeg`, `audio/ogg`, `audio/webm`), enforces `5 MB` max size (`MAX_CHAT_AUDIO_BYTES`), and verifies container/header magic bytes (`ftyp`, ADTS, `OggS`, WebM EBML, `ID3`/MP3 frame sync).
- `src/datasources/media/media.datasource.ts` includes `chat_messages_via_audio_media_id` so linked voice notes derive `outing_id` for participant-only signed delivery and block deletion while referenced by any chat message.
- `src/realtime/chat.gateway.ts` registers `outing:recording` (ephemeral server-derived presence with `500 ms` start throttle and automatic stop on `leave`/`disconnect`/`send_voice`) and `outing:send_voice` (persisted via `SendMessageUseCase` with idempotent `clientMessageId`, keeping REST `POST /api/outings/:outingId/messages` as canonical fallback).
- Android notification delivery (PR #3, `709867e5`) partitions FCM multicast batches between `yalla_*_v2` (`renderer_version >= 3`) and `yalla_*_v1` channels with `android.notification.priority: "high"`, allows `sent` `departure_reminder` revalidation in foreground `systemPayload`, and gates `outing_invite` on `invitationNotifications`.

