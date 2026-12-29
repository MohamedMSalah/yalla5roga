# Task Record: Discover & Message Cards v2 (Ported onto `origin/main`)

- **Task ID**: `discover-and-message-cards-v2`
- **Owner**: AI Agent (Antigravity)
- **Branch / Base**: `feature/discover-and-message-cards-v2` from `origin/main` (`c8a5e3e2874e0b2b92a3ed8032c126dc81880465`)
- **Canonical Reference Source**: `feature/discover-and-message-cards` (`.discover-cards/app`, preserved untouched)
- **Commit / Push Status**: Local branch only — awaiting user review and approval before any merge or cleanup.

## Summary of Ported Features

1. **Additive Backend Group `avatars` Field** (`backend/src/types/groups/group.types.ts`, `backend/src/datasources/groups/group.datasource.ts`, `backend/src/config/swagger.ts`, `docs/API_CONTRACTS.md`):
   - `GroupDatasource.findByUserId` returns up to 2 ready active member avatar references (`avatars?: string[]`) in caller-scoped responses.
   - No database migration required; strictly additive and backward compatible.
2. **Cairo Nightlife v2 Group Card Message Preview & Preview Avatars** (`flutter/lib/features/groups/domain/entities/group.dart`, `group_card.dart`, `groups_list.dart`, `flutter/lib/core/localization/l10n.dart`):
   - Preserves the entire Cairo Nightlife v2 `GroupCard` design (`AppHero`, owner crown, unread pill, `AppAvatarStack`, stat badge, `GroupActivityIndicators`).
   - Adds `Group.previewAvatars` (no synthetic `GroupMember` objects; preserves backward compatibility with legacy `preview_*` snapshots).
   - Projects latest inbox chat message per group into `GroupCard.message` (`_GroupMessageLine`, RTL BiDi-isolated and ellipsized for large text scales).
3. **Stacked / Expandable `ChatNotificationCard`** (`flutter/lib/features/notifications/presentation/widgets/cards/chat_notification_card.dart`, `notifications_page.dart`, `notifications_list.dart`, `notifications_app_bar.dart`, `notifications_filter_bar.dart`, `docs/NOTIFICATIONS.md`):
   - Groups outing-chat notifications per Today/Earlier section with expandable older messages and separate stack/message counts.
4. **Discover & Outings Landmark Resolution + "Create Outing Here"** (`flutter/lib/core/widgets/landmark_sheet.dart`, `landmark_details.dart`, `discover_map_provider.dart`, `discover_place_carousel.dart`, `discover_page.dart`, `create_outing_location_step.dart`, `outing_location_map.dart`, `docs/MAP_DISCOVERY.md`):
   - Preserves the unified `AppMap` platform (`MapConfig.outingPicker`, `MapConfig.discover`).
   - Resolves catalog landmarks by ID with lifecycle/stale-request guards to focus the carousel card via `revealPlace` (keeping `revealBranch` alias).
   - Adds `LandmarkAction.createOuting` ("Create Outing Here") on map-only landmark sheets and `landmarkPoint(...)` handoff using existing selection limits in Create Outing.

## Verification

- Backend: `pnpm install --frozen-lockfile`, `pnpm typecheck`, `tests/group-avatars.test.ts`, `tests/group-activity.test.ts`.
- Flutter: `flutter pub get`, `flutter analyze`, and widget tests covering `discover_cards_notification_verify_test.dart` (with `L10n.delegate` enabled for real Arabic RTL 2.0x verification), `group_card_message_preview_test.dart`, `landmark_details_test.dart`, `discovery_atlas_test.dart`, `notification_open_test.dart`, `notification_payload_test.dart`, and `app_map_platform_test.dart`.
