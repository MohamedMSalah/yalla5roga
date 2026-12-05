# Environment configuration

Copy the [blank environment example](../../.env.example) to an ignored profile for a new setup. Preserve existing populated profiles. Use separate V2 database and service targets for development. See [local setup](RUN_LOCAL_AND_PRODUCTION.md) and the [cutover report](../database-v2/application-impact-report.md).

- **Device** reads the root `.env.device` file. Use an isolated PostgreSQL/PostGIS target, an API origin reachable from the device, and its matching development Firebase registration. The loader checks for known production overlaps unless the legacy `SHARED_PRODUCTION_SERVICES=true` override is set. Leave the override blank for isolated development. Selecting it can expose live data and send live notifications through user actions.
- **Production** accepts host-injected configuration first and falls back to `.env.production`. Set `DEPLOYMENT_ENV`, expected service target identifiers and HTTPS ingress configuration according to the [deployment runbook](PRODUCTION_DEPLOYMENT.md).
- **Tests** use an independently selected loopback `YALLA_TEST_DATABASE_URL` when exercising database fixtures. See the [testing guide](TESTING.md).

The Android wrapper passes a temporary allowlisted client file to Flutter. Both release builds split by ABI. The device flavor uses the debug signer and permits local HTTP. Production requires an approved release keystore and a public HTTPS API origin. Use the [Android guide](FLUTTER_ANDROID_SETUP.md) for exact commands and native files.


## Client-safe variables

| Variable | Requirement, default or example |
| --- | --- |
| `APP_ENV` | Required by the build command. `development` in device and `production` in production. |
| `API_BASE_URL` | Required for APKs. Use a bare origin such as `http://192.168.1.50:3000` or `https://api.example.org`. The API paths already include `/api`. The backend may use this to report its configured origin. |
| `API_CONNECT_TIMEOUT_MS`, `API_RECEIVE_TIMEOUT_MS` | Optional. Both default to 15000 ms, capped at 120000 ms. |
| `APP_DOWNLOAD_URL` | Optional. Defaults to the existing Yalla 5roga site. Also used for invitations. Confirm the actual landing page and download availability. |
| `FIREBASE_PROJECT_ID` | Required for mobile and backend Auth. Match the project's native app registration and the Admin service account. |
| `FIREBASE_ANDROID_API_KEY`, `FIREBASE_ANDROID_APP_ID` | Required. Android project's native API key and Firebase Android app ID. |
| `FIREBASE_IOS_API_KEY`, `FIREBASE_IOS_APP_ID`, `FIREBASE_IOS_BUNDLE_ID`, `FIREBASE_IOS_CLIENT_ID` | Required by the current shared Flutter config. Get values from the same project's iOS registration and its plist. |
| `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_STORAGE_BUCKET`, `FIREBASE_WEB_CLIENT_ID` | Required by the shared Flutter config. Project number, Firebase options storage-bucket identifier and Google Web OAuth client ID. Setting the bucket identifier does not enable Firebase Storage. |
| `MAP_VECTOR_TILEJSON_URL`, `MAP_GLYPHS_URL`, `MAP_ATTRIBUTION`, `MAP_ATTRIBUTION_URL` | Optional. Defaults to OpenFreeMap and the data licenses in `YallaMapStyle`. Any client key in these URLs must be publishable and restricted. |
| `MAP_LIGHT_STYLE_URL`, `MAP_DARK_STYLE_URL` | Optional HTTPS styles. Bundled style generation is the default. Hosted styles can substitute `{language}`. |
| `MAP_RUNTIME_CACHE_MIB` | Optional native MapLibre ambient-cache budget in MiB, default 50, clamped to 0–256. Set 0 when a provider forbids persistent caching. Existing offline packs retain their resources. |
| `IMAGE_UPLOAD_MAX_EDGE`, `IMAGE_UPLOAD_TARGET_BYTES`, `IMAGE_UPLOAD_QUALITY` | Shared with the API. Defaults 1600 px, 358400 bytes and 80. Supported ranges 256–2400 px, 32768–2097152 bytes and 65–90. The client preserves aspect ratio and uses a bounded quality and size ladder. |
| `PLACE_RECOMMENDATIONS_TTL_SECONDS` | Shared with the API. Optional client/provider recommendation cache policy. |
| `API_DIAGNOSTICS`, `API_DIAGNOSTICS_LOG`, `API_DUPLICATE_WINDOW_MS`, `API_TELEMETRY_SAMPLE` | Optional request diagnostics, debug summaries, duplicate time window, and sample rate. Leave defaults unless collecting controlled diagnostic evidence. |
| `FIREBASE_TELEMETRY_ENABLED` | Defaults to `true`. Set `false` to disable the app's Analytics, Crashlytics and Performance collection. |

## Backend settings and secrets

Blank entries use a source default or disable an optional service. Configure secret values on the host or in its selected ignored file. Set actual resource IDs independently of credential strings. Variable names and defaults are safe to share. Connection strings, private keys, secret tokens and signing values are private.

| Service | Variables and defaults |
| --- | --- |
| Application | `HOST` defaults to `0.0.0.0`. `PORT` defaults to `3000` and accepts a platform-injected port. `NODE_ENV`, `YALLA_ENVIRONMENT` are set by launchers. `DEPLOYMENT_ENV` is `production` or `staging` for hosted startup. |
| Database | `DATABASE_URL` required. `DIRECT_URL` optional direct migration URL, recommended for Neon. Production requires `EXPECTED_DATABASE_HOST` (direct hostname without `-pooler`) and `EXPECTED_DATABASE_NAME=yalla5roga_database_v2` at cutover. Prisma 6's native engine rewrites a `-pooler` runtime URL to the direct host and uses `connection_limit=5`, `connect_timeout=10` and `pool_timeout=10`; these URL parameters are for the native engine, not a driver adapter. The catalog listener uses one separate direct connection. Startup verifies migrations and deletion safeguards before readiness, then caches that successful database read instead of an extra `SELECT 1`. Keep `sslmode=verify-full` for hosted drivers where supported. `YALLA_TEST_DATABASE_URL` and `YALLA_TEST_VALHALLA_URL` are test-only. [Performance audit](../audit/PRISMA_NEON_PERFORMANCE_2026-12-05.md) |
| Firebase Admin and exchange | `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`, and backend `FIREBASE_API_KEY` are required for hosted startup and authenticated device testing. Hosted startup requires `EXPECTED_FIREBASE_PROJECT_ID`. Development has no ambient service-account discovery. Use a quoted multiline PEM or escaped `\n`; the Admin loader normalizes escaped newlines. Production refuses `FIREBASE_AUTH_EMULATOR_HOST` and a conflicting `GOOGLE_CLOUD_PROJECT`. |
| Notifications | `NOTIFICATION_WORKER_INTERVAL_MS` defaults to 5000, `NOTIFICATION_WORKER_BATCH_SIZE` to 20, `NOTIFICATION_MAX_ATTEMPTS` to 5. FCM uses Firebase Admin. |
| Private storage | `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET_NAME` are required in hosted production. Also set `EXPECTED_R2_ACCOUNT_ID` and `EXPECTED_R2_PRIVATE_BUCKET`. Set `R2_ENDPOINT` only to override the account's S3 endpoint. `R2_JURISDICTION` allows a jurisdiction such as `eu` or `fedramp`. The in-memory adapter is reserved for isolated development with no cloud configuration. Partial or unsafe R2 configuration disables media. `MEDIA_MOCK_BASE_URL` defaults to `http://localhost:3000`. |
| Image limits and cleanup | `MEDIA_MAX_UPLOAD_BYTES` defaults to and is capped at 10485760. `MEDIA_ALLOWED_MIME_TYPES` defaults to JPEG, PNG, WebP and GIF. Images are capped at 24 million decoded pixels across at most 60 frames for supported GIF and WebP animations. `MEDIA_UPLOAD_URL_TTL_SECONDS` and `MEDIA_SIGNED_URL_TTL_SECONDS` cap at 900 and 300 respectively. `MEDIA_CLEANUP_INTERVAL_MS` defaults to 3600000. Cleanup uses each intent's upload expiry. |
| Catalog and CDN | `R2_PUBLIC_BUCKET_NAME`, `EXPECTED_R2_PUBLIC_BUCKET` and `R2_PUBLIC_BASE_URL` are optional. Use a separate bucket and bare HTTPS origin. `PLACES_CURATOR_UIDS` is a comma-separated Firebase UID allowlist. `PLACE_IMAGE_SOURCE_HOSTS` is an exact hostname allowlist for the manual image importer. Leave it empty to disable remote imports. |
| Discover snapshots | `PLACES_CATALOG_SNAPSHOTS_ENABLED=true` advertises the catalog manifest for the current generation. Publish and verify the public object first. `DISCOVER_ALLOW_CATALOG_REPLAY=true` enables isolated compact API bootstrap. Flutter builds can lower the archive, expanded data and record limits with `DISCOVER_CATALOG_MAX_COMPRESSED_BYTES`, `DISCOVER_CATALOG_MAX_EXPANDED_BYTES` and `DISCOVER_CATALOG_MAX_RECORDS`, respectively. Release clients normally install from the CDN. [Catalog operations](PLACE_CATALOG.md) |
| Scheduled catalog publication | Set `CATALOG_AUTO_PUBLISH_ENABLED=true` on the reviewed publishing process with snapshots enabled, matching `PLACES_EXPECTED_TARGET`, and verified R2 account and public-bucket pins. `CATALOG_PUBLISH_INTERVAL_MS` defaults to 300000. The shared-services profile disables publication. An R2 Public Development URL is accepted in the isolated development profile. Production requires an approved HTTPS distribution hostname. Keep API and R2 settings in the runtime profiles. The Flutter build input excludes R2 credentials. |
| WhatsApp | `WHATSAPP_PROVIDER=meta` enables the optional outbound sender once `WHATSAPP_ACCESS_TOKEN` and `WHATSAPP_PHONE_NUMBER_ID` are present. Leave provider blank to use share links. `WHATSAPP_API_VERSION` defaults to the historical `v21.0`; pin a version supported by your Meta app. `WHATSAPP_INVITE_TEMPLATE`, `WHATSAPP_INVITE_TEMPLATE_LANG`, `WHATSAPP_SPECIAL_EVENT_TEMPLATE` default to `group_invite`, `en`, `special_event_invite`. `INVITE_DEEP_LINK_BASE` defaults to `APP_DOWNLOAD_URL`. `FLUTTER_APP_SCHEME` defaults to `yalla5roga`. |
| Geocoding | Optional `GEOCODING_PROVIDER=pelias` requires an HTTPS `GEOCODING_BASE_URL` and `GEOCODING_ATTRIBUTION`. Set `GEOCODING_API_KEY` if the host requires it. `GEOCODING_CACHE_SECONDS` defaults to 0, clamped at 300. `GEOCODING_REQUESTS_PER_MINUTE` controls the route limiter. |
| Ingress and attendance | `CORS_ORIGINS` is required in production as a comma-separated HTTPS origin allowlist. `TRUST_PROXY` takes the exact ingress IPs/CIDRs and defaults to no trusted forwarder. `OUTING_ARRIVAL_MAX_ACCURACY_METERS`, `OUTING_ARRIVAL_RADIUS_METERS`, `OUTING_ARRIVAL_WINDOW_MINUTES` override the existing arrival policy. No separate Socket.IO URL, port or credential is needed. |
| Catalog ingestion | `PLACES_BATCH_SIZE`, `PLACES_DUPLICATE_DISTANCE_METERS`, `PLACES_MIN_CONFIDENCE`, `PLACES_PYTHON`, `PLACES_EXPECTED_TARGET`, `PLACES_SYNC_QUIET` control the operator CLI. `OSM_OVERPASS_URL` or the first entry in `OSM_OVERPASS_URLS` selects the HTTPS endpoint for targeted enrichment. The existing Overpass health tools also use `OSM_USER_AGENT` and `OSM_HEALTH_ENDPOINTS`. |
| Catalog enrichment | `PLACES_ENRICHMENT_REQUEST_LIMIT` bounds external requests and retries per run (default 120). `OSM_REQUEST_INTERVAL_MS` adjusts the minimum interval for targeted Overpass calls, which is at least three seconds. `PLACES_OPENVERSE_DISCOVERY=1` enables optional name and address searches when direct Commons or Wikidata file leads are unavailable. Openverse supplies candidate landing pages only and automated verification remains limited to authoritative Commons hosts. |
| Rating ranking | `PLACE_RATING_PRIOR_WEIGHT` is a positive safe integer with a default of 20. The API validates it at startup. Changing it invalidates previously issued Top Rated cursors. |
| Road routing | `VALHALLA_ENABLED` defaults to `false`. Set the private `VALHALLA_BASE_URL` and optional timeout, concurrency, matrix and cache limits in the backend's own profile. Device and production may use independent sidecars. [Settings and deployment](VALHALLA_ROUTING.md) |
| Observability | `OBSERVABILITY_ENABLED` defaults on. `OBS_MOBILE_TELEMETRY=1` enables the bounded authenticated mobile sink. A `MONITORING_TOKEN` of at least 24 characters enables private dependency and metrics routes. `OBS_LOG_FORMAT=json` selects JSON in device, and `LOG_LEVEL` overrides the production/device log threshold. |
| Observability tuning | `OBS_HTTP_LOG_SAMPLE` defaults to 0 in production and 1 otherwise. `OBS_DUPLICATE_WINDOW_MS` defaults to 2000, `OBS_HEALTH_TTL_MS` to 15000, `OBS_DB_WARN_MS` to 100 and `OBS_DB_CRITICAL_MS` to 500. `OBS_ENDPOINT_THRESHOLDS` accepts a JSON object of per-route thresholds. `OBS_ISOLATED_LOAD_TEST` is fixture-only. `GRAFANA_ADMIN_PASSWORD` is a separate Compose setting. |

Use literal assignments such as `R2_SECRET_ACCESS_KEY=`, `CORS_ORIGINS=https://app.example.org` or `GEOCODING_PROVIDER=pelias`. Keep signing in ignored `flutter/android/key.properties` and the keystore outside the checkout where practical. Retain native Firebase configuration files. The flavor overrides are `flutter/android/app/src/device/google-services.json` and `flutter/android/app/src/production/google-services.json`. Match iOS using the appropriate scheme and plist.

If local startup reports `DATABASE_URL`, verify the disposable local target and developer profile before retrying. An invalid or missing Admin key leaves local auth unavailable. For hosted startup, populate the reported key or group and restart. Hosted readiness requires a reachable private bucket or a verified public catalog manifest alongside the core dependencies. The protected dependency report shows failures for each bucket separately. A signed bucket probe checks connectivity and authorization. Live object reads, writes and anonymous access need separate checks.

The [service setup guide](../SERVICE_SETUP_GUIDE.md) maps existing and missing credentials to provider dashboards. The [deployment runbook](PRODUCTION_DEPLOYMENT.md) covers backup, rehearsal, ingress and rollback.


Set `PLACE_REVIEW_MODERATOR_UIDS` on the backend to authorize specific Firebase UIDs for report triage and review visibility changes. Leaving it empty disables moderator operations.


### Smart Meetup discovery limits

The backend reads `SMART_MEETUP_BATCH_SIZE` and `SMART_MEETUP_MAX_RESULTS` for discovery. Their defaults and hard ceilings are 10 and 50. Positive integer values can lower either limit. These controls belong in the backend profile.

The backend derives Smart Meetup filters from the V2 country, governorate and area hierarchy. Use the canonical IDs returned by filter options. The current mobile flow retains compatibility governorate selections.

Keep the routing origin and its controls in the backend environment. The mobile app uses authenticated API endpoints for search, estimates and route previews. Candidate page size, the matrix pair budget, routing timeouts and expansion limits govern server work. They add no user-facing travel time or distance filter.

### Smart Meetup location request limits

`LOCATION_REQUEST_COOLDOWN_MINUTES` controls the global recipient cooldown. The default is 360 minutes and valid values are 1–1440. `LOCATION_REQUEST_DAILY_LIMIT` sets the rolling 24-hour sender cap. The default is 5 and valid values are 1–100. An unset or invalid value uses the default.

## Audit-time configuration and catalog publication

The project launchers read the repository-root device or production profile. Backend and root dotenv files outside those named profiles do not participate in these commands. For manual Prisma usage, use the target-checked project wrapper or explicitly select the disposable test target. The Android wrapper writes a temporary Dart-define allowlist. Shell-injected service settings never supplement an absent device-profile value for the protected service groups. Hosted startup accepts injected values before falling back to the production file.

The offline environment check supports isolated profiles with different key sets. It reports missing values by setting name and checks the local Android registration, API address, signing, and public/private bucket separation. Reachability and application behavior require separate runtime tests.

R2 derives its official S3 endpoint from the account and jurisdiction. Supported choices are `default`, `eu`, `us` and `fedramp`. An explicit endpoint must match the expected HTTPS origin. Store the R2 S3 Access Key ID and Secret Access Key in the root profile consumed by the launcher. Copy the distinct value for each field from the R2 token page and keep both outside client builds. Use `R2_BUCKET_NAME` for private account media and `R2_PUBLIC_BUCKET_NAME` for public catalog artifacts. Set the private bucket's anonymous access to Disabled. A missing private bucket disables private operations while a separately valid public catalog remains available. Conflicting bucket names are rejected. The in-memory fixture adapter is available to isolated development with no R2 settings. [Cloudflare R2 authentication](https://developers.cloudflare.com/r2/api/tokens/)

The optional automatic publisher uses CATALOG_AUTO_PUBLISH_ENABLED and PLACES_CATALOG_SNAPSHOTS_ENABLED. Both default to disabled. CATALOG_PUBLISH_INTERVAL_MS defaults to 300000 milliseconds and accepts 60000 to 3600000. Confirm expected R2 account and distinct public and private bucket identifiers before enabling it. A shared device profile cannot start the publisher. A development distribution URL may use r2.dev. Production uses an approved CDN origin.

The Flutter build wrapper supports the existing catalog compressed-byte, expanded-byte and record ceilings. Their defaults are 64 MiB, 256 MiB and 250000 records. The isolated device wrapper also accepts the explicit compact API replay flag. The three retired OSM raster variables no longer enter a client build. MapLibre uses the vector settings above.
