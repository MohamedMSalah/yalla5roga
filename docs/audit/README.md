# Historical verification evidence

These reports describe particular revisions and environments. Use the [documentation index](../README.md) for current setup and architecture.

- [Database V2 evidence](../database-v2/verification-report.md) and [account preservation](../database-v2/user-preservation-report.md) record schema and recovery verification.
- [Flutter V2 verification](FLUTTER_DATABASE_V2_VERIFICATION.md), [API coverage](FLUTTER_DATABASE_V2_API_COVERAGE.md) and [database-to-client coverage](../database-v2/flutter-data-coverage.md) record the client cutover evidence and open release gates.
- [Database V2 account erasure](ACCOUNT_ERASURE_V2.md) records the deletion lifecycle, phone reuse, and verification scope.
- [Smart Meetup Database V2 backend verification](SMART_MEETUP_DATABASE_V2_BACKEND.md) records the reviewed network search and remaining client handoff.
- [Smart Meetup release readiness](SMART_MEETUP_PHASE_5_RELEASE_READINESS.md) records earlier release gates and test limits.
- [Production readiness](PRODUCTION_READINESS.md), [device checks](PHYSICAL_DEVICE_TESTING_REPORT.md) and [observability results](OBSERVABILITY_RESULTS.md) capture earlier operational evidence.
- [Prisma and Neon performance audit](PRISMA_NEON_PERFORMANCE_2026-12-05.md) records measured database plans, startup changes, and outstanding network benchmarks.
- [Startup, API, Prisma and local-sync optimization](STARTUP_API_PRISMA_SYNC_OPTIMIZATION_2026-12-07.md) records the duplicate drafts read removal, batched draft persistence, FCM refresh coalescing, and notification query concurrency.
- The remaining phase reports, fixtures and result files retain revision-specific findings or support existing verification scripts. Use Git history for removed plans and redundant snapshots.

## Earlier verification by area

These reports describe their original test targets and revisions.

### Release and service verification

- [Backend full integration audit](BACKEND_FULL_INTEGRATION_REPORT.md)
- [Baseline Audit — Product Scenario Compliance](BASELINE_AUDIT.md)
- [Deployment preparation verification](DEPLOYMENT_PREPARATION.md)
- [Environment configuration and service audit](ENVIRONMENT_CONFIGURATION_AND_SERVICE_AUDIT.md)
- [GitHub and Neon synchronization — 2026-11-14](GITHUB_NEON_SYNC.md)
- [Neon migration review and GitHub release — 2026-11-14](NEON_GITHUB_RELEASE.md)
- [Phase 7/8 and current integration changes — release verification](PHASE_7_8_RELEASE.md)
- [Production service configuration](PRODUCTION_SERVICE_CONFIGURATION.md)
- [Release APK build and Neon deployment — 2026-11-14](RELEASE_APK_NEON_DEPLOYMENT.md)

### Social, notifications and offline workflows

- [Chat OpenAPI verification](CHAT_REALTIME_OPENAPI_VERIFICATION.md)
- [Group phone membership investigation and fix](GROUP_PHONE_MEMBERSHIP_FIX.md)
- [Home, group leave and Settings updates — 2026-11-14](HOME_GROUP_SETTINGS_UPDATES.md)
- [Notifications app-bar action, loading bars and scheduled arrivals — 2026-11-15](NOTIFICATIONS_ARRIVAL_UPDATES.md)
- [Offline and realtime handling — 2026-11-11](OFFLINE_REALTIME_REPORT.md)
- [Group and outing feature audit](OUTING_GROUP_FEATURES_VERIFICATION.md)
- [No response RSVP and live voting countdown](RSVP_COUNTDOWN_UPDATES.md)
- [Saved place cards and My Saved filter](SAVED_PLACES_UI.md)
- [Voting deadline selector](VOTING_DEADLINE_SELECTOR.md)
- [WhatsApp group invitation templates](WHATSAPP_GROUP_INVITATION_TEMPLATES.md)

### Discover, mapping and catalog

- [Discover and notifications polish — 2026-11-15](DISCOVER_MAP_POLISH.md)
- [Flutter API Request Optimization Report](FLUTTER_API_REQUEST_OPTIMIZATION_REPORT.md)
- [MapLibre implementation — 2026-11-14](MAPLIBRE_MAP.md)
- [Nationwide place synchronization verification](NATIONWIDE_PLACE_SYNC_VERIFICATION.md)
- [Home and Discover place performance](PLACES_HOME_DISCOVER_PERFORMANCE.md)
- [Multi-branch places](PLACE_BRANCHES.md)
- [Place Details implementation report — 2026-12-05](PLACE_DETAILS_IMPLEMENTATION_REPORT.md)
- [Place details reference redesign — 2026-11-15](PLACE_DETAILS_REFERENCE.md)
- [Place ratings and reviews verification](PLACE_REVIEWS_VERIFICATION.md)

### Smart Meetup

- [Smart Meetup governorate search verification](SMART_MEETUP_CITY_SEARCH_VERIFICATION.md)
- [Phase 5.4 Smart Meetup discovery verification](SMART_MEETUP_DISCOVERY_VERIFICATION.md)
- [Smart Meetup incremental search verification](SMART_MEETUP_INCREMENTAL_SEARCH_VERIFICATION.md)
- [Smart Meetup realtime verification](SMART_MEETUP_REALTIME_VERIFICATION.md)
- [Smart Meetup road exploration verification](SMART_MEETUP_ROAD_EXPLORATION_VERIFICATION.md)

### Earlier client and cross-layer implementation

- [Confirmed fixes implementation and OpenAPI verification](CONFIRMED_FIXES_IMPLEMENTATION_REPORT.md)
- [Phase 1 — Modern Social Flutter foundation](PHASE_1_FOUNDATION.md)
- [Phase 3 outing planning implementation](PHASE_3_OUTINGS.md)
- [Phase 4 — Discover, shared maps and Special Events](PHASE_4_UI_UX.md)
- [Phase 5 — Outing chat and notifications](PHASE_5_UI_UX.md)
- [Phase 6 — Settings, saved/history and authentication](PHASE_6_UI_UX.md)
- [Phase 7 & 8 — Final polish, integration audit and organization](PHASE_7_8_FINAL_REPORT.md)

### Database history

- [Database refactoring plan](database/DATABASE_REFACTORING_PLAN.md)
