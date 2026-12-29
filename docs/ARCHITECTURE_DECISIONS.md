# Yalla 5roga — Architecture Decision Records

| Metadata | Value |
|----------|-------|
| Last verified | 2026-11-07 |
| Documentation version | 1.0.0 |
| Rule | Only verified or explicitly approved decisions. No fictional ADRs. |

---

## ADR-001: Provider / ChangeNotifier for Flutter state

- **Status:** Accepted
- **Context:** Flutter app needs predictable feature state without introducing an undocumented second state framework as primary.
- **Decision:** Use `provider` + `ChangeNotifier` for app and feature state (`AuthProvider`, `OutingsProvider`, …).
- **Alternatives considered:** Bloc/Riverpod as primary (not adopted).
- **Consequences:** New features should expose ChangeNotifiers; GetX is limited to navigation/snackbars, not primary app state.

## ADR-002: Feature-first Clean Architecture (Flutter)

- **Status:** Accepted
- **Context:** Multiple domains (auth, groups, outings, chat, discover).
- **Decision:** `features/<name>/{data,domain,presentation}` + shared `core/`.
- **Consequences:** UI → Provider → Repository → DataSource; presentation must not import Dio/Firebase.

## ADR-003: Express + TypeScript backend

- **Status:** Accepted
- **Context:** Need REST API for mobile.
- **Decision:** Node.js Express TypeScript with routes/controllers/use cases.
- **Consequences:** Prefer extending use cases over ad-hoc route logic.

## ADR-004: Prisma + Neon PostgreSQL as application source of truth

- **Status:** Accepted
- **Context:** Need relational integrity for votes, membership, lifecycle.
- **Decision:** Database V2 in Neon, defined by `backend/prisma/schema.prisma` and deployed migration SQL. See ADR-027.
- **Consequences:** Firebase is not the app DB. Schema changes require migrations + `DATABASE_ARCHITECTURE.md` updates.

## ADR-005: Firebase Authentication only for identity

- **Status:** Accepted
- **Context:** Phone/password app access, Firebase identity, and stable account relationships.
- **Decision:** Firebase Auth for identity (UID + ID tokens) only; Neon is the sole application data store. Phone/password signup retains the phone OTP-verified Firebase UID after backend verification of its ID token. Firebase's phone credential is identity proof; application profiles and `password_hash` remain in Neon. Backend accepts verified Firebase phone OTP ID tokens and mints custom-token sessions for phone/password. Both keep the same Firebase UID. Legacy bare-UID accounts keep their IDs and can bind an unused OTP phone credential only after fresh server-verified OTP proof; registered identities are never merged. Retain the Firebase UID primary key for stable relations. PostgreSQL enforces E.164, uniqueness and NOT NULL on the phone lookup key so a phone change leaves existing relationships intact.
- **Consequences:** All protected routes use `authMiddleware`; user rows keyed by Firebase UID. Do not use Firestore/Realtime DB (or Firebase Auth profile fields) as the app database.

## ADR-006: Backend authority for voting lifecycle

- **Status:** Accepted (product-approved)
- **Context:** Clients must not invent winners or close polls unilaterally.
- **Decision:** Vote upsert, early close, deadline job, unique winner, tie-break RNG, zero-vote cancel run on backend (`vote-resolution.ts`). Flutter only displays server results/animations.
- **Consequences:** No client `finalize` flag as source of truth.

## ADR-007: One active vote per user (DB enforced)

- **Status:** Superseded by ADR-021 (owner-approved multi-location ballots, 2026-11-14)
- **Context:** Prevent duplicate ballots.
- **Decision:** `outing_votes` PK `(outing_id, user_id)`; changes upsert.
- **Consequences:** Candidate changes clear votes in transactions.

## ADR-008: Attendance independent of voting

- **Status:** Accepted (product-approved)
- **Context:** RSVP must not skew place tallies.
- **Decision:** Separate `outing_attendance` table/enums; eligibility ignores attendance.
- **Consequences:** UI must not gate voting on attendance.

## ADR-009: Notification outbox worker

- **Status:** Accepted, with V2 persistence as defined by ADR-027
- **Context:** Reliable async delivery for push/WhatsApp.
- **Decision:** Persist `notification_events`; in-process worker dispatches channels; idempotent `event_key`.
- **Alternatives considered:** Inline send only (insufficient for retries).
- **Consequences:** Do not claim push delivered solely because an in-app row exists.

## ADR-010: Manual Flutter DI

- **Status:** Accepted
- **Context:** Explicit wiring preferred over service locator.
- **Decision:** `AppDependencies.create()` + `RepositoryFactory`.
- **Consequences:** New providers registered in DI and `App`.

## ADR-011: HTTP chat (no WebSocket)

- **Status:** Superseded by ADR-013
- **Context:** Outing chat needed; realtime infra not introduced.
- **Decision:** REST list/send/read under `/api/outings/:outingId/messages` and `/read` (outing sub-resource; previously `/api/chat`).
- **Consequences:** Polling/refresh UX; do not document SignalR/WebSockets as implemented.

## ADR-012: Images as URL strings

- **Status:** Superseded by ADR-017 (2026-11-12). Historical context: no verified object-storage pipeline existed when this ADR was written.
- **Context:** No verified object-storage pipeline in-repo.
- **Decision:** Persist URL fields only.
- **Consequences:** Image fields remain strings; ADR-017 adds a stable reference scheme and an object-storage pipeline without changing the column types.

## ADR-013: Hybrid REST + Socket.IO outing chat

- **Status:** Accepted (current)
- **Context:** ADR-011 HTTP chat lacked live delivery; product approved Socket.IO after audit.
- **Decision:**
  - REST remains the canonical write/history/read path (`POST/GET …/messages`, `PATCH …/read`).
  - Socket.IO (same HTTP server, path `/socket.io`) delivers `outing:message` / `outing:read` to room `outing:{outingId}` after successful persistence.
  - Handshake auth = Firebase ID token (`auth.token`); identity is `decoded.uid` only.
  - `outing:join` requires server-side `assertChatParticipant`; never trust client room claims or sender IDs.
  - Flutter uses `socket_io_client` for delivery; sends via existing REST; dedupes by message `id`; recovers gaps with REST on reconnect.
  - No Redis adapter while the API remains a single long-lived Node process (current hosting). Multi-instance sticky sessions would need a new ADR.
- **Consequences:** Real-time UX without duplicate persistence; serverless hosts that cannot keep WebSockets are incompatible without topology change. Supersedes ADR-011.

---

## ADR-014: Offline snapshots and scoped realtime invalidation

- **Status:** Accepted (2026-11-11, requested offline-first workflow)
- **Decision:** Reuse SharedPreferences for bounded account/backend-scoped JSON snapshots and the existing chat cache. Cache hydration precedes authenticated REST catch-up. PostgreSQL remains authoritative; sockets deliver invalidations or canonical chat messages. One app-scoped `AppSyncProvider` owns network, lifecycle and socket recovery listeners.
- **Replay policy:** Only durable chat sends use the chat outbox (form-draft recovery uses the separate existing draft cache, per ADR-019), with a stable client UUID and existing PostgreSQL uniqueness over outing/sender/client UUID. Server authorization and chat-state checks remain enforced. Votes, attendance, GPS, invitations, membership, account/security changes, deletes and lifecycle commands require online success.
- **Consequences:** No new dependency, database or write route. No OS background worker or durable server event log. Resume/reconnect repairs lists and open details using REST. Preferences are bounded and unencrypted; logout purges the previous account's snapshots, chat cache and sends. ADR-013's single-process Socket.IO restriction remains.

When superseding a decision, mark the old ADR **Superseded** and add a new one — do not silently rewrite history.


## ADR-015: Stable inline mentions and bounded invalidation replay

- **Status:** Accepted (2026-11-11, owner-requested mention/realtime work).
- **Decision:** Extend ADR-013/014 using the same REST text field, Socket.IO connection, Provider coordinator, and offline send queue. Store mention IDs in URI-encoded inline text tokens and canonicalize labels from Neon. Use existing notification event keys and exact-message navigation. Keep a bounded in-memory, per-recipient invalidation replay buffer in the existing single-process deployment; fall back to stale caches and mounted resources when replay cannot cover the gap.
- **Consequences:** No dependency or schema migration. Older clients display raw stable tokens until updated. The buffer expires after ten minutes or 512 global invalidations and resets on backend restart. Multi-instance hosting still requires shared replay/state infrastructure and an ADR. General data refresh is silent and uses profile GET; account sync is limited to restoration/authentication/verified account changes.


## ADR-016: Centralized session synchronization on the existing socket

- **Status:** Accepted (2026-11-11, owner-requested centralized synchronization).
- **Decision:** Extend ADR-013/014/015 with authorized group rooms, a shared typed Flutter change envelope and acknowledged-only replay checkpoints. Reuse one DI-owned socket per signed-in app session. Apply complete attendance/chat rows directly; incomplete group/outing/voting events use targeted authenticated reads, and membership changes revalidate access-dependent lists. Keep REST writes and PostgreSQL business authority unchanged.
- **Consequences:** No dependency or migration. Replay and delivery remain best effort in one Node process. Attendance rows are version-merged; replay contains resource identifiers to recheck current authorization. Durable server publication, shared multi-instance adapters and background execution remain outside this change. See `audit/CENTRALIZED_REALTIME_SYNC.md`.

### ADR-005 clarification: recovery — 2026-11-11

The existing application password authority is Neon bcrypt, as verified in phone/password login and password change. Recovery updates that same credential after fresh server-verified Firebase phone proof; it must not set an unrelated Firebase password. Shared PostgreSQL digests provide five-minute single-use reset grants with atomic consumption/password update and proof replay rejection. Current Firebase phone must match the existing Neon UID/phone; unbound legacy accounts fail closed. Existing signup/sync proof contracts and sessions remain unchanged. This extends the established architecture, with no new password store or identity migration.

## ADR-017: Cloudflare R2 media pipeline with stable `media://` references

- **Status:** Accepted (2026-11-12).
- **Context:** Profile/group/outing/chat images need private, authorization-checked delivery, while place images should be cacheable and public. The app must keep working offline, preserve existing rows/default artwork, and not move binaries into Neon or through the API. Cloudflare credentials are not available yet.
- **Decision:**
  - Object storage is Cloudflare R2 behind a `MediaStorageAdapter`. Provider selection is env-only: complete `R2_*` credentials → `r2`; otherwise an in-memory mock adapter for local development. Real credentials can be added later without code changes.
  - The backend owns upload intents, ownership/purpose/MIME/size checks, HEAD verification before `ready`, signed GET URLs, deletion, and orphan cleanup. Binaries upload directly from Flutter to storage using a presigned PUT.
  - Neon stores only `media_assets` metadata (object key, bucket, MIME, size, visibility, purpose, owner, optional entity links, timestamps). Entity image columns remain `VarChar` strings.
  - Entity image fields accept legacy absolute http(s) URLs or the stable reference `media://<asset-uuid>`. No schema change is required for existing rows/default covers.
  - Visibility is fixed by purpose: `place` → public CDN when `R2_PUBLIC_BASE_URL` is configured; all other purposes → private signed GET URLs. View checks mirror entity participation rules.
  - Flutter caches by stable asset id (`media_public_<id>`, `media_private_<uid>_<id>`), persists delivery-URL metadata per account for offline rendering, revalidates private URLs in the background, and evicts account-scoped state on logout/account switch. Signed URLs never become cache identities.
  - Covers may be uploaded before the entity row exists; attachment authorization is enforced when the create/update persists the reference.
- **Consequences:** No binaries in Neon and backward-compatible APIs. Real deployment still needs the R2 bucket, API token/keys, bucket CORS for direct PUT, and a CDN custom domain; until then the mock provider serves local development and public assets remain `media://` references. Multi-instance API nodes rely on R2 as shared storage; the cleanup job remains in-process.

## ADR-018: Server-configured place catalog curators

- **Status:** Accepted (2026-11-13, Phase 1 security hardening).
- **Context:** Place catalog mutations (place, hours, images, prices) were available to any authenticated user. The product authorization model has no global Admin/Curator role — only group roles and outing owners — so introducing a database role would change product scope and require owner approval.
- **Decision:** Gate every place catalog write behind `requirePlaceCurator`, which compares the verified Bearer UID with the comma-separated server-only `PLACES_CURATOR_UIDS` environment variable. Reads stay unchanged. The allowlist fails closed when missing or empty, and no client or profile field can grant curator status.
- **Consequences:** Ordinary authenticated users receive 403 for catalog writes. Deployment must set `PLACES_CURATOR_UIDS` to operate the catalog; local development can list a developer UID. This can later be replaced by an owner-approved database role without changing route structure.

## ADR-019 — Explicit invitation decisions and bounded recovery (2026-11-13)

- **Status:** Accepted by the owner's confirmed-fixes implementation request; supersedes automatic group invitation acceptance wherever described earlier.
- **Decision:** New group invitations always remain pending until an explicit recipient decision. Firebase-verified identity linking associates inbox rows only. Acceptance transactionally inserts a member with duplicate protection; decline preserves history. Ordinary member creation cannot assign owner.
- **Drafts:** Extend the existing remote/repository/provider/local-cache path, not a second draft service. Reuse draft UUIDs for POST idempotency and existing updated_at for optional If-Match checks under row locks. Persist pending changes and conflict state locally by account/origin. Do not automatically overwrite a newer server copy. Local-only phone-contact selections remain cached because the existing draft schema lacks that field; no schema was invented for this task.
- **Realtime:** Retain the existing **512-entry**, **10-minute** in-memory invalidation journal and authenticated epoch/sequence `data:reconcile`. Invalid/expired/restarted cursors reset provider snapshots through REST. This remains **single-process**, with **no Redis adapter** or durable shared journal. No Redis is added.
- **HTTP:** Reuse Express middleware for a bounded single-process 300 requests/IP/minute API limiter; preserve stricter auth/recovery limits and the consistent error envelope. Do not trust arbitrary proxy headers. Notification reads default to 20 with a maximum of 100 and ownership-filtered opaque cursors.
- **Consequences:** No route or operation-ID rename and no database migration. Live authenticated business acceptance, multi-device draft conflict UI, mobile theme/RTL/responsive checks, and distributed deployment remain unverified. Source/static validation is not runtime proof.


## ADR-020: Modern Social presentation foundation (2026-11-13)

- **Status:** Accepted (owner-approved Phase 1 request).
- **Decision:** Extend the existing Material 3/AppTheme/AppPalette/Responsive foundation with a violet light/dark semantic palette, centralized geometry/type/shadow tokens and existing AppMotion helpers. Keep Cairo/Inter and manual L10n. Arabic is the new-install default; persisted English remains supported.
- **Composition:** Reusable cards accept presentation values, cover widgets and callbacks in core/widgets; feature widgets adapt entities, Provider selections and localized values. Keep existing card constructor contracts, tab indexes and imperative GetX navigation/deep-link handlers. No dependency or state-management pattern is added.
- **Navigation:** Retain the existing lazy mounted tabs and floating pill shell. Use a filled active pill, directional short reveal, reduced-motion handling and exclusion of inactive content from input/focus/semantics/tickers.
- **Scope:** The shared foundation and small adapters only. Feature-screen redesign and broad legacy page decomposition belong to later phases. No runtime/visual approval is inferred from static analysis.


## ADR-021: Atomic multi-location ballots (2026-11-14)

- **Status:** Accepted; owner explicitly approved backend/schema work for multiple votes during Phase 3.
- **Decision:** Expand outing_votes PK to (outing_id, user_id, option_id), preserving rows and existing FKs. PUT /votes replaces a caller’s complete selection under the same outing lock used for lifecycle resolution. Count distinct voters for participation. Keep existing highest-count winner, owner RNG tie-break, zero-vote cancellation and creator-confirmed venue rules.
- **Compatibility:** Existing POST adds a single idempotent selection; DELETE removes one/all. GET voting-state keeps legacy my_option_id and adds my_option_ids/voted_count. Flutter submits all checkbox edits together, avoiding premature early closure after the first selected option.
- **Consequences:** The V2 database ballot model is deployed. A coordinated API/client port is pending. No dependency, Clean Architecture layer, Provider or realtime protocol is replaced. Unsent local checkbox edits reset if the candidate identity/order changes.


## ADR-022: Android data push and authenticated background actions (2026-11-14)

- **Context:** OS-rendered Android FCM notifications bypassed local native actions in background/terminated states. Chat notification enqueue followed message commit, and read receipts did not clear conversation inbox rows.
- **Decision:** Keep existing inbox/outbox/Provider/Dio/Socket.IO architecture; persist inbox/outbox inside business transactions. Send data-only Android FCM and render through the installed local-notification plugin in both main/background Flutter isolates. Reuse existing authenticated chat/read/invitation endpoints, with a centralized account-bound draft/action dispatcher and stable clientMessageId. Use existing outbox JSON delivery logs for per-device success tracking and existing row leases for bounded recovery. Keep APNs normal alerts and WhatsApp services unchanged.
- **Consequences:** Android native background execution, force-stop, battery optimization, notification permission, actions, badges and lock-screen behavior need manual device verification. FCM/silent controls remain best effort; resume repairs state from Neon. Lock-screen previews default hidden and stale/offline message content is redacted. Bounded SharedPreferencesAsync drafts are a convenience store, not backend application authority; logout/account switch removes them. Existing architecture is extended without a new queue or state framework.

Notification rollout compatibility: the existing token registration accepts notificationVersion=2 from updated clients; existing Android registrations default to 1 and retain OS-visible delivery. This was the pre-V2 rollout contract. The port must review token capability handling, metadata projection and V2 user preferences.


## ADR-023: OSM place taxonomy, persistent sync and catalog invalidation (2026-11-14)

**Decision:** Extend the existing Neon places table and APIs with normalized database taxonomy and many-to-many place vibes, retaining the four-value outing enum for backward compatibility. Use administrative OSM areas, stable source identities, complete response validation, explicit lifecycle evidence and an atomic Prisma batch transaction. A fenced PostgreSQL lease coordinates API/CLI workers; a persistent external scheduler and persisted seven-day due gate provide weekly/catch-up execution. No Flutter background process or API-only in-memory cron owns the schedule.

**Communication:** Reuse PostgreSQL transactional NOTIFY/LISTEN to forward public catalog revision invalidations to each API's existing Socket.IO connection. One dedicated direct PG connection per API is required; pooled transaction connections cannot hold LISTEN. Revision checks at reconnect/resume repair missed notifications. This does not replace the existing account-scoped/process-local chat journal or introduce another database/state framework.

**Consequences:** Full imports are all-or-nothing for place lifecycle state; source errors and limited validation never count as missing. Archive referenced places rather than deleting. Manual overrides are serialized and protected. Data-driven Flutter definitions/shared filters avoid enum/dependency changes for future category/vibe entries. Operator must deploy code and enable one external scheduler; systemd is available when HTTP proxy duration limits prevent protected-worker calls. See [operating guide](audit/PLACES_MANAGEMENT.md).


## ADR-024: Shared provider-independent MapLibre vector maps (2026-11-14)

**Context:** Discover and outing creation need one branded, interactive vector renderer with category pins/clusters, while application places remain authoritative in Neon.

**Decision:** Replace flutter_map raster rendering with maplibre_gl. Use OpenFreeMap's OpenMapTiles-compatible public vector service by default, with no API key/account or mandatory paid provider. Centralize the light/dark Arabic/English basemap in YallaMapStyle; accept configurable TileJSON/glyph/attribution URLs and hosted style URLs for self-hosting. Keep existing Provider → repository → datasource → Dio/API data ownership. Render database-only active pins using native clustered GeoJSON and symbol/circle layers. Separate focus from explicit venue selection/creation. Preserve manual geographic pins as an existing custom-location candidate, not catalog data.

**Consequences:** Keep map camera state in the route's catalog provider. Render markers from the installed catalog and keep them available with a local fallback style when basemap initialization fails. MapLibre's native ambient cache stores eligible resources drawn during normal map use. Existing regions retain their resources, and current releases use runtime caching without app-managed region downloads or viewport prefetch queues. The cache budget governs ambient resources and offline coverage varies with recent views, source freshness and eviction. Operators can configure styles, attribution and the cache budget for their provider. [Map architecture](FLUTTER_ARCHITECTURE.md#maps-and-offline-storage) · [OpenFreeMap Terms of Service](https://openfreemap.org/tos/)


## ADR-025: Official free datasets, separate provenance and manual ingestion (2026-11-15)

**Status:** Owner-approved; supersedes ADR-023's Overpass bulk source, single all-catalog transaction and weekly scheduler. The owner explicitly removed weekly synchronization.

**Decision:** Reuse existing catalog/models/APIs and MapLibre/Provider integration. Query official Overture Places GeoParquet through bounded DuckDB; stream the official Geofabrik Egypt PBF with pyosmium and disk-backed node storage. Administrative Cairo/Giza polygons restrict both sources. Read current basic_category/taxonomy, never removed legacy categories. Keep deterministic category/vibe rules in backend services, with provenance and confidence, explicit license allowlists and reusable image-rights checks. No paid Places/inference service is introduced.

Validated chunks commit through Prisma with source-identity upserts, aliases, diagnostics and checkpoints under the existing fenced lease. Immutable checksummed source artifacts support resume; completed chunks survive interruption. Dry-runs make zero database writes. Cross-source matches retain independent evidence and do not overwrite canonical/manual identity metadata. Existing references, manual fields/relations, source notices and unknown business information remain protected. Repeated absence is review evidence only and counts distinct complete releases.

**Consequences:** Python source-reader dependencies are confined to the backend import environment; the API and Flutter architecture remain unchanged. Imports/syncs are explicit manual commands or curator actions. The workflow, service/timer, scheduler-only route and seven-day gate are removed; no in-process timer schedules imports. A lease heartbeat only protects a currently requested run. Unknown prices are nullable and unsupported hours remain raw. See [operations/evidence](audit/PLACES_INGESTION.md).

## ADR-026 — Self-hosted Valhalla road routing (2026-11-29)

Use a digest-pinned Valhalla sidecar on a private backend network and the entire Geofabrik Egypt extract. Retain immutable graph releases with an atomic active selection and a rollback target. The existing application profiles select the private backend origin independently. The existing personal route endpoints keep ownership of authorization and destination resolution. The graph stores road-network data and supports cross-governorate routes. The provider keeps road measurements independent of catalog eligibility and ranking. The API batches private participant origins authorized for routing, exposes only the caller’s rows, and retains results in a bounded graph-versioned memory cache. Transit schedules and departure reminder scheduling have separate application requirements. [Valhalla runbook](development/VALHALLA_ROUTING.md)

Smart Meetup geographic search and transportation follow ADR-028.

## ADR-027 — Database V2 persistence and staged application cutover

- **Status:** Accepted and deployed at the database layer on 2026-12-02. Application synchronization is pending.
- **Decision:** Use the normalized Database V2 schema and PostgreSQL protections as the single persistence contract. Start all forward migrations from the verified single baseline, and preserve its applied checksum. Use the geographic hierarchy, media and provenance relations, scoped outing membership and votes, consent checks, and catalog generation documented in the [database architecture](DATABASE_ARCHITECTURE.md).
- **Scope:** This decision supersedes legacy storage details in ADR-004, ADR-006, ADR-009, ADR-017, ADR-018, ADR-021, ADR-023 and ADR-025 wherever they conflict with V2. Product decisions for identity, delivery consent, ballots, media, auditing and open-data provenance still apply. The PostgreSQL functions now own V2 voting invariants while the backend must authorize and invoke the appropriate transactions.
- **Consequence:** Implement the [application cutover](database-v2/application-impact-report.md) in a separate release. Start compatible code only after staging verification with disposable PostgreSQL/PostGIS.

## ADR-028 — Smart Meetup geographic ranking and personal transportation (2026-12-10)

PostGIS searches consented locations using indexed candidate retrieval and exact geodesic distances. The ranking service orders eligible branches by the distribution of geographic distances and catalog preferences. Incremental discovery preserves committed branch IDs and order during routing outages.

A private endpoint uses Valhalla after the caller opens a place. It rechecks current access, location consent and the selected result. Policy-versioned calculations preserve the legacy routed records. [Search and transportation](development/SMART_MEETUP_SEARCH.md)

## ADR-029 — Durable notification inbox and read replay (2026-12-11)

PostgreSQL records inbox changes in the same transaction as the notification write and assigns consecutive cursors within each account. The existing PostgreSQL listener and authenticated Socket.IO user rooms deliver committed changes. The PostgreSQL journal supports incremental recovery after reconnects or service restarts. It retains routing metadata for synchronization and omits historical notification bodies.

The existing account-scoped SQLite database stores the inbox, tombstones and the pending read queue. The application session owns synchronization, and Provider updates the badge and visible cards after SQLite commits. This extends ADR-014's offline command policy to inbox read receipts and mark-all-read. The existing outbox and FCM worker continue to own native delivery. [Inbox synchronization](NOTIFICATIONS.md#persistent-inbox-synchronization).

## ADR-030 — Private storage and API session policies (2026-12-14)

**Status** — implemented locally with rollout gates. The mobile app keeps Firebase sessions with the SDK, stores its database passphrase in platform-backed storage and migrates private snapshots and queued actions to SQLCipher. The API checks a method-specific session policy and monitors App Check proofs. Business authorization remains at each resource and transaction boundary. Standalone saved-location operations set a transaction-local actor. Database policy activation requires a separate reviewed migration after full-schema rehearsal.

See [security evidence and limits](audit/SECURITY_HARDENING_2026_12.md) and [operation policies](audit/SECURITY_AUTHORIZATION_MATRIX.md).

## ADR-031 — Local Pino logs and Sentry Cloud Developer (2026-12-14)

Pino, Pino HTTP and Pretty own application logs. Docker bounds local retention. The two Sentry Cloud projects receive selected diagnostic summaries, sanitized exceptions and sampled traces. Sentry supplies the OpenTelemetry provider. The existing Flutter error adapter selects one reporter. The API issues support references independently of callers. Keep telemetry separate from domain data, private audit records and application user permissions. See [operations and rollout](development/SENTRY_CLOUD.md).

## ADR-032 — Independent Oracle ARM64 services (2026-12-20)

Compose runs an API and a private Valhalla process in separate containers with independent init, health checks and restart policies. Each service receives only its own read-only host files. Host Nginx owns TLS and directs traffic to one API slot. A second slot can start temporarily during a deployment. A Linux advisory lock serializes background work through shutdown. A constrained host uses replacement with downtime. Router updates interrupt routing while other endpoints remain available. Database changes require a separate release operation. The supervised combined target remains for local device use. See [deployment and rollback](../VPS_DEPLOYMENT.md).

## ADR-033 — Unified Configurable `AppMap` Platform (2026-12-29)

- **Status:** Accepted (current).
- **Context:** Multiple screens consumed `AppMap` with ad-hoc layout wrappers (`ClipRRect`, `SizedBox`) and eagerly initialized optional native layers/listeners even when unused.
- **Decision:** Centralize all map configuration into `AppMap` + `MapConfig` + `MapLayout` (`fullScreen`, `fullWidth`, `fixedSize`, `expandable`, `custom`) + `MapFeatures`/`YallaMapFeatures` (`zoomControls`, `compass`, `scaleIndicator`, `gestures`, `polygons`, `locationTracking`, `loadingIndicator`, plus screen presets). Keep `ml.MapLibreMap` strictly inside `flutter/lib/core/widgets/yalla_map_view.dart`, guard `YallaMapController.attach/detach` by mount owner for safe multi-instance use, and lazily initialize optional overlays (`PersonalRouteMapLayer`, `MapShapesLayer`, connectivity/reachability/entrance/location-tracking listeners) only when enabled.
- **Mandatory rule:** Any new feature requiring a map **MUST** use the centralized `AppMap` widget. Creating independent map implementations outside the shared map module is prohibited unless explicitly approved by the project architecture.
- **Consequences:** Eliminates duplicated map layout/wrapper code, reduces unnecessary native MapLibre layer setup and background subscriptions on preview/picker screens, and ensures one source of truth across all map screens. See [AGENTS.md](../AGENTS.md).
