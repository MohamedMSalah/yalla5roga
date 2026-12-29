# Flutter architecture

Startup now composes encrypted private preferences and a shared SQLCipher database before repositories use offline state. Only theme, locale and onboarding remain in the main UI preferences store. The separate notification service encrypts cached display and reply payloads. See [migration and device acceptance](audit/SECURITY_HARDENING_2026_12.md#mobile-trust-boundary).

The Flutter client uses the versioned Express API for application data, Firebase for identity and messaging, and MapLibre for map rendering. Android and iOS have Firebase startup configuration. Web and desktop builds require additional Firebase platform wiring.

Database V2 backend verification and the Flutter compatibility release have separate acceptance criteria. The cutover and client verification reports record the deployed migration, isolated test and native device evidence. [Database V2 cutover](database-v2/application-impact-report.md) · [Flutter verification](audit/FLUTTER_DATABASE_V2_VERIFICATION.md)

## Device permissions

Discover checks access on activation and resume without requesting a grant. While visible it listens for location service changes, invalidates pending fixes when services turn off and removes the current marker when access is blocked. A user action can request a grant, open the relevant settings screen or retry positioning. Browsing the map remains available. App permissions and device location services have separate entries in Settings. The operating system owns each change. Notification permission changes refresh the switch independently of the account preference. The image picker handles camera and gallery denials only after a source is chosen.

## Startup and architecture

The first gate frame precedes Firebase initialization. Retry shares outstanding Firebase and dependency futures across timeouts. Only failed operations start again. App Check overlaps local startup and proof requests wait for activation. Storage errors keep private data closed and show a localized retry. Android SQLCipher configuration consumes the row returned by secure_delete and verifies both secure deletion and in-memory temporary storage. See the [startup audit](audit/STARTUP_AND_PERFORMANCE_2026_12.md).

`flutter/lib/main.dart` renders a branded startup gate before configuration, Firebase or dependency construction begins. `AppConfig` and Firebase initialization are bounded, and the dependency graph is built under an overall timeout. A configuration error, timeout or plugin failure replaces the gate with a localized retry action instead of leaving the native launch screen visible. `core/di/app_dependencies.dart` wires preferences, the network stack, repositories and providers. It restores the Firebase session and matching cached profile locally, then schedules public catalog recovery after graph construction. `app.dart` installs providers in `MultiProvider` and uses `GetMaterialApp` for imperative GetX navigation. Analytics, Performance and the catalog notification bridge initialize after the first frame. Authenticated push handling waits for the shell. Release APKs require the allowlisted Dart defines from the repository build commands; a build without them reaches the configuration error screen and cannot initialize Firebase.

The Flutter launch screen plays bundled artwork while startup runs. A fast cold launch shows the completed route frame briefly before the handoff, with a deadline for slow image decoding. Reduced motion releases the handoff immediately and shows a still image while initialization continues. The artwork uses sample points and has no dependency on GPS, saved locations or the API.

```mermaid
flowchart LR
    Pages["Pages and widgets"] --> Providers["Provider and ChangeNotifier"]
    Providers --> Domain["Domain repository interfaces"]
    Repositories["Repository implementations"] -. implement .-> Domain
    Repositories --> Sources["Remote and local data sources"]
    Sources --> Client["Dio and ApiClient"]
    Client --> API["Express API"]
    Providers --> Sync["Account-scoped synchronization"]
    Bootstrap["App startup"] --> Catalog["Public catalog reconciliation"]
    Sync --> Catalog
    Catalog --> Local["Committed SQLite catalog"]
    Catalog --> Progress["Discover and native progress"]
    Sync --> Socket["Shared Socket.IO client"]
    Socket --> API
```

Feature folders under `flutter/lib/features/` normally contain `presentation/`, `domain/` and `data/`. Widgets depend on domain types and compose UI state with Provider. Repositories use `dartz Either` for failures. Infrastructure adapters own HTTP, Firebase, media, maps and Socket.IO integrations. `AppDependencies` and `RepositoryFactory` supply dependencies. App-wide state is registered in `app.dart`; screen-specific forms, searches and route previews use route-scoped state.

Route entry points live under each feature's `presentation/pages/`. They own route arguments, lifecycle subscriptions and navigation. Significant feature UI lives in `presentation/widgets/`, with typed inputs and callbacks for forms, lists, dialogs and sheets. Provider and service layers own data projection and mutations. Shared widgets in `core/widgets/` accept presentation data and callbacks independently of feature providers.

The shell retains mounted Home, Groups, Outings, Discover and Settings tabs. Shared components live in `core/widgets/`, responsive helpers in `core/responsive/`, and theme and motion tokens in `core/theme/` and `core/animations/`. English and Arabic use manual `L10n` and directional layouts. Preserve system text scaling, contrast, accessibility semantics and reduced motion when changing screens. See the [design system](../DESIGN.md).

Home and Settings use the shared `AppPageBackground` gradient and `CairoSkylineHeader` artwork. `LocaleProvider` observes the device language list, resolves the best supported locale with English as a fallback, and reads a saved override when present. `ThemeProvider` restores Light, Dark or System and defaults to Light when unset. Settings can return either preference to Device default independently.

The welcome walkthrough runs in a local `PageView` with English and Arabic copy, the existing palette and logo, and one active illustration ticker. Decorative maps are painted on a canvas. System reduced motion stops the ticker and makes the Next action jump to the next page.

`AuthPage` composes the sign-in and sign-up views through `AuthPageLayout` and switches modes from `AuthFooter`. `AuthForm` handles credentials, phone verification and the handoff to location setup. Sign-up consent opens the same `LegalInfoPage` destinations used in Settings. The form scrolls the SMS code field into view after a successful request and follows the app's reduced-motion setting.

Every authenticated entry mounts the account-scoped location gate. Phone verification stays inside registration. A confirmed owner profile or the SQLite completion cache can open the shell immediately. A profile restored from an older app can open the offline shell if it has no pending setup marker. Fresh registrations cache a pending setup flag when the signup response omits the field. Other unknown sessions check location preferences and offer retry and sign-out if the check is unavailable. Accounts awaiting setup use the existing editor with manual selection, optional GPS, and a stable create UUID. The editor waits for server success and keeps its default switch locked. The shell makes invite, place, and push navigation eligible after setup. The public catalog continues initialization independently.

## Feature entry points

| Area | Client entry and behavior |
| --- | --- |
| Account | `features/auth` restores Firebase sessions, handles OTP proof and uses the API for phone/password and account synchronization. `features/setting` owns profile, preferences and logout. |
| Groups and invitations | `features/groups` handles roster, ownership UI and the contact picker. `features/invitations` handles explicit accept or decline. `features/invites` routes incoming links. Pending phone invitations are distinct from accepted roster members. |
| Outings | `features/outings` owns the creation wizard, venue selection, voting, RSVP, arrival and history. The UI reflects server lifecycle and ballot responses. The visible, foreground Outing Details route owns the GPS arrival check and stops its tracking when the route leaves the foreground. |
| Chat | `features/chat` handles outing-scoped REST history and sends, the shared `OutingChatSocketClient` and pending send recovery. Client message IDs reconcile queued, REST and socket copies. |
| Notifications | The app session runs `NotificationSyncService` on the shared authenticated socket. `NotificationsProvider` observes the account-scoped SQLite inbox and exposes the badge and keyed cards. The existing FCM integration registers device tokens, stores eligible deliveries and opens pushes through the shared navigator. [Notifications](NOTIFICATIONS.md) |
| Catalog | `features/discover` handles viewport results, taxonomy and filters, bookmarks and place details. `features/place_reviews` handles review pagination and applies committed rating statistics to cached place cards. |
| Locations and routing | SavedLocationsProvider supplies the account-scoped points for Google Maps directions. The selection is transient. |

Business rules and user-visible authorization belong in the [product scenarios](PRODUCT_SCENARIOS.md). Request and response definitions belong in the [API contracts](API_CONTRACTS.md).

## Networking, synchronization and media

- `core/network/api_client.dart` wraps Dio. `ApiConstants` paths include `/api`. Configure the base URL as an origin. The auth interceptor binds private requests to the originating Firebase account and retries one 401 with a refreshed ID token. The retry preserves its final API status. Request diagnostics record metadata and exclude credentials and private request bodies.
- `core/cache/` provides short-lived repository caching and in-flight request deduplication. The current-user outing feed includes voting and authorized attendance data in one response. Detail reads and mutations refresh their own outing.
- `OfflineSnapshots` keeps allowlisted group, outing and place payloads in preferences under the account ID and API origin. It bounds retention and serves cache-only startup or transient failure paths. Authorization failures evict affected entries. `AppSyncProvider` uses resume, connectivity and the shared socket to schedule targeted REST reconciliation. Unavailable cursor recovery falls back to list and open-detail refresh.
- Socket.IO carries authorized room events and invalidations. REST owns chat mutations and durable state. Visible routes manage their subscriptions. Logout and account switches clear session-local state and invalidate obsolete responses. `ChatSendQueue` persists chat sends with stable UUIDs and retries eligible failures. Votes, RSVP, GPS arrival and other privileged mutations require a live response.
- The `core/media/` uploader optimizes images, obtains a presigned URL, uploads and confirms the asset. `MediaUrlResolver` resolves `media://` references and isolates private image cache keys by account. The bundled splash animation and branding images use WebP. External HTTP(S) images remain supported. See the [media API](API_CONTRACTS.md) for authorization and upload constraints.

## Maps and offline storage

> **Mandatory rule:** Any new feature requiring a map **MUST** use the centralized `AppMap` widget (`flutter/lib/core/widgets/app_map.dart`) with `MapConfig` / `MapLayout` / `MapFeatures` (`YallaMapFeatures`). Creating independent `MapLibreMap` implementations outside `flutter/lib/core/widgets/yalla_map_view.dart` is prohibited unless explicitly approved by the project architecture. See [AGENTS.md](../AGENTS.md) and ADR-033.

`core/widgets/app_map.dart` (backed by `core/widgets/yalla_map_view.dart`) is the single configurable MapLibre platform for Discover, outing venue selection, Smart Meetup, saved locations, Place Details previews, and Home previews. Screens pass a `MapConfig` preset (`MapConfig.discover`, `MapConfig.smartMeetup`, `MapConfig.outingPicker`, `MapConfig.locationPicker`, `MapConfig.placeDetails`, `MapConfig.homePreview`) controlling `MapLayout` (`fullScreen`, `fullWidth`, `fixedSize`, `expandable`, `custom`, border radius, clipping, margin/padding, aspect ratio, scroll embedding) and modular `MapFeatures` toggles (`places`, `clustering`, `zoomControls`, `compass`, `scaleIndicator`, `gestures`, `polygons`, `locationTracking`, `loadingIndicator`, etc.). Optional layers and listeners initialize lazily only when enabled. `core/maps/yalla_map_style.dart` generates English and Arabic light and dark styles over OpenFreeMap's OpenMapTiles vector data by default. Hosted styles can use the `{language}` placeholder. Map attribution and client configuration belong in the [environment reference](development/ENVIRONMENT_CONFIGURATION.md).

A shared 1.4 size multiplier applies to place pins at every zoom, including their selected states, private places, custom points, personal location markers, clusters and the fixed location picker pin. Selection retains its existing relative growth and geographic anchor.

In Outing Details, **Directions** opens Google Maps with the venue and an origin from **My Locations**. A single saved point opens directly. With several, choose a point for this trip. With none, add a location first. Cancelling leaves the outing and account default unchanged. Google Maps receives the chosen coordinates when directions are requested. Group Details refreshes active votes through AppSyncProvider using voting outing IDs from socket activity hints.

Discover and venue search wait 350 ms after typing. Changes cancel the active search through the repository and Dio. Pending text search takes precedence over automatic map and catalog refreshes.

LocationOnboardingGate opens FirstLocationPage for required setup and advances to MainShell when SavedLocationsProvider confirms a valid personal default with a matching saved row. The account profile and setup cache follow the gate. FirstLocationSelection owns the route-local point and cancels superseded GPS and reverse lookup results. The screen uses the shared geocoding repository and MapLibre controller. Its online-only create goes through the normal saved-location use case and repository. A concurrent setup conflict triggers a fresh account read. Settings edits continue through AddEditLocationPage.

Personal locations and privacy have their own SQLite store, scoped by account and API origin. It migrates existing saved-location snapshots and queued edits from preferences on first use. The directory is excluded from Android backup and iOS backup. Logout clears the account rows. AppSyncProvider coalesces metadata-only socket invalidations and supported reconnect writes, with versioned edits and compare-and-set preference mutations. Reconnection refreshes loaded settings surfaces. Group Smart Meetup clears other members' markers and route previews after input invalidation and reads the current server projection before showing them again.

Group Info restores the account privacy setting and group overrides from this store without a privacy GET on open. A group with no override inherits the current global setting. If a cached setting is missing, the member can load it from the privacy card. Edits show as pending until confirmed or safely queued. Only qualifying, more restrictive edits are kept for offline replay. Reconnect, membership changes and write conflicts reconcile through the existing privacy provider and server checks.

## Smart Meetup Real Road-Network Branching Animation

During a Smart Meetup search, `MeetupReachabilityOverlay` fetches real connected street geometry from `GET /api/smart-meetups/:sessionId/road-network` (reusing the shared `ValhallaClient` `/expansion` and `/route` endpoints, never fabricating straight lines or exposing `HIDDEN` peer origins). `RoadNetworkBranchEngine` validates WGS84 coordinates, enforces BFS intersection connectivity (pruning orphans/cycles), deduplicates overlapping segments while marking cross-origin shared segments (`shared: true`), precomputes cumulative polyline distances once per fetch, and emits progressive reveal frames for `ReachabilityMapLayer`. The layer installs dedicated glow + crisp core MapLibre line layers once per style (secondary branches, primary convergence trunks, shared/converging roads, and leading wavefront tips) below pins and origin markers. Reduced motion jumps straight to the settled road network with zero background timer loop, and restarts, cancellations, errors, or disposal immediately cancel the active `CancelToken` and clear stale frames. The Smart Meet screen omits the participants app bar button and top readiness chip.

## Group Card Active-Outing Unread Filter

`readGroupActivity` (backend) and `GroupsList` / `GroupCard` (Flutter) surface unread chat counts and message previews strictly for **unread** messages belonging to **active** outing chats (`draft`, `voting`, or `confirmed` with open chat and unexpired end time). Read messages and unread messages from `past` or `cancelled` outings are excluded.

The public catalog, map cache, image cache and private data have separate storage lifecycles.

| Store | Contents and behavior |
| --- | --- |
| `YallaMapResources` | Configures MapLibre's native runtime cache and uses resources loaded while viewing a map. The default ambient limit is 50 MiB. Existing native packs remain in the SDK store. |
| Image cache | Place thumbnails load on demand with disk eviction and category fallbacks. Previously saved images can be reused. |
| PlacesLocalStore | One origin-specific public database retains an account-scoped nearby subset and history reasons. Separate private pins survive migration. |
| `OfflineSnapshots` and `ChatSendQueue` | Session-scoped fallback payloads and pending chat operations. Connectivity restores reads and attempts authorized chat replay. |

Discover renders retained places first. The map and carousel use bounded RAM cells, local clustering and cancellable queries. Text search outside the viewport is online. A saved-only list is available offline or when the map fails.

The shell passes a tapped Home recommendation to Discover when the tab activates. Discover shows the selected card and pin alongside its existing filtered results, using the Home recommendation if the current result set lacks the place. Changing the search, changing filters or making another selection returns the carousel to its regular results.

The shared repository handles foreground, reconnect, movement and explicit refresh through the [places API](audit/PLACES_API_CUTOVER.md). The new build never requests an archive. SQLite commits a cursor and the associated changes together.

## Smart Meetup client and compatibility

Group Smart Meetup uses a route-local search provider in manual-start mode. It verifies the session and displays readiness and authorized starting points on the same MapLibre surface that shows progress and results. A local `MeetupPreferences` draft becomes the requester's filter configuration when they press Start Search. Existing search callers can still use canonical country and governorate options and optional search area IDs.

Home and Group Details use the same Smart Meetup network gate. It checks the current device connection if sync has not already reported an offline state, then shows a localized dialog when offline.

`MeetupSearchProvider` keeps the active batch and accumulated results. It reconciles valid Socket.IO hints with REST, polls while a search is running, issues idempotent start and continuation commands, and cancels by active batch. Result pins and venue selection stay available during a continuation. Before reusing a result for an outing or route, the client validates the exact calculation, venue and input version. The personal route overlay renders caller-authorized geometry only. Stale results trigger revalidation and can be refreshed without discarding the outing draft.

The backend searches a shared geographic area over consented locations. Flutter shows activity for visible origins, renders permitted shared geometry in native map layers and reveals ranked catalog pins in order. It clears stale or unauthorized overlays. Current members reconcile committed batches over REST after a batch-ready event. The search initiator retains cancellation controls. The How to get there section loads through an account-bound repository when a place opens and keeps its state independent of search. [Search pipeline](development/SMART_MEETUP_SEARCH.md)

## Native integrations and verification

Android and iOS use Firebase Core, Auth, Messaging, Crashlytics, Analytics and Performance through the existing Flutter integrations. Native Android code bridges catalog progress and the MapLibre resource cache. iOS uses a background URLSession for archive transfers and an AppDelegate bridge for notification actions. Work scheduled while the app is suspended depends on OS execution windows. Review [native notification behavior](NOTIFICATIONS.md#native-fcm-source-changes--2026-12-05) and [catalog recovery](development/DISCOVER_LOCAL_CATALOG.md#synchronization-and-storage). Source support and successful hosted or physical-device delivery have separate evidence.

## Development and verification

- [Flutter setup and Android commands](development/FLUTTER_ANDROID_SETUP.md)
- [Testing and device acceptance](development/TESTING.md)
- [Diagnostics and request observability](development/OBSERVABILITY.md)


## Group Card activity

`GroupsProvider` projects activity from the existing account- and origin-scoped group snapshot. The group list projects the latest available chat preview per group from the signed-in inbox. Group cards retain the Cairo Nightlife v2 card layout and show up to two preview member avatars from the list response before the full roster is loaded, alongside group totals, the latest chat preview, and activity indicators. Outing and voting activity retain their existing actions. One deadline timer projects known expirations without polling. Private group data stays in `OfflineSnapshots`. Discover's public SQLite catalog has a separate lifecycle.

`AppSyncProvider` batches activity invalidations and replays pending display receipts. The existing account and origin keys scope durable pending chat cursor, outing view, and voting round view records. Acknowledged views stay projected until a scoped response confirms the new authoritative counts. Normal account clearing discards in-memory state and saved receipts for the old session. [Group activity contract](API_CONTRACTS.md#group-activity-counters-and-receipts)

## Landmark and Settings integration

See [map rendering, placement and interactions](MAP_DISCOVERY.md) and [Settings and private support](SETTINGS.md). The map provides visual orientation at country scale through illustrated PNG sprites. It does not load 3D meshes. The Settings theme and locale can change the active map style. The map recreates native sources per style and keeps its process cache separate from account state.

```mermaid
flowchart TD
  P[Settings preferences] --> T[ThemeProvider and LocaleProvider]
  T --> M["AppMap + YallaMapFeatures -> YallaMapView"]
  A[DiscoveryAtlas and LandmarkLayout] --> L[LandmarkLayer]
  M --> L
  L --> G[MapLibre symbols and region labels]
  G --> D[Discover details or saved point selection]
  S[SettingsPage] --> F[FeedbackPage and SupportProvider]
  F --> R[SettingsRepository and remote adapter]
  R --> E[Authenticated POST feedback]
  E --> V[Strict validator and SettingsUseCases]
  V --> B[PostgreSQL support_feedback]
  S --> W[Profile phone editor]
  W --> C[Current number challenge]
  C --> N[Replacement number challenge]
```

## Cairo Nightlife v2 & Outing Chat Voice Notes — 2026-12-29

- **Shared Cairo Nightlife v2 primitives**: `AppAvatarStack` (`core/widgets/app_avatar_stack.dart`) and `GroupManagementCard` (`features/groups/presentation/widgets/group_management_card.dart`), plus gradient/glass styling across `AppPalette`, `AppCard`, `AppIconButton`, `CustomButton`, `OutingDateBadge`, `OutingCard`, `GroupActivityList`, `GroupHeroCard`, `GroupDetailsActions`, `OutingChatBar`, `PlaceDetails*`, and `SmartMeetupLocationSource`.
- **Unified location and edit-outing reuse**:
  - `AddEditLocationPage` delegates directly to `FirstLocationPage.add` / `FirstLocationPage.edit` (`FirstLocationSelection.seed(...)`), reusing `FirstLocationContent` across onboarding, add, and edit flows.
  - `EditOutingPage` delegates directly to `CreateOutingPage.edit(outing: ...)`, opening on Step 1 (Location) while locking the outing name (`CreateOutingProvider.nameLocked`, `buildUpdateChanges()` omits `title` and `group_id`, `maxSelections => 1`).
- **Retired standalone surfaces**: Removed `QuickMeetupPage` (and 7 standalone-only meetup widgets), `CatalogStatusPage`, and `OfflinePlacesPage` (and its Settings tile). `MeetupEntrySelector` opens Group Smart Meetup directly, and `CatalogNotificationsBootstrap` keeps silent background catalog sync intact.
- **Outing chat voice notes & header**: `OutingChatAppBar` displays `outing.title`, participant avatars, connection status, and live recording/typing presence (`outing:recording` takes precedence over `outing:typing`). Injectable `ChatVoiceRecorder` (`record`) and `ChatVoicePlayer` (`audioplayers`) power `OutingChatVoiceController`, `OutingChatVoiceRecorderBar`, and RTL-aware `OutingChatVoiceBubble`.
- **Android 7–16 foreground notifications**: Integrated PR #3 (`709867e5`) upgrading channels to `yalla_*_v2` (`Importance.high`), registering `notificationVersion: 3` with HTTP 400 fallback to `2`, and displaying all eligible push categories in the foreground.

## Unified AppMap & Discover Pin Fix — 2026-12-29

- **Single-source map widget**: `AppMap` (`core/widgets/app_map.dart`) and `YallaMapFeatures` (`core/maps/yalla_map_features.dart`) expose explicit boolean toggles and named presets (`discover`, `outingPicker`, `smartMeetup`, `placePreview`, `locationPicker`). All 9 map call sites across Discover, Outings, Smart Meetup, place previews, and saved locations now render through `AppMap`.
- **Discover pin rendering & selection fixes**: Aligned `YallaMapFeatures.discover()` with Outing maps (`compactPins: false`, `clusterRadius: 48`, `clusterMaxZoom: 13`), removed stale closure memoization in `DiscoverMapView`, serialized atlas installation inside `YallaMapView._work`, stopped stripping selected pins from `yalla-selected`, kept outside-viewport selections in `focusedMapPlace`, and prioritized in-viewport places ahead of 20%-buffer rows.
- **Landmark layer caching & anchoring**: `LandmarkLayer.install` supports optional `showLandmarks`, `showRegions`, `belowLayerId`, and `regionsBelowLayerId` anchoring, and `LandmarkLayer.image` caches decoded `Uint8List` bytes (with `_pending` deduplication) instead of zone-bound `Future<Uint8List>` instances.

## Voice Notes Reliability & Cards v2 — 2026-12-29 (`v1.0.10+12`)

- **Voice notes reliability**: See [VOICE_NOTES.md](VOICE_NOTES.md) for the complete architecture. Adds account-scoped `ChatVoiceAudioCache` (`50 MB` / `100` files LRU), `RecordChatVoiceRecorder` interruption handling (`VoiceRecordingError`, monotonic `Stopwatch`, `cleanupStaleTempFiles`), `AudioPlayersChatVoicePlayer` (`AudioContext` focus, request generation guard, cache-first playback with single `401`/`403` `MediaUrlResolver.resolveFreshReference` retry), `ChatSendQueue` `localAudioPath` persistence with `mediaId` reuse on `flushSends()`, non-blocking consecutive voice sends, `OutingChatSocketClient.recover()`, and fast-fail `_emitWithAck` on disconnect.
- **Group Card avatars & previews**: `Group.previewAvatars` reads additive `avatars` references without creating synthetic `GroupMember` objects; `GroupCard` renders `AppAvatarStack` and `_GroupMessageLine` (BiDi-isolated latest inbox message preview).
- **Stacked expandable chat notifications**: `ChatNotificationCard` groups outing-chat notifications per Today/Earlier section with expandable older messages and separate stack/message counts. `NotificationsProvider.isHydrating` gates `NotificationsSkeleton` so signed-out cleared states do not animate indefinitely.
- **Discover landmark outing CTA**: `LandmarkAction.createOuting` ("Create Outing Here") hands off `landmarkPoint(...)` coordinates directly into `CreateOutingLocationStep`, and catalog landmark taps resolve via `revealPlace` (preserving `revealBranch` alias).

