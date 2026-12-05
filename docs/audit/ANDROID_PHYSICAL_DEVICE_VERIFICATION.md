# Android physical-device verification

Date: 2026-12-04 (Africa/Cairo). Target: Samsung Galaxy A56. Scope: existing ARM64 device release APK, with development endpoints if reachable.

The existing Flutter APK output `app-arm64-v8a-device-release.apk` was located (44,935,647 bytes). The sandbox denied access to the installed Android platform tools. Device access is being checked separately.

## Device and APK

- ADB confirmed the Galaxy A56 (`SM-A566B`, Android 17, `arm64-v8a`).
- Device APK metadata: `com.example.yalla_5roga` 1.0.0 (2001), SHA-256 `2948244506ba335aae185aba48e3f4137f530424102592005351fb5bf99a99c5`.
- The phone initially had build 1 under the same package with app data present. Started an in-place release install to preserve that data.
- In-place install succeeded and Android cold-started to the sign-in screen. `am start -W -S` reported 1,556 ms activity launch time and 1,592 ms wait time. Initial memory was 341,535 KiB PSS and 452,476 KiB RSS. These samples cover startup, with no install-phase peak established.
- The existing app data was preserved, so this measurement is the first launch of the tested APK after upgrade. A clean-data first launch still requires separate evidence.
- Startup Logcat recorded one Choreographer message reporting 43 skipped frames. Android `gfxinfo` counted 196 frames, 15 janky (7.65%) and 16 ms P95 in the opening sample. These are Android window statistics, without Flutter UI/raster phase attribution. A later sign-in screen sample measured 357,419 KiB PSS and 440,820 KiB RSS.
- Startup process logs showed no fatal exception or unhandled exception in the sampled output. The retained Android crash/ANR event buffer had no entries matching the package. No catalog progress notification was observed in this opening sample.
- The APK embeds `http://192.168.1.6:3000`. The first host health probe could not connect. Starting the configured development API with its existing shared-services guard for read-only verification.

## Development connectivity and catalog

- The development API started on port 3000. Host probes returned HTTP 200 for `/health` and `/api/places/version`. The server recorded a separate Flutter-origin `GET /api/places/version` with HTTP 200 (1,497 ms), confirming that startup on the phone reached the development API.
- The development server reported its public R2 and CDN configuration absent. Its version response exposed revision 8698 with no manifest URL observed. No artifact transfer or SQLite activation has been observed.
- A subsequent force-stop and relaunch with the development server running reached sign-in again in 1,232 ms (1,235 ms wait). There was no active transfer to interrupt, so this confirms relaunch only.

## Priority results

| Scenario | Result |
| --- | --- |
| Automatic first-launch catalog download and SQLite install | **Blocked.** The phone fetched the catalog head over the development API. The API returned an empty `manifest_url` and had no public CDN configured. No clean-data launch was attempted because the package already held user data. |
| Responsiveness during download and SQLite installation | **Untested.** Neither phase was observed. As a foreground smoke check, tapping Sign Up on the live development connection rendered the registration form. No form was submitted. |
| Native progress notification, pause and resume | **Untested.** No transfer or matching progress notification was observed while notification permission was granted. The original denied permission was restored. |
| Force-stop and download recovery | **Partial.** Force-stop and cold relaunch succeeded. Recovery from an interrupted transfer remains untested. |
| Places appearing in Discover | **Blocked.** The app reached sign-in and no authorized disposable session was available. A complete catalog was not observed. |
| Arabic, English and fuzzy search, filters, map markers | **Untested.** Discover was inaccessible from the signed-out state. |
| Airplane-mode search and filtering | **Untested.** No installed catalog or Discover session was verified. Airplane mode was not changed. |
| Startup, memory and frames | **Measured for sign-in startup only.** Cold activity launches were 1,556 and 1,232 ms. The opening Android frame and two memory samples are above. Install duration, peak memory and install-phase Flutter frame performance remain unmeasured. |
| Logcat | **Sampled.** The opening run logged skipped frames. The closing app-process sample contained no matching fatal or unhandled exception lines, and the retained crash and ANR buffers contained no matching package entries. |

Physical-device catalog acceptance remains open. The existing APK was reused without a rebuild. The test used read-only development API requests, preserved device app data, and changed no application code.

## Follow-up with the backend running

On 2026-12-04 at 20:13 Cairo time, backend readiness returned HTTP 200 and the Galaxy A56 cold relaunched in 650 ms by Android's activity timer (654 ms wait). The app-process sample contained 167 Logcat lines and no matching fatal or unhandled exception, SQLite error, or catalog exception. The sampled crash and ANR buffers had zero package matches.

The backend logged two aborted Flutter requests around relaunch: places viewport (1.86 s) and notifications (1.71 s). Notifications subsequently returned HTTP 200. The app also made authenticated calls in this follow-up, including user sync (HTTP 200 in 4.27 s). Discover search and offline behavior were outside this log sample. A fresh host probe confirmed catalog revision 8698 still had an empty manifest URL.

## Updated device release, 2026-12-05

The connected Galaxy A56 received the updated ARM64 device release in place through `adb install -r`. Android reported success and retained the original install timestamp. The build remains `1.0.0` (`2001`). The APK is 45,001,183 bytes and its SHA-256 is `9d9ff56740f58cd1542e4d10e96397d290440dfdc2b38a34693d26cd6eab8bcd`. [Updated ARM64 APK](../../flutter/build/app/outputs/flutter-apk/app-device-arm64-v8a-release.apk)

The previous build cold-launched in 758 ms in this session. After dismissing the package-update activity, the updated build cold-launched to its own foreground activity in 1,547 ms with a 1,576 ms activity wait. The process sampled at 333,923 KiB PSS and 427,960 KiB RSS. The frame sample had one rendered frame and does not support a comparison. A 258-line sample from the app process had zero matching fatal, unhandled, skipped-frame or SQLite error entries. The device run preserved the existing app installation and data and did not use an emulator.

At the time of this release smoke test, the revision `8699` archive was ready locally and signed R2 operations awaited credential rotation. The subsequent live sync is recorded below. [Catalog acceptance](CATALOG_INFRASTRUCTURE_AND_PHYSICAL_DEVICE_ACCEPTANCE.md)

## Live development catalog sync, 2026-12-05

The operator rotated the credential, and the development API advertised the verified R2 manifest for revision `8699`. The same Galaxy A56 build `2001` used its existing installation and notification permission. The R2 full gzip was 984,701 bytes, with 8,028 places and 8,185 total records.

| Observation | Result |
| --- | --- |
| First physical verification launch | App foreground activity in 905 ms. The development backend logged the phone's version request at 00:38:57 Cairo time, HTTP 200 in 1,186.1 ms. |
| Native application progress | Catalog notification and installation at approximately 4.94 s from launch. Indexing at 6.99 s, activation at 18.16 s and the localized Discover ready notification at 19.16 s. |
| SQLite activation | Android's process memory dump showed the open public SQLite database at 68,528 KiB. No private database rows were inspected. |
| Relaunch and unchanged version | The persisted 68,528 KiB catalog was observable at 2.8 s. The version endpoint returned HTTP 200 in 390.85 ms. There was no observed native transfer or install state during the 14.51 s sample. |
| Error samples | Both app-process samples had zero matched fatal, unhandled or SQLite errors. |

The only advertised archive was revision `8699`. Its manifest contains no incremental delta. Device transfer byte counters, interrupted download recovery, offline queries and automatic live delta application were outside this verification. [Published catalog and infrastructure evidence](CATALOG_INFRASTRUCTURE_AND_PHYSICAL_DEVICE_ACCEPTANCE.md)

## Existing-install recheck on 2026-12-05

ADB confirmed a Galaxy A56 on Android 17 and ARM64. Its current build code was 1, which differs from the historical release above. The warm process held the public SQLite database open. A force-stop and relaunch returned to the main activity with an Android activity wait of 3,039 ms. The immediate process sample reported 336,591 KiB PSS and 422,668 KiB RSS. Android reported notification permission granted and retained the existing install timestamp. These observations leave clean installation time, physical Range recovery and automatic delta activation open. [Connected current results](CATALOG_INFRASTRUCTURE_AND_PHYSICAL_DEVICE_ACCEPTANCE.md)

The USB-connected phone subsequently relaunched after a force-stop with airplane mode enabled and Wi-Fi disabled. The Android activity wait was 5,992 ms. Discover exposed its search field, accepted a fresh `mall` query and displayed two matching result nodes in the accessibility hierarchy. Android showed the public SQLite database open and reported 853,474 KiB PSS at the post-search sample. This is a single warmed query and map process sample. It does not establish peak or steady-state memory. Airplane mode was restored to off and Wi-Fi to on. App data and the installed app package were preserved.

This covers offline relaunch and local text search on an existing catalog. Offline tiles, saved images, Arabic input, physical interrupted transfer, notification actions and the current release APK on the device remain separate checks.
