# Cairo Nightlife v2 UI, Socket.IO Voice Notes & Integrated Release

Branches integrated onto `main`:
- `origin/main` (`d894322a`): PR #2 (Android v1.0.7 README download links) and PR #3 (`709867e5`, Android 7–16 high-priority foreground notifications + `20261230120000_fcm_renderer_v3`).
- `feature/cairo-nightlife-redesign` (`15442272`, merged at `3ff321d5`): Cairo Nightlife theme foundation, modular page widgets, outing name in chat header, and Socket.IO WhatsApp-style voice notes (`20261230000000_chat_voice_messages`).
- `feature/cairo-nightlife-ui-structure` (`d946faf8`): Cairo Nightlife v2 design & structure alignment across Light/Dark and EN LTR/AR RTL, unified `AddEditLocationPage` → `FirstLocationPage`, Step-1 `EditOutingPage` with locked outing name, redesigned Group Chats & Group Info, and removal of standalone `QuickMeetupPage`, `CatalogStatusPage`, and `OfflinePlacesPage`.

## Key Changes

- **Design system & shared widgets:** Updated `AppColors`, `AppPalette`, `AppTheme`, `AppCard`, `AppIconButton`, `CustomButton`, `OutingDateBadge`, and `OutingCard`; added `AppAvatarStack` and `GroupManagementCard`.
- **Unified flows:** `AddEditLocationPage` reuses `FirstLocationPage.add` / `.edit`; `EditOutingPage` reuses `CreateOutingPage.edit` on Step 1 with `nameLocked` (`buildUpdateChanges()` omits `title` and `group_id`).
- **Retired Flutter screens:** Removed `QuickMeetupPage` (+ 7 standalone-only widgets), `CatalogStatusPage`, and `OfflinePlacesPage`. `MeetupEntrySelector` routes straight to Group Smart Meetup; background catalog sync stays silent.
- **Voice notes & backend migrations:** Added `20261230000000_chat_voice_messages` (additive columns on `chat_messages`), `audio-validation.ts` (magic-byte sniffing, 5 MB limit), `outing:recording` and `outing:send_voice` Socket.IO events, and `20261230120000_fcm_renderer_v3` (PR #3).

## Verification on Integrated `main` (`52fa38e8`)

- **Backend:** `tsc --noEmit` PASS, `prisma generate && tsc` PASS (410 compiled JS modules), `prisma validate` PASS (with placeholder URL), offline unit tests PASS (**30 pass, 0 fail, 1 skipped** live DB test).
- **Flutter:** `flutter pub get` PASS, `flutter analyze --no-pub --no-fatal-infos` exited with **0 errors and 0 warnings in `lib/`** (3 errors only in ignored legacy `test/` files referencing removed `OfflinePlacesPage` and pre-voice `OutingChatRepository`).
- **Flutter tests:** 10-file regression suite (`cairo_nightlife_structure_v2_test`, `first_location_layout_test`, `group_details_page_test`, `outing_details_redesign_test`, and 6 notification suites) **112/112 PASS**.

## Gaps & Deployment Notes

- Apply additive migrations `20261230000000_chat_voice_messages` and `20261230120000_fcm_renderer_v3` on Oracle Cloud PostgreSQL 18.7 via `/opt/yalla5roga/deploy/db/manage migrate-deploy` before/with deploying the updated `linux/amd64` backend image.
- Physical device runtime QA (live OTP, mic recording/playback, map gestures, Light/Dark/RTL hardware inspection) remains unrun under the no-auto-launch policy.
