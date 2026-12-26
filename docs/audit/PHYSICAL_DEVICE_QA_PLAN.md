# Yalla 5roga — Two-Device Physical QA Test Plan

**Date:** 2026-12-25  
**Target Release:** `1.0.0+2` (Android `versionCode: 2`, backend commit `a39a8f3`)  
**Target APK:** `flutter/build/app/outputs/flutter-apk/app-production-release.apk` (universal signed release build)  
**Target API:** `https://<production-api-host>`  
**Status:** **READY — Awaiting connected physical Android devices and explicit user authorization**

> [!IMPORTANT]
> Do **not** launch physical devices or install the APK until both test phones are connected and authorized. Verify the APK SHA-256 checksum against `release-metadata-production.json` before sideloading.

---

## 1. Test Environment & Pre-QA Setup

| Item | Device A (Primary / Host) | Device B (Secondary / Peer) |
|---|---|---|
| Role | Group creator, Outing organizer, Multi-device owner (in Section 5) | Invited member, Outing participant, Same-account peer (in Section 5) |
| Suggested Profile | Newer Android (Android 13–15, `arm64-v8a`) | Older / smaller-screen Android (Android 9–12, `armeabi-v7a` or compact display) |
| Locale Defaults | Start EN (LTR), then switch to AR (RTL) | Start AR (RTL), then switch to EN (LTR) |
| Theme Defaults | Light mode -> Dark mode | Dark mode -> Light mode |
| Accounts | Test Account A (`+201x` verified phone) | Test Account B (`+201x` verified phone) |

**Pre-QA Checks:**
1. Verify APK checksum:
   ```powershell
   Get-FileHash -Algorithm SHA256 flutter\build\app\outputs\flutter-apk\app-production-release.apk
   ```
   Match against `flutter/build/app/outputs/flutter-apk/release-metadata-production.json`.
2. **Clean install check (Device A):** Uninstall any prior build, install `app-production-release.apk`, confirm app icon, splash screen, and API target (`https://<production-api-host>`).
3. **Upgrade install check (Device B, if `1.0.0+1` is installed):** Install `app-production-release.apk` over `1.0.0+1` (same release signing certificate); verify session persistence and zero crash on first launch.
4. **Firebase Note:** Phone Auth (Egypt `EG`) is active (`10 SMS/day` Spark limit — use Firebase test phone numbers for repeatable QA). **Google Sign-In is currently disabled in Firebase Console**; mark Google Sign-In N/A / Blocked unless explicitly enabled beforehand.

---

## 2. Authentication & Egyptian Phone Normalization

| ID | Scenario | Device | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| AUTH-01 | Sign up / login with `+201x` | A | Enter `+2010xxxxxxxx` and valid password / OTP | Signs in cleanly, canonical phone stored as `+2010xxxxxxxx` | [ ] |
| AUTH-02 | Login with local `01x` format | B | Log in using `010xxxxxxxx` | Backend normalizes to `+2010xxxxxxxx`, opens same account | [ ] |
| AUTH-03 | Login with bare `1x` format | A | Log out, log in using `10xxxxxxxx` | Normalizes to `+2010xxxxxxxx`, opens same account | [ ] |
| AUTH-04 | Invalid phone format rejection | A | Try `12345` or `+15551234567` (if restricted) | Clear inline validation error; no crash or silent normalization | [ ] |
| AUTH-05 | Account switching & logout | A | Sign out of A, sign in as B, inspect cached locations/groups/chats | Zero stale data leaked from A (SQLite cache cleared on logout) | [ ] |
| AUTH-06 | Legacy token clearing | B | Upgrade or simulate expired session | Redirects cleanly to login screen without redirect loop | [ ] |

---

## 3. Mandatory Saved Location Onboarding & Deletion Enforcement

| ID | Scenario | Device | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| LOC-01 | New user without saved locations | A | Sign in with fresh account (0 locations) | Immediately lands on mandatory `AddEditLocationPage` setup gate; cannot reach Home | [ ] |
| LOC-02 | Android Back button blocking | A | Press hardware/gesture Back repeatedly on mandatory setup screen | Cannot dismiss or bypass setup gate | [ ] |
| LOC-03 | Deep link / push tap interception | A | While on mandatory setup screen, open group/outing deep link or tap push notification | Remains blocked on mandatory location setup until ≥1 valid location is saved | [ ] |
| LOC-04 | Existing user with 0 locations | B | Sign in with pre-existing account having 0 saved locations (even if old cache had flag=true) | Backend authoritative state triggers mandatory setup immediately | [ ] |
| LOC-05 | First saved location completion | A | Pick map point / search address, save as `Home` | Gate unlocks immediately, routes to Home; `Home` persists after force-stop & reopen | [ ] |
| LOC-06 | Delete non-default location | A | Add `Work`, delete `Work` while `Home` remains | User stays in app; `Home` remains default | [ ] |
| LOC-07 | Delete default location with another present | A | Set `Home` as default, add `Work`, delete `Home` | `Work` promoted / user remains in app with ≥1 valid location | [ ] |
| LOC-08 | Delete last saved location | A | Delete the sole remaining saved location | Immediately redirects to mandatory location setup screen; Back button cannot bypass | [ ] |
| LOC-09 | Backend error ≠ empty list | A | Throttle/disconnect network during refresh on Home with valid saved location | Shows offline/retry state — **never** falsely forces mandatory onboarding | [ ] |

---

## 4. Runtime Permissions

| ID | Permission | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|
| PERM-01 | Location (While using) | Grant on first prompt | Map centers on current GPS point; travel time & route preview work | [ ] |
| PERM-02 | Location (Denied once) | Deny on prompt, retry action | Graceful fallback explanation and manual map pan/search still works | [ ] |
| PERM-03 | Location (Permanently denied) | Deny twice -> tap Settings link | Opens Android App Settings; returning updates permission state cleanly | [ ] |
| PERM-04 | Notifications (Android 13+) | Grant / Deny `POST_NOTIFICATIONS` | Grant enables push + reminders; Deny shows clear status in Notification Settings | [ ] |
| PERM-05 | Contacts | Grant / Deny when inviting friends | Grant shows phone contact picker; Deny allows manual `+201x`/`01x` entry | [ ] |
| PERM-06 | Camera / Gallery | Change profile photo or group cover | Image uploads to R2, compresses cleanly, renders on both devices | [ ] |

---

## 5. Multi-Device Synchronization, Offline Mode & Cache Resilience

| ID | Scenario | Devices | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| SYNC-01 | Add location on A, observe B | A + B (same user) | Both logged into Account A; add `Club` on A | B updates automatically via Socket.IO / reconciliation without manual restart | [ ] |
| SYNC-02 | Delete last location on A while B is on Home | A + B (same user) | On A delete last saved location while B is open | B receives sync event and redirects to mandatory location setup (no crash) | [ ] |
| SYNC-03 | Stale SQLite cache on cold start | B | Delete last location on A while B is killed/offline; reconnect B and cold-start | B fetches authoritative backend state and enforces mandatory setup | [ ] |
| SYNC-04 | Airplane mode cold start | A | Force-stop A, enable Airplane Mode, open app | Loads gracefully from cache or offline banner without forcing onboarding falsely | [ ] |
| SYNC-05 | Reconnect after Airplane Mode | A | Disable Airplane Mode after 60s | Banner clears, pending state reconciles cleanly via REST + Socket.IO | [ ] |

---

## 6. Groups & Invitations

| ID | Scenario | Devices | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| GRP-01 | Create group | A | Create `Cairo Weekend` group with cover image | Appears in A's groups immediately | [ ] |
| GRP-02 | Invite by phone (`01x` / `+201x`) | A -> B | A invites B using `010xxxxxxxx` | B receives in-app & push invitation | [ ] |
| GRP-03 | Accept invitation | B | B taps invitation and accepts | B joins group; A sees B in member list in real time | [ ] |
| GRP-04 | Decline / remove / re-invite | A + B | Test decline flow on secondary group | Clean state sync, no ghost memberships | [ ] |

---

## 7. Outings, Outing Details Redesign & Departure Reminders Consolidation

| ID | Scenario | Devices | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| OUT-01 | Create outing | A | Create outing inside `Cairo Weekend` with date/time & place | Visible to both A and B | [ ] |
| OUT-02 | Outing Details redesign check | A + B | Open Outing Details page | Matches redesigned hero/cards/participants row/chat bar; **zero overflow** | [ ] |
| OUT-03 | Starting point removed from Outing Details | A + B | Inspect full scroll of Outing Details | No starting point editor present on Outing Details page | [ ] |
| OUT-04 | Departure reminders moved exclusively to Notification Settings | A | Inspect Outing Details, then navigate to Notification Settings | Absent on Outing Details; fully configurable inside Notification Settings | [ ] |
| OUT-05 | Voting & RSVP | A + B | Submit place vote and RSVP (`Going`/`Maybe`/`Can't Go`) | Counts update accurately on both devices | [ ] |
| OUT-06 | Unified Directions & Route Preview | A | Tap Directions from Outing Details | Opens unified Route Preview backed by Valhalla; shows ETA & distance | [ ] |
| OUT-07 | External navigation handoff | A | Tap external navigation action (Google Maps / Waze intent) | Launches external map app with correct destination coordinates | [ ] |
| OUT-08 | Arrival tracking | A + B | Toggle/verify arrival status section | Updates live without UI jitter | [ ] |

---

## 8. Real-Time Chat & Socket.IO

| ID | Scenario | Devices | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| CHAT-01 | Bidirectional messaging | A + B | Send EN and AR messages back and forth in outing chat | Instant real-time delivery, exact chronological ordering, zero duplicates | [ ] |
| CHAT-02 | Typing indicator | A + B | Type on A without sending | B shows typing indicator; clears when stopped or sent | [ ] |
| CHAT-03 | Unread chat badge | A + B | B leaves outing chat to Outing Details; A sends 2 messages | Unread badge on Outing Details chat bar increments to `2`; clears on open | [ ] |
| CHAT-04 | Background / foreground reconnect | B | Background B for 30s; A sends 3 messages; resume B | B reconnects Socket.IO and reconciles all 3 missed messages with 0 loss/dups | [ ] |
| CHAT-05 | Network drop recovery | B | Toggle Wi-Fi/mobile data off for 15s, send message on A, restore on B | Missed message appears immediately after reconnection | [ ] |

---

## 9. Notifications, Smart Meetup & Places/Routing

| ID | Scenario | Devices | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|---|
| NOTIF-01 | Push delivery & deep link tap | A -> B | Lock B, trigger outing invite or chat message from A, tap notification | Opens exact target screen (or mandatory location gate if 0 locations) | [ ] |
| NOTIF-02 | Departure reminder toggle persistence | A | Toggle reminder setting & lead time in Notification Settings; restart app | Preference persists across restarts | [ ] |
| MEET-01 | Smart Meetup calculation | A + B | Open Smart Meetup with A & B having distinct Cairo saved locations | Returns Valhalla-powered midpoint suggestions with travel times for both | [ ] |
| PLC-01 | Places catalog & map rendering | A | Open Discover / Map, pan/zoom Cairo, filter category & vibe | Map tiles, pins, place details, and images load smoothly | [ ] |
| PLC-02 | Search & debounce | A | Search Arabic and English place names | Fast accurate results, no flickering or HTTP 429 burst | [ ] |

---

## 10. Localization, Theme, Layout & Accessibility Matrix

| ID | Check | Steps | Expected Result | Pass/Fail |
|---|---|---|---|---|
| UX-01 | English (LTR) + Light Mode | Inspect Home, Saved Locations, Outing Details, Notification Settings, Chat | Clean typography, contrast, alignment | [ ] |
| UX-02 | English (LTR) + Dark Mode | Same screens in Dark Mode | Readable surfaces, icons, borders, map dark style | [ ] |
| UX-03 | Arabic (RTL) + Light Mode | Switch language to Arabic | Full RTL mirroring, proper Arabic fonts, zero clipped text or reversed icons | [ ] |
| UX-04 | Arabic (RTL) + Dark Mode | Same screens in Dark Mode | Crisp contrast, RTL alignment, bidirectional EN/AR chat text | [ ] |
| UX-05 | Small screen & large font scaling | Enable Android Display Size Large + Font Size 1.3x–1.5x on compact phone | Zero `RenderFlex overflowed`, scrollable sheets, tappable CTAs | [ ] |
| UX-06 | TalkBack / Semantics | Enable TalkBack on Outing Details, Location Setup, and Chat | Buttons/badges expose clear labels; ≥48dp touch targets | [ ] |

---

## 11. Sign-Off & Bug Triage

- **P0 (Blocker — Hold public rollout):** Crash, auth bypass, bypassable mandatory location gate, data loss, lost chat messages, broken migration/sync.
- **P1 (High — Fix before broad rollout):** Broken notification tap, wrong RTL mirroring, unreadable dark mode text, severe overflow on compact screen.
- **P2 (Minor — Track in follow-up):** Visual polish, micro-copy tweaks, animation jitter.

| Area | Tester | Date | Result | Notes / Ticket IDs |
|---|---|---|---|---|
| Auth & Phone Normalization | | | PASS / FAIL | |
| Mandatory Location Gate & Multi-Device Sync | | | PASS / FAIL | |
| Groups, Outings & Redesign | | | PASS / FAIL | |
| Chat, Socket.IO & Unread Badge | | | PASS / FAIL | |
| Notifications & Departure Reminders | | | PASS / FAIL | |
| Smart Meetup, Places & Routing | | | PASS / FAIL | |
| EN/AR RTL, Dark/Light & Accessibility | | | PASS / FAIL | |
