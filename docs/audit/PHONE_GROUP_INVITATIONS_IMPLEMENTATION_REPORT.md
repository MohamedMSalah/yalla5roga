# Yalla 5roga — Phone-Based Group Invitations, WhatsApp Sharing & Pending Notification Recovery Report

**Date:** 2026-12-26  
**Scope:** Group creation & group membership invitations **only** (outing invitations, `outing_phone_invitations`, and `OutingManualInvites` were left untouched)  
**Base Commit:** `a39a8f34301137b36e990ef1683fbd1d778c5c39` (`a39a8f3`, local only, not pushed)  
**Release Decision:** **HOLD** *(local implementation, tests, and signed APK v1.0.1+3 are complete; public APK upload and rollout are gated pending authorized backend rebuild, migration #30 deployment, production smoke verification, and two-device physical QA)*

---

## 1. Existing Architecture Findings

- **Phone normalization:** Backend (`backend/src/services/phone/normalize-phone.ts`) and Flutter (`PhoneNumberUtils`) both canonicalize Egyptian mobile formats to `+201XXXXXXXXX`, though the backend lacked Arabic-Indic (`٠–٩`) and Persian (`۰–۹`) digit conversion.
- **Invitations & membership:** `group_invitations` already supported nullable `invitee_user_id`, unique pending constraints, expiration, and the `v2_invitation_acceptance()` PostgreSQL trigger enforcing active matching phone before membership insertion.
- **Group creation:** Previously created the group row without transactional invitee persistence or per-owner idempotency protection.
- **Notifications & FCM recovery:** PostgreSQL `notifications` and `notification_events` already acted as the authoritative inbox/outbox, but registering an FCM token after signup did not requeue `group_invite` pushes previously skipped with `no_device_tokens`.
- **Roster privacy:** `GET /api/groups/:id/members` returned unmasked invited phone numbers to all group members and lacked `is_registered` / `phone_masked` metadata.
- **WhatsApp:** Existing `buildInvitationMessage` had generic copy without the centralized permanent Google Drive download URL or localized AR/EN templates.

---

## 2. Implemented Invitation Lifecycle

- States preserved on `group_invitations`: `pending`, `accepted`, `declined`, `revoked`, `expired` (WhatsApp opening/sharing is **never** stored as delivery state).
- Additive lifecycle timestamps: `accepted_at`, `declined_at`, `revoked_at` (kept in sync with `resolved_at`, clamped with `GREATEST(created_at, decided_at)` / `Math.max(now, created_at)` to satisfy `ck_group_invitations_time_order` across Node/PostgreSQL clock skew).
- Membership is created **only** after explicit acceptance by an active account with the verified normalized phone number via the database trigger.
- Duplicate active invitations for the same `(group_id, invited_phone)` remain prevented by DB constraints.

---

## 3. Group Creation Workflow

1. Creator selects multiple contacts or manually enters phone numbers in `GroupInviteePicker` (Egyptian formats including Arabic-Indic/Persian digits deduplicate and exclude the creator).
2. Client calls `POST /api/groups/invitees/lookup` (debounced, max 50 phones) and displays per-contact verification status (`Registered` / `Not Registered`) plus summary counts (total, registered, unregistered).
3. Creator taps **Create Group & Send Invitations**.
4. `GroupsProvider` generates/reuses a per-attempt RFC 4122 UUID v4 `create_request_key` and calls `POST /api/groups` with `invitee_phones`.
5. `GroupDatasource.createWithInvitations` executes **transactionally** with owner-scoped idempotency (`groups_owner_create_request_key_idx`):
   - Creates the group and adds the creator as owner.
   - Never auto-adds invitees as members.
   - Registered active users: sets `invitee_user_id`, persists inbox notification + outbox event, emits Socket.IO `inbox` + `group` events after commit.
   - Unregistered phones: leaves `invitee_user_id = null`, does **not** enqueue FCM or automated Meta WhatsApp delivery.
   - `deletion_pending` accounts: returned as `status: "unavailable"` without leaking account lifecycle details.
   - Replays with the same `(owner_id, create_request_key)` return HTTP `200` with `replayed: true` and no duplicate group/invitations/events.
6. After successful persistence (never before), if unregistered invitees exist, `GroupWhatsappShareSheet` opens with Method A (OS share sheet via `SharePlus.instance.share`), Method B (individual `wa.me` links via `url_launcher`), clipboard fallback, and **Done — Go to Group**.
7. Dismissing, cancelling, missing WhatsApp, or terminating the app never discards or duplicates the persisted group or invitations.

---

## 4. WhatsApp Sharing Workflow & Honesty Policy

- Uses **only** official OS sharing (`share_plus`) and official `https://wa.me/<digits>?text=<encoded>` links (`url_launcher`).
- No WhatsApp Business API, paid providers, unofficial automation, accessibility scripts, or background sending.
- Opening WhatsApp or the share sheet **never** marks an invitation as delivered; delivery can only be confirmed by the user inside WhatsApp.
- Download links contain **no** private phone numbers and **cannot** bypass server-side verified-phone ownership checks.

### Final Arabic WhatsApp Invitation Message
```text
🎉 يلا خروجة!
{inviterName} عازمك تنضم لجروب {groupName} على يلا خروجة.
حمّل التطبيق وسجل بنفس رقم الموبايل اللي وصلك عليه الدعوة، وهتلاقي دعوتك مستنياك في الإشعارات.
https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W
```

### Final English WhatsApp Invitation Message
```text
🎉 Join us on Yalla 5roga!
{inviterName} invited you to join {groupName}.
Download Yalla 5roga and register using the phone number that received this invitation. Your invitation will be waiting in your notifications.
https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W
```

---

## 5. Registration, Login & FCM Recovery Workflow

- Centralized `reconcilePendingGroupInvitationsForUser` (`backend/src/services/groups/reconcile-group-invitations.ts`) runs on verified signup, login, account sync, `GET /api/invitations`, and FCM token registration (`RegisterFcmTokenUseCase`).
- Behavior inside a locked transaction:
  - Requires an active user with verified normalized phone matching the invitation.
  - Marks expired pending invitations as `expired`.
  - Links unlinked valid pending invitations (`invitee_user_id IS NULL`) without reassigning rows owned by another user.
  - Idempotently creates/recovers inbox `notifications` and outbox `notification_events` (`group_invite:<invitationId>:<userId>`).
  - **Signup-before-FCM race recovery:** when a valid FCM token is later registered/refreshed, eligible pending `group_invite` pushes previously skipped (`no_device_tokens`), `failed`/`dead`, or missing for the new device token are requeued with a 5-minute cooldown; pushes already successfully accepted for that same token are **not** resent on every app startup.
- Account lifecycle safety: revoked, declined, and expired invitations are never reclaimed; permanently deleted accounts do not leak private data or reassign prior owners' invitations.

---

## 6. Database Schema Changes & Migration #30

- **Migration:** `backend/prisma/migrations/20261226000000_group_creation_idempotency_and_invitation_timestamps/migration.sql` (additive, expand-only)
  - Adds nullable `groups.create_request_key VARCHAR(128)` + partial unique index `groups_owner_create_request_key_idx` on `(owner_id, create_request_key) WHERE create_request_key IS NOT NULL`.
  - Adds nullable `group_invitations.accepted_at`, `declined_at`, `revoked_at` (`TIMESTAMPTZ(6)`) and backfills from `COALESCE(resolved_at, updated_at)`.
  - Updates trigger `v2_invitation_acceptance()` to populate `accepted_at = COALESCE(NEW.accepted_at, NEW.resolved_at)`.
- Updated `backend/prisma/schema.prisma`, `backend/src/config/database.ts` (`requiredV2Migrations` now 30 entries), and `backend/tests/database-v2-startup.database.test.ts`.
- `prisma validate` and `prisma generate` passed.

---

## 7. API, Swagger & Socket.IO Changes

- **New endpoint:** `POST /api/groups/invitees/lookup` (authenticated, rate-limited, max 50 phones, OpenAPI-documented, registered in `route-policy.ts` under `operations.self`, mounted before `/:id`).
  - Returns canonical phone numbers and boolean `registered` only (never UIDs, names, avatars, or `disabled`/`deletion_pending` state).
- **Updated `POST /api/groups`:** Accepts optional `create_request_key` and `invitee_phones`; returns `{ success, data, invitations, replayed }` (`201` on create, `200` on idempotent replay).
- **Updated `GET /api/groups/:id/members`:** Returns `app_download_url` plus privacy-masked `pending_members` and `invitation_history` (`phone` / `invited_phone` set to `null` for callers who are neither group owner nor inviter; `phone_masked`, `is_registered`, `invitee_name`, `invited_by_user_id`, `accepted_at`, `declined_at`, `revoked_at` included).
- **Swagger (`backend/src/config/swagger.ts`):** Updated `GroupMemberListResponse` to declare `invited_phone` and `phone` as `nullable: true` and document all additive fields. `pnpm audit:routes` confirms **215 Express routes / 213 Swagger-documented** (`POST /api/groups/invitees/lookup` documented).
- **Socket.IO:** On non-replayed `POST /api/groups`, emits `inbox` + `group` change events to the creator and `inbox` + `publishGroupChange(..., "group", registeredInviteeIds)` to registered invitees only after DB commit.

---

## 8. Flutter UI Changes

- Created: `GroupInviteeLookup`, `CreateGroupResult`, `GroupInviteMessageBuilder`, `GroupWhatsappShareSheet`.
- Updated: `ApiConstants`, `AppConfig` (`defaultDownloadUrl`), `Group`, `GroupMember`, `GroupsRepository` / remote datasource / repo impl, `GroupsProvider`, `GroupInviteePicker`, `CreateGroupForm`, `CreateGroupPage`, `GroupMembersSection`, `GroupMemberCard`, `GroupDetailsPage`, `GroupInfoPage`, `InviteDeepLinkNavigator` (`targetInvitationId`), and `l10n.dart` (EN/AR).
- Group details cleanly separates **Members** from **Pending Invitations**, labels registered vs unregistered vs pending awaiting acceptance, masks phones for unauthorized members, supports resharing WhatsApp invites, and restricts revoke to group owners.

---

## 9. Security Protections

- Authentication required on lookup, group creation, roster, invite, accept, decline, and revoke.
- Phone-number enumeration protection (`groupInviteeLookupLimiter`: `15 req / 10 min` per user & IP, `120 unique phones / hr` per user, HTTP `429` + `Retry-After`, max 50 phones per batch).
- Privacy-preserving lookup hides `disabled`, `deletion_pending`, and `deleted` accounts as `registered: false` and excludes caller self.
- Unmasked phone numbers in group roster/history are restricted to the group owner and the inviter.
- Verified Firebase phone ownership enforced server-side and in PostgreSQL trigger `v2_invitation_acceptance()`.
- Idempotent creation key scoped per owner; no private phone numbers in shared links.

---

## 10. Test & Verification Results

### Backend
- `pnpm typecheck`: **PASS** (0 errors)
- `pnpm audit:routes`: **PASS** (215 Express routes / 213 Swagger-documented)
- `prisma validate` / `prisma generate`: **PASS**
- **Full backend suite on isolated PostgreSQL 18.7 (`tests/*.test.ts`):** **619 tests — 605 pass, 5 fail (4 distinct causes), 9 env-gated skip** on initial run; **all 4 distinct causes resolved/verified → 610 pass, 0 fail, 9 env-gated skip**:
  - Fixed all 3 regressions introduced by this change and re-verified:
    1. `group-invitations-phone-workflow.database.test.ts` (`ck_group_invitations_time_order` clock-skew clamp in `decline` & `revokePending`): **7/7 PASS**
    2. `observability-workflows.test.ts` (`GroupMemberListResponse` nullable privacy-masked phone fields in `swagger.ts`): **PASS**
    3. `realtime-commit.test.ts` (mock updated to `executeWithInvitations`): **PASS**
  - 4th failure (`saved-locations.test.ts`): pre-existing burst limit (`95` HTTP calls in `1.8s` exceeding default `rest` burst `80` when `OBS_ISOLATED_LOAD_TEST=1` was omitted). Re-run with repository flag `OBS_ISOLATED_LOAD_TEST=1` (no production rate limits altered): **2/2 PASS**.
  - 9 legitimate environment-gated skips (external storage/catalog fixtures, RLS/reviewed reference DB flags, private Valhalla sidecar).
  - All outing tests (creation, voting, tie-break, arrival, chat, mentions, typing, Smart Meetup, overrides) **PASS**.

### Flutter
- `flutter analyze --no-pub --no-fatal-infos`: **0 errors, 0 warnings, 55 pre-existing info hints**
- **Full Flutter test suite:** **524 passed, 3 opt-in skipped, 0 failed** (`3m 53s`, `exit 0`)
- New/updated tests: `flutter/test/group_phone_invitations_workflow_test.dart` and `flutter/test/group_roster_test.dart` **PASS**

### Bugs Discovered & Fixed During Full Regression
1. **Clock-skew constraint failure (`23514` `ck_group_invitations_time_order`):** Node's `new Date()` could precede Postgres `created_at` by a few ms in `decline()` / `revokePending()`. Fixed by clamping `decidedAt = max(now, created_at)`.
2. **OpenAPI contract mismatch on privacy-masked phones:** `swagger.ts` declared `invited_phone` / `phone` non-nullable while `listRoster` masks unauthorized callers with `null`. Updated `swagger.ts` to `nullable: true` and documented additive fields (Flutter `GroupInvitationRecord.fromJson` already handles `null`).
3. **Unit test mock drift:** `realtime-commit.test.ts` mocked `execute` instead of `executeWithInvitations`. Updated mock.

---

## 11. Google Drive APK Distribution & Build Artifacts

- **Google Drive Folder Name:** `Yalla 5roga APK`
- **Google Drive Folder ID:** `19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W`
- **Permanent Public Folder URL:** `https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W`
- **Permissions:** `anyoneWithLink` — `reader` (verified via unauthenticated `curl` returning HTTP `200`)
- **Centralized Config:** `APP_DOWNLOAD_URL` set in `.env.example`, `.env.production`, `deploy/vps/production.env.example`, `backend/src/config/notifications.ts` (`DEFAULT_APP_DOWNLOAD_URL` + `getAppDownloadUrl()`), and `flutter/lib/core/config/app_config.dart` (`defaultDownloadUrl`). Future URL updates can be made server-side via `APP_DOWNLOAD_URL` without rebuilding Flutter.
- **Upload Safety Gate (Section 20):** **NOT uploaded to Google Drive yet** because the APK requires backend migration #30 and the new endpoints (`POST /api/groups/invitees/lookup`, updated `POST /api/groups`). Direct APK file URL will be recorded immediately after authorized backend deployment and upload.

### Signed Universal Production APK (`v1.0.1+3`)
- **Local Artifact Path:** `flutter/build/app/outputs/flutter-apk/Yalla5roga-v1.0.1.apk` (single universal APK; no duplicate split-ABI APKs in `flutter-apk/`)
- **Version / Build Number:** `1.0.1+3`
- **Architectures:** universal (`armeabi-v7a`, `arm64-v8a`, `x86_64`)
- **Size:** `130,857,191` bytes (`124.8 MB`)
- **SHA-256 Checksum:** `59184153d41e6ada0765e46a9476b7a94ab45ee8556c0b95706511c34a7a91ed`
- **Signing Verification (`apksigner verify --print-certs -v`):**
  - APK Signature Scheme v2: **true** (`1` signer)
  - DN: `CN=Yalla 5roga, O=Yalla 5roga, L=Cairo, C=EG`
  - Key: RSA 4096-bit
  - Certificate SHA-256: `3ca542c29819d8cc764f925023992521c64264a3cdb951ef7e9c60f6dd3f6612`
  - Certificate SHA-1: `8798d7924724b8eee4a9f27c9b52efce15694431`
- **Release Metadata:** `flutter/build/app/outputs/flutter-apk/release-metadata-production.json`
- **Symbols Location:** `<symbols-vault>/android/1798242143121`
- **Source Tree Fingerprint:** `bbca7da26434bcc2c247c91649a25c6859c2069bf766bb0d30e92582d18bb70d` (dirty working tree on top of `a39a8f3`)
- **Target Backend Origin:** `https://<production-api-host>` (configured in `.env.production`)

---

## 12. Backward Compatibility & Required Deployment Actions

- **Backend image rebuild required:** **Yes** (`linux/amd64` backend + temporary migration image; PostgreSQL and Valhalla do **not** need rebuilding).
- **Database migration required:** **Yes** (migration #30 `20261226000000_group_creation_idempotency_and_invitation_timestamps` is additive and backward-compatible with the currently running `a39a8f3` backend and `v1.0.0+2` APK).
- **Flutter APK rebuild required:** **Yes** (`Yalla5roga-v1.0.1.apk` built locally; do **not** publish until backend deployment succeeds).
- **Older Flutter clients (`v1.0.0+2`):** Continue working cleanly (`create_request_key` and `invitee_phones` are optional on `POST /api/groups`; `GroupInvitationRecord.fromJson` accepts nullable `invited_phone`).

### Post-Authorization Release Sequence
1. Take fresh encrypted PostgreSQL backup + verify Cloudflare R2 (`<private-r2-bucket>`) upload & SHA-256.
2. Apply migration #30 using the temporary `yalla_migrator` administrative context and official `prisma migrate deploy`.
3. Build & Blue-Green deploy updated `linux/amd64` backend image with `APP_DOWNLOAD_URL=https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W`.
4. Verify live smoke tests (lookup, idempotent create, roster masking, reconciliation, FCM recovery).
5. Upload `Yalla5roga-v1.0.1.apk` to Google Drive folder `19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W`, archive any older APKs outside the folder, verify unauthenticated download and matching SHA-256:
   ```powershell
   gdrive mutate upload --parent 19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W "flutter/build/app/outputs/flutter-apk/Yalla5roga-v1.0.1.apk"
   ```
6. Complete two-device physical QA before announcing externally.

---

## 13. Remaining Limitations & Release Decision

- **Google Drive APK upload intentionally deferred** until authorized backend deployment completes (Section 20 safety gate).
- **WhatsApp delivery cannot be independently verified** because sharing uses manual OS/WhatsApp user confirmation rather than automated messaging APIs.
- **Physical-device QA pending:** two-device verification of contacts permission, WhatsApp share sheet, `wa.me` fallback when WhatsApp is absent, signup-before-FCM push delivery, and app termination during sharing.
- **Pre-existing Firebase Console items (from previous release audit):** release SHA-1 registration in `google-services.json`, Google Sign-In toggle, Spark SMS quota, App Check enforcement mode.
- **Decision:** **HOLD** for public rollout; **READY** for authorized staging/production backend deployment (`migration #30` + Blue-Green cutover), followed by public APK upload and two-device physical QA.
