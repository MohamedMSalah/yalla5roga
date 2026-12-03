> **Historical.** Audit evidence for the recorded revision. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# Smart Meetup governorate search verification

Verified on 29 November 2026 using the served OpenAPI document, an isolated Express process, disposable PostgreSQL 18.6 and Flutter widget tests.

## Database and rollout

The additive migration assigns places using coordinate containment in the catalog's existing Cairo and Giza OpenStreetMap governorate boundaries. It leaves ambiguous, missing and outside-boundary points unassigned. It preserves existing city text, import metadata and session filters. Existing sessions need the planner to select at least one governorate. The production read-only projection returned the following counts.

| ISO 3166-2 region | Active | Other | Total |
| --- | ---: | ---: | ---: |
| Cairo Governorate (`EG-C`) | 7,781 | 9 | 7,790 |
| Giza Governorate (`EG-GZ`) | 3,826 | 1 | 3,827 |
| Unresolved | 0 | 0 | 0 |
| **Total** | **11,607** | **10** | **11,617** |

The projection found zero differences from populated Cairo and Giza import-region metadata. It ran read-only on the configured Neon target. The preflight found 35 applied migrations, a checksum mismatch for `20261127000100_meetup_results` and two earlier pending migrations for realtime and departure reminders. The new city migration is also pending in Neon. Production deployment remains blocked on reconciling migration history and completing the required production recovery and rehearsal workflow.

The local restore verified 59 tables and 23,373 rows before rehearsing the exact SQL, including 11,617 synthetic places. All restored checksums matched, and the rehearsal rolled back. Prisma then deployed all 38 migrations to the disposable database with no schema difference. A post-migration backup restored 61 tables and 23,376 rows with matching checksums. Both release-style backups contained synthetic data. Four additional boundary fixtures verified that display names cannot determine assignment, missing and outside coordinates stay unassigned, and moving a place changes its assignment. The new place and rating indexes were valid.

A full-size local smoke test selected both governorates and returned five recommendations in 485 ms with zero routes. Two synthetic records remained unassigned as expected.

## API and Flutter

- Eleven focused backend checks passed. The Swagger-backed requests accepted Cairo only, Giza only and both. They rejected empty, malformed, unknown and inactive city IDs.
- The catalog checks preserved optional category and budget, minimum rating, evidenced price comparisons, planned opening hours, owner controls and privacy. The result can publish before any routes are available. A two-hour, 150 km fixture journey stayed on the top-ranked venue and was stored as informational metrics without entering the public payload.
- Flutter analysis reported zero issues. Ten focused Flutter tests passed. The preference sheet rendered at a 340-pixel width in English LTR and Arabic RTL, in light and dark themes. Tests exercised chip selection, Apply and search gating, preserving selected cities on Reset, and optional place filters. The full device app and live route provider remain unverified.

## Documentation updates

The API, business rules, user journey and architecture documents reflect the current flow. The database relationship diagram and Smart Meetup sequence diagrams show selected governorates and the catalog calculation.

## Modified files

### Backend and database

- `backend/prisma/migrations/20261129000000_meetup_search_regions/migration.sql`
- `backend/prisma/schema.prisma`
- `backend/scripts/database-backup.ts`
- `backend/src/config/meetup-openapi.ts`
- `backend/src/config/meetup-optimization-policy.ts`
- `backend/src/repositories/meetups/meetup-calculation.repository.ts`
- `backend/src/repositories/meetups/meetup-preferences.repository.ts`
- `backend/src/services/meetups/meetup-candidate-filter.service.ts`
- `backend/src/services/meetups/meetup-candidate-ranking.service.ts`
- `backend/src/services/meetups/meetup-invalidation.service.ts`
- `backend/src/services/places/public-place.ts`
- `backend/src/types/meetups/meetup-preferences.ts`
- `backend/src/types/meetups/meetup-result.ts`
- `backend/src/usecases/meetups/meetup-preferences.usecases.ts`
- `backend/src/usecases/meetups/meetup-result.usecases.ts`
- `backend/src/usecases/meetups/meetup-session.usecases.ts`
- `backend/src/validators/meetups/meetup-preferences.validator.ts`
- `backend/tests/meetup-preferences.test.ts`
- `backend/tests/meetup-results.test.ts`
- `backend/tests/smart-meetup-realtime.test.ts`
- `backend/tests/smart-meetup.test.ts`

### Flutter

- `flutter/lib/core/localization/l10n.dart`
- `flutter/lib/features/outings/presentation/widgets/smart_meetup_location_source.dart`
- `flutter/lib/features/smart_meetup/data/datasources/smart_meetup_remote_datasource.dart`
- `flutter/lib/features/smart_meetup/data/models/meetup_preferences_model.dart`
- `flutter/lib/features/smart_meetup/data/models/meetup_session_model.dart`
- `flutter/lib/features/smart_meetup/data/repositories/smart_meetup_repository_impl.dart`
- `flutter/lib/features/smart_meetup/domain/entities/meetup_preferences.dart`
- `flutter/lib/features/smart_meetup/domain/repositories/smart_meetup_repository.dart`
- `flutter/lib/features/smart_meetup/presentation/pages/group_smart_meetup_page.dart`
- `flutter/lib/features/smart_meetup/presentation/pages/quick_meetup_page.dart`
- `flutter/lib/features/smart_meetup/presentation/pages/smart_meetup_results_page.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/meetup_preferences_provider.dart`
- `flutter/lib/features/smart_meetup/presentation/providers/smart_meetup_provider.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/applied_preferences_bar.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/meetup_preference_chips.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/meetup_preferences_bottom_sheet.dart`
- `flutter/lib/features/smart_meetup/presentation/widgets/meetup_preferences_summary.dart`
- `flutter/test/meetup_preferences_test.dart`

### Documentation

- `docs/API_CONTRACTS.md`
- `docs/BACKEND_ARCHITECTURE.md`
- `docs/BUSINESS_LOGIC.md`
- `docs/DATABASE_ARCHITECTURE.md`
- `docs/FLUTTER_ARCHITECTURE.md`
- `docs/PRODUCT_SCENARIOS.md`
- `docs/SYSTEM_DESIGN.md`
- `docs/USER_SCENARIOS.md`
- `docs/audit/SMART_MEETUP_CITY_SEARCH_VERIFICATION.md`
