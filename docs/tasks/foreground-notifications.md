# Foreground and Android 7–16 system notifications

Branch: `fix/foreground-notifications` based on `origin/main` (`e19a57711d88041fad462c8fe8aebc5fabd13cf5`).

## Changes

- Keep all eligible push categories visible while the app is open (`LocalNotificationsService`, `AppDependencies`, removed unused visibility accessors in `OutingChatProvider` and `SocketSmartMeetupRealtime`, removed category priority rule in `PushNotificationPayload`).
- **Android 8–16 (`API 26–36`) channel immutability:** Upgrade the 7 Android notification channels to `yalla_*_v2` with `Importance.high`, update `AndroidManifest.xml` default channel to `yalla_outings_v2`, add additive migration `20261230120000_fcm_renderer_v3` allowing `renderer_version = 3`, accept `notificationVersion: 3` in FCM token registration, partition `PushChannel` multicast batches between `v2` (`renderer_version >= 3`) and `v1` (`renderer_version < 3`) channels, fall back from `notificationVersion: 3` to `2` on HTTP 400 in `FcmTokenRemoteDataSource`, and remove/recreate `_v1` channels in `LocalNotificationsService` via `onRendererVersionRegistered`.
- **Android 7.0–7.1 (`API 24–25`) background priority:** Set `android.notification.priority: "high"` on all non-control Android notifications in `native-push-payload.ts`.
- **Android 13–16 (`API 33–36`) permission flow:** Restore launch `POST_NOTIFICATIONS` prompting in `MainShell` (no-op once granted or on Android 7–12), prompt for OS permission after enabling the master switch in `NotificationMasterSwitch` while keeping the account preference independent of OS grant, and refresh the FCM token on resume in `PermissionsPage` when notification access is granted.
- **Foreground `departure_reminder` revalidation:** Add `allowSentDepartureReminder` option to `resolvePush` and enable it only from `NotificationStateUseCase.systemPayload`, preventing alerts already marked `sent` after FCM acceptance from being cancelled in the foreground.
- **Preference & channel routing fixes:** Gate `outing_invite` on `invitationNotifications` independent of `outings` in `resolvePush`, and route all `smart_meetup*` types (including `smart_meetup_changed`) to the `groups` channel in `PushNotificationPayload`.

## Documentation

Updated `docs/NOTIFICATIONS.md`, `docs/API_CONTRACTS.md`, `docs/PRODUCT_SCENARIOS.md`, `docs/SYSTEM_DESIGN.md`, and `docs/USER_SCENARIOS.md`.

## Verification

- **Flutter formatting:** `dart format --output=none --set-exit-if-changed` passed on all 8 modified production Dart files; formatted ignored local `test/foreground_alerts_test.dart`.
- **Flutter static analysis:** `dart analyze lib` exited 0 with 0 errors and 0 warnings (60 pre-existing informational findings).
- **Flutter notification tests:** `flutter test --no-pub` passed **82/82 tests** across all 7 notification test suites (including 39 event types, mentions, `smart_meetup_changed`, silent controls, disabled preferences, account isolation, OS-disabled state, `_v2` channel creation, `_v1` fallback/deletion helpers, and `notificationVersion` 3 → 2 HTTP 400 fallback).
- **Backend typecheck:** `pnpm install --frozen-lockfile` + `pnpm run typecheck` (`tsc --noEmit`) exited 0.
- **Backend notification unit tests:** `node --import tsx --test tests/notifications-android-compat.test.ts` passed **5/5 tests** (39 visible event types across `v1`/`v2` channels with high priority, silent control events, `partitionTokensByChannelVersion`, `resolvePush` `allowSentDepartureReminder`, and `outing_invite` preference gating).
- **Graphify:** `graphify update .` exited 0 (18,036 nodes, 32,835 edges, 412 communities).

## Limitations & Deployment Notes

- Tests are local under the repository ignore policy (`flutter/test/` and `backend/tests/` are gitignored and not committed).
- Apply additive migration `20261230120000_fcm_renderer_v3` before deploying the updated backend so `notificationVersion: 3` registrations persist cleanly (older backends trigger automatic client fallback to `notificationVersion: 2`).
- Physical/emulator Android 7–16 and live FCM/APNs end-to-end delivery checks remain unrun in this session.
