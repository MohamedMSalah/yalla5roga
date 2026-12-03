# Flutter architecture

The Flutter client uses the versioned Express API for application data, Firebase for identity and messaging, and MapLibre for map rendering. Android and iOS have Firebase startup configuration. Web and desktop builds require additional Firebase platform wiring.

Database V2 backend verification and the Flutter compatibility release have separate acceptance criteria. The cutover and client verification reports record the deployed migration, isolated test and native device evidence. [Database V2 cutover](database-v2/application-impact-report.md) · [Flutter verification](audit/FLUTTER_DATABASE_V2_VERIFICATION.md)

## Startup and architecture

`flutter/lib/main.dart` initializes Flutter, `AppConfig`, Firebase and Crashlytics. `core/di/app_dependencies.dart` wires preferences, the network stack, repositories and providers. It restores the Firebase session and its matching cached profile. `app.dart` installs providers in `MultiProvider` and uses `GetMaterialApp` for imperative GetX navigation. Analytics and Performance initialize after the first frame. Authenticated push handling waits for the shell.

```mermaid
flowchart LR
    Pages["Pages and widgets"] --> Providers["Provider and ChangeNotifier"]
    Providers --> Domain["Domain repository interfaces"]
    Repositories["Repository implementations"] -. implement .-> Domain
    Repositories --> Sources["Remote and local data sources"]
    Sources --> Client["Dio and ApiClient"]
    Client --> API["Express API"]
    Providers --> Sync["Account-scoped synchronization"]
    Sync --> Socket["Shared Socket.IO client"]
    Socket --> API
```

Feature folders under `flutter/lib/features/` normally contain `presentation/`, `domain/` and `data/`. Widgets depend on domain types and compose UI state with Provider. Repositories use `dartz Either` for failures. Infrastructure adapters own HTTP, Firebase, media, maps and Socket.IO integrations. `AppDependencies` and `RepositoryFactory` supply dependencies. App-wide state is registered in `app.dart`; screen-specific forms, searches and route previews use route-scoped state.

The shell retains mounted Home, Groups, Outings, Discover and Settings tabs. Shared components live in `core/widgets/`, responsive helpers in `core/responsive/`, and theme and motion tokens in `core/theme/` and `core/animations/`. English and Arabic use manual `L10n` and directional layouts. Preserve system text scaling, contrast, accessibility semantics and reduced motion when changing screens. See the [design system](../DESIGN.md) and [agent instructions](../AGENTS.md).

## Feature entry points

| Area | Client entry and behavior |
| --- | --- |
| Account | `features/auth` restores Firebase sessions, handles OTP proof and uses the API for phone/password and account synchronization. `features/setting` owns profile, preferences and logout. |
| Groups and invitations | `features/groups` handles roster, ownership UI and the contact picker. `features/invitations` handles explicit accept or decline. `features/invites` routes incoming links. Pending phone invitations are distinct from accepted roster members. |
| Outings | `features/outings` owns the creation wizard, venue selection, voting, RSVP, arrival and history. The UI reflects server lifecycle and ballot responses. The visible, foreground Outing Details route owns the GPS arrival check and stops its tracking when the route leaves the foreground. |
| Chat | `features/chat` handles outing-scoped REST history and sends, the shared `OutingChatSocketClient` and pending send recovery. Client message IDs reconcile queued, REST and socket copies. |
| Notifications | `features/notifications` registers FCM tokens through the authenticated API, renders foreground notifications, opens pushes through the shared navigator and shows the REST-backed inbox. [Notifications](NOTIFICATIONS.md) |
| Catalog | `features/discover` handles viewport results, taxonomy and filters, bookmarks and place details. `features/place_reviews` handles review pagination and applies committed rating statistics to cached place cards. |
| Locations and routing | `features/saved_locations`, `location_privacy`, `starting_location`, `transportation` and `route_preview` handle private saved points, explicit consent and exclusions, scoped overrides, transportation preferences and caller-only route previews. Effective private location state is bound to the current account. |

Business rules and user-visible authorization belong in the [product scenarios](PRODUCT_SCENARIOS.md). Request and response definitions belong in the [API contracts](API_CONTRACTS.md).

## Networking, synchronization and media

- `core/network/api_client.dart` wraps Dio. `ApiConstants` paths include `/api`. Configure the base URL as an origin. The auth interceptor binds private requests to the originating Firebase account and retries one 401 with a refreshed ID token. The retry preserves its final API status. Request diagnostics record metadata and exclude credentials and private request bodies.
- `core/cache/` provides short-lived repository caching and in-flight request deduplication. Outing list hydration targets voting items. Detail reads and mutations refresh their own outing.
- `OfflineSnapshots` keeps allowlisted group, outing and place payloads in preferences under the account ID and API origin. It bounds retention and serves cache-only startup or transient failure paths. Authorization failures evict affected entries. `AppSyncProvider` uses resume, connectivity and the shared socket to schedule targeted REST reconciliation. Unavailable cursor recovery falls back to list and open-detail refresh.
- Socket.IO carries authorized room events and invalidations. REST owns chat mutations and durable state. Visible routes manage their subscriptions. Logout and account switches clear session-local state and invalidate obsolete responses. `ChatSendQueue` persists chat sends with stable UUIDs and retries eligible failures. Votes, RSVP, GPS arrival and other privileged mutations require a live response.
- The `core/media/` uploader optimizes images, obtains a presigned URL, uploads and confirms the asset. `MediaUrlResolver` resolves `media://` references and isolates private image cache keys by account. External HTTP(S) images remain supported. See the [media API](API_CONTRACTS.md) for authorization and upload constraints.

## Maps and offline storage

`core/widgets/yalla_map_view.dart` is the shared MapLibre surface for Discover, outing venue selection, Smart Meetup, saved locations and route preview. Workflows supply markers, controls and callbacks. `core/maps/yalla_map_style.dart` generates English and Arabic light and dark styles over OpenFreeMap's OpenMapTiles vector data by default. Hosted styles can use the `{language}` placeholder. Map attribution and client configuration belong in the [environment reference](development/ENVIRONMENT_CONFIGURATION.md).

Offline map packs and catalog persistence have separate lifecycles.

| Store | Contents and behavior |
| --- | --- |
| `YallaMapOffline` | Explicit Android/iOS MapLibre region downloads use the chosen region, zoom range and style. Source limits are 2,500 tiles, 45 MiB per pack, six packs and four concurrent requests. Alternate sources and styles disable offline packs by default; enable them only where the provider permits downloads. Native packs provide a predictable offline basemap. |
| `YallaOfflineImages` | Separate optional image storage for offline packs with its own capacity and eviction. |
| `PlacesLocalStore` | SQLite stores bounded viewport results and coverage, Home recommendations, generation/version/checkpoint, private places and last fixes. Public records are scoped by backend origin. Private records require an account. Offline coverage and the installed basemap can differ. |
| `OfflineSnapshots` and `ChatSendQueue` | Session-scoped fallback payloads and pending chat operations. Connectivity restores reads and attempts authorized chat replay. |

Online map movement can populate provider caches. The client reconciles already cached catalog rows with bounded changes from the V2 head cursor. A generation change or feed reset discards server-derived coverage and snapshots. SQLite device-only pins and native map packs have independent lifecycles. Use an explicit region download and verify it by cold-starting offline on a real device. [Device acceptance](development/TESTING.md#device-acceptance)

## Smart Meetup client and compatibility

Group Smart Meetup and Quick Meetup share preferences, a route-local search provider and the MapLibre selection flow. Accepted group members enter the group flow. The standalone planner enters their own and guest details. Both use explicit starting-location and transportation controls. Flutter reads the canonical country and governorate options, supports optional search area IDs, and defaults to Balanced with all governorates in the selected country.

`MeetupSearchProvider` keeps the active batch and accumulated results. It reconciles valid Socket.IO hints with REST, polls while a search is running, issues idempotent start and continuation commands, and cancels by active batch. Result pins and venue selection stay available during a continuation. Before reusing a result for an outing or route, the client validates the exact calculation, venue and input version. The personal route overlay renders caller-authorized geometry only. Stale results trigger revalidation and can be refreshed without discarding the outing draft.

The backend searches a shared reachable geometry across consented routing inputs. Flutter prefers authorized road graph edges when the optional expansion engine is available and otherwise renders the authorized Polygon or MultiPolygon contours, including holes and disconnected parts. It clears superseded geometry and shows the latest authorized geometry when reduced motion is enabled. A separate personal route appears after a venue is selected. Search status, excluded participants and safe failure states come from the current batch. [Search pipeline and Flutter handoff](development/SMART_MEETUP_SEARCH.md#flutter-handoff)

## Development and verification

- [Flutter setup and Android commands](development/FLUTTER_ANDROID_SETUP.md)
- [Testing and device acceptance](development/TESTING.md)
- [Diagnostics and request observability](development/OBSERVABILITY.md)
