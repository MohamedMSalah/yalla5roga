# Yalla 5roga — API Contracts

Every documented /api operation accepts the X-Firebase-AppCheck header. Enforcement requires it in addition to any Firebase ID token. A missing or invalid required proof yields 401 with code APP_CHECK_REQUIRED. Socket clients send appCheck in handshake auth. Account login, signup, password verification, password change and profile updates reject extra fields. See the [authorization matrix](audit/SECURITY_AUTHORIZATION_MATRIX.md).

> **V2 status.** Served Swagger documents the backend port and its compatibility fields. Local authenticated contract tests use the V2 account, invitation and participant scopes. Flutter cutover and hosted staging acceptance remain separate. [Database V2 architecture](DATABASE_ARCHITECTURE.md) · [Application cutover](database-v2/application-impact-report.md).

## Initial V2 mappings

- Group `created_by` exposes the current V2 owner. Group `my_role` and member `role` are derived from ownership and accepted membership. Group covers and profile avatars keep `image_url` while reading the linked asset. Invitation listing preserves its existing keys and returns only live, unlinked invitations for the verified phone, plus history linked to the caller.
- Public catalog list, place detail, nearby, GeoJSON and brand branch reads use the V2 discoverability rules. Venue results expose `area_id`, `governorate_id`, `country_id` and `map_pin_asset_key` alongside the existing presentation fields. The active filter includes open venues and venues of unknown operational status. Public place detail returns 404 for an undiscoverable venue. Categories retain `icon` and expose their pin asset key.
- The [places API](#offline-place-catalog) supplies bounded nearby, viewport, search and history responses. The version route returns an API cursor for older callers.
- V2 group outings materialize accepted participants. A published standalone special event needs at least one registered invitee through `guest_user_ids` or a phone that resolves to an active registered user. A fixed venue needs its schedule and catalog place or coordinates. A fixed-venue outing has no voting round, so the API can return `current_round: null`.
- Inbox `is_read` is derived from `read_at`. FCM registration retains `notificationVersion`, and the V2 row stores the renderer version. Supported platforms are `android`, `ios` and `web`. Departure reminders require current outing access, a Going RSVP and consent for the authorized starting location.

## Account deletion

`DELETE /api/users/cuser` and self-scoped `DELETE /api/users/:id` return HTTP 202 with `{"success":true,"data":{"status":"accepted"}}` after the database transaction commits. The path UID must match the Bearer UID. For the initial request, send one JSON field, `currentPassword` or `phoneVerificationToken`. The phone proof must be recent and match the authenticated UID and reserved phone. Missing or incorrect reauthentication returns 403 with `ACCOUNT_DELETION_REAUTH_REQUIRED`. A still-valid signed token for that UID can repeat the deletion request and receives the existing acceptance. Protected operations receive 401 after deletion begins. Flutter signs out and clears private state when the server accepts. [Retention and retry details](SYSTEM_DESIGN.md#coordinated-account-deletion)

A verified signup or sync attempt for a reserved phone receives 409 with `ACCOUNT_DELETION_IN_PROGRESS`. A conflicting registered phone receives 409 with `PHONE_ALREADY_REGISTERED`. When Firebase rejects OTP for a disabled identity before a proof exists, the client gives a retry-later hint for recent deletion. After cleanup, OTP signup uses the new Firebase UID and creates a fresh profile.

| Metadata | Value |
|----------|-------|
| OpenAPI | `GET /api-docs` and `GET /api-docs/openapi.json` in development and test. Generated from route JSDoc and modules referenced by [swagger.ts](../backend/src/config/swagger.ts). |
| Flutter paths | `flutter/lib/core/constants/api_constants.dart` |
| Verification | See the [Swagger integration report](audit/SWAGGER_INTEGRATION_TEST_REPORT.md) for current HTTP and Neon evidence, and the [previous integration audit](audit/BACKEND_FLUTTER_INTEGRATION_REPORT.md) for isolated fixture coverage. |

Convention: JSON, snake_case bodies for most write APIs. Auth: `Authorization: Bearer <Firebase ID token>` unless noted. Success envelope typically `{ success, data }`.

**Do not invent endpoints.** Below lists routes verified in `backend/src/routes/**`.

## System

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| GET | `/` | No | Process alive |
| GET | `/health` | No | DB `SELECT 1` |

## Auth — `/api/auth`

Current login body: `{phone, password}`. Signup body: `{name, phone, password, phoneVerificationToken}`. Login requires the password and no OTP. The signup proof is a Firebase ID token from a phone OTP sign-in within ten minutes; the backend verifies it (including revocation), matches its normalized phone, and retains its UID. Missing/invalid proof is rejected. Session response envelopes are unchanged. Protected REST and Socket.IO calls accept Firebase phone OTP ID tokens and Firebase custom-session ID tokens from login or signup. An OTP-authenticated caller can provision a profile with sync and subsequently enroll a password without replacing the profile. Clients and API must be released together for the required signup field.

| Method | Path | Auth | Body | Purpose | Flutter |
|--------|------|------|------|---------|---------|
| POST | `/api/auth/login` | No | phone, password | Neon hash verify → Firebase session tokens | `ApiConstants.login` |
| POST | `/api/auth/signup` | No | name, phone, password, phoneVerificationToken | Neon user keyed by verified OTP UID; link pending invitation identity without acceptance | `ApiConstants.signup` |
| POST | `/api/auth/change-password` | Yes | currentPassword, newPassword | Update Neon `password_hash` | `ApiConstants.changePassword` |
| POST | `/api/auth/verify-password` | Yes | password | Confirm Neon password (no change) | `ApiConstants.verifyPassword` |

Errors: 400 validation, 401 bad credentials, 409 conflict, 429 rate limit (when configured).

Public user payloads for self/known-UID reads include `has_password` (boolean) and a required unique E.164 phone. `password_hash` stays in Neon. The obsolete `suggested_by_user_id` outing field was removed. Creator attribution is `created_by`. Directory results from `GET /api/users/` are phone-free; member phones remain available only through authorized group member endpoints.

## Users — `/api/users`

| Method | Path | Auth | Purpose | Flutter |
|--------|------|------|---------|---------|
| GET | `/api/users/cuser` | Yes | Current Neon user (`created_at`, `has_password`, …) | settings / `AuthProvider.refreshProfile` |
| PATCH | `/api/users/cuser` | Yes | Update profile | settings |
| DELETE | `/api/users/cuser` | Yes | Delete self | optional |
| POST | `/api/users/sync` | Yes | Upsert Neon user from Firebase claims | `ApiConstants.syncUser` |
| GET | `/api/users/` | Yes | Find by `ids` (comma-separated Firebase UIDs, max 100) or exact `phone`; returns `id`, `name`, `image_url`, timestamps only. A bare request returns 400. | — |
| GET | `/api/users/:id` | Yes | Get by id | — |
| DELETE | `/api/users/:id` | Yes | Delete by id (self rules in use case) | — |

Entities: `users`.

`image_url` accepts an absolute http(s) URL or a stable `media://<uuid>` reference (see [Media](#media--apimedia)); local paths are rejected.

`POST /api/users/sync` links pending invitation identities when the verified token phone matches the current Firebase phone credential. It accepts optional `phoneVerificationToken` for an authenticated user repairing a legacy signup OTP identity. The backend verifies recent phone sign-in, checks phone uniqueness, refuses to merge another registered UID, and moves only the unused identity's Firebase phone credential onto the Bearer UID. PostgreSQL IDs and memberships remain unchanged. A profile phone alone is never proof. Signup and verified-phone password login also link pending invitation identities before returning; the app defers one session-restore sync until cached shell hydration, before online group revalidation.

## FCM — `/api/users/cuser/fcm-token`

| Method | Path | Auth | Body | Purpose | Flutter |
|--------|------|------|------|---------|---------|
| POST | `/api/users/cuser/fcm-token` | Yes | token, platform?, notificationVersion?, previousToken?, language? | Register (UID from Bearer token only); retire this installation's previous token and update account language | `ApiConstants.fcmToken` |
| DELETE | `/api/users/cuser/fcm-token` | Yes | token | Unregister | same |
| DELETE | `/api/users/cuser/fcm-token/:token` | Yes | — | Unregister via path | — |

Entities: `user_fcm_tokens`.

## Groups — `/api/groups`

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| GET | `/api/groups/cuser` | Yes | My groups (`member_count`, `my_role`) |
| GET | `/api/groups` | Yes | List the caller’s groups. A supplied `userId` must equal the caller UID. |
| POST | `/api/groups` | Yes | Create (`image_url` optional; omit or `""` for default cover). V2 stores the owner in `groups.owner_id` and inserts their membership in the same transaction. The response includes `member_count: 1`, `my_role: owner` |
| GET | `/api/groups/:id` | Yes | Active member only. Includes `member_count` and `my_role`. |
| PATCH | `/api/groups/:id` | Yes | Update as owner. Partial payload accepts `bio` up to 160 characters, including an empty value to clear it, and optional `name` and `image_url`. |
| DELETE | `/api/groups/:id` | Yes | Delete (owner). Returns 409 if another active member or any outing remains. |
| GET | `/api/groups/:id/members` | Yes | Active member only. `data` contains active profiles, including the creator. `pending_members` contains `{ invitation_id, phone, status: "pending" }` pending invitations awaiting an explicit decision. |
| POST | `/api/groups/:id/members` | Yes | Owner-only direct add for a verified, registered phone. A duplicate returns 409. |
| DELETE | `/api/groups/:id/members/:userId` | Yes | Remove member |
| POST | `/api/groups/:id/invitations` | Yes | Invite by phone. `whatsappOptIn` carries organizer attestation. A phone-only group invitation returns `notification_queued: false` and `whatsapp_url: null`. Verified accounts can receive pending in-app invitations. Membership begins only after acceptance. |
| DELETE | `/api/groups/:id/pending-memberships/:invitationId` | Yes | Owner-only revocation of the pending association returned by the phone-add API. Returns 404 once revoked or linked. |

Flutter: `ApiConstants.groups*`. Entities: `groups`, `group_members`, `group_invitations`. Create/details reload members so the owner card and count ≥ 1 appear immediately. `image_url` accepts http(s) or `media://<uuid>`; a cover may be uploaded before the group exists and is linked when the create/update succeeds.

Invitation creation returns a pending invitation for registered and unregistered phones. Verified signup/login/sync may associate the pending row with the account but cannot accept it or create membership. Existing memberships remain unchanged. Duplicate pending invitations reuse the existing record internally and retain the API conflict response. The separate owner-only `POST /api/groups/:id/members` operation adds an existing verified user as `member`; it cannot assign `owner`.

## Invitations — `/api/invitations`

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| GET | `/api/invitations` | Yes | List invitation history matching the authenticated PostgreSQL user ID, plus pending unlinked rows matching the current Firebase-verified phone. Each entry includes `invitation_id`, `group_id`, `group_name`, `group_image`, `invited_phone`, `status`, `created_at`, and `inviter_name`. Listing never accepts an invitation. |
| POST | `/api/invitations/:invitationId/accept` | Yes | Accept a pending invitation. Creates a `group_members` entry and updates the invitation status to `accepted`. Idempotent — a repeated or conflicting call returns the persisted `status` without rewriting the row. Emits `data:changed` for `membership` and invalidates the inbox. |
| POST | `/api/invitations/:invitationId/decline` | Yes | Decline a pending invitation, including a phone-only row with `user_id=null`. Updates the invitation status to `declined` and links the caller for history. The record is preserved; no membership is created. Idempotent — a repeated or conflicting call returns the persisted `status`. Emits `data:changed` for `group` and invalidates the inbox. |

Flutter: `ApiConstants.invitations`, `ApiConstants.invitationAccept`, `ApiConstants.invitationDecline`. Entities: `group_invitations`. Pending invitations appear in the Group Members screen as "Pending" status. Accepting transitions the user from Pending to Member and makes the group visible in the Groups Tab. Declining removes the user from visible group members.

**Identity mapping**: `users.id` is the authenticated Firebase UID. The inbox and decision controller obtain the current verified phone from Firebase Admin, never request body/query/profile values. Account-linked rows remain visible for history. Only pending rows with `user_id IS NULL` may use phone matching. Signup/login/sync links identity without deciding invitations. Accept/decline decisions serialize on the invitation row; acceptance inserts membership with duplicate protection in the same transaction. Repeated or conflicting decisions return persisted status.


## Outings — `/api/outings`

| Method | Path | Auth | Purpose | Notes |
|--------|------|------|---------|-------|
| GET | `/api/outings/cuser` | Yes | My outings | created / invited / group |
| GET | `/api/outings` | Yes | List caller outings | `groupId` requires active group membership. `userId` must match the caller if supplied. |
| POST | `/api/outings` | Yes | Create | Starting a vote requires a deadline. `image_url` accepts HTTP(S) or `media://<uuid>`. Creator RSVP is Going. |
| GET | `/api/outings/:id` | Yes | Get | Creator, active group member, or pending or accepted outing guest. Same read scope applies to attendance, guests and voting data. |
| PATCH | `/api/outings/:id` | Yes | Update | Creator only. Venue confirmation uses the dedicated voting endpoint. The confirmed location is locked. |
| DELETE | `/api/outings/:id` | Yes | Permanently delete outing | Creator only. Flutter removes the outing and cached bookmark after success. |
| POST | `/api/outings/:id/cancel` | Yes | Cancel | Owner |
| GET/POST | `/api/outings/drafts` | Yes | List/create drafts | |
| PATCH/DELETE | `/api/outings/drafts/:id` | Yes | Update/delete draft | owner |
| GET/PUT | `/api/outings/:id/attendance` | Yes | List or set RSVP | GET returns the complete accepted roster, including read-only `no_response` defaults and phone-free `users` profiles. PUT keeps its persisted response in `data` and returns the roster in `items`. Summary includes `no_response`; identical writes preserve the previous timestamp. |
| GET | `/api/outings/:id/arrivals` | Yes | Participant roster and GPS policy | Returns `arrivals`, `unconfirmed`, `total_confirmed`, `open`, `opens_at`, `closes_at`, `radius_meters`, `max_accuracy_meters` and the confirmed `venue` coordinates. Compatibility fields report `automatic_eligible: true` and `can_confirm_arrivals: false`. |
| PUT | `/api/outings/:id/arrivals/self` | Yes | Verify own GPS arrival | Sends `latitude`, `longitude`, `accuracy` in meters and ISO `captured_at`. Optional `method` accepts `gps` and the older `automatic_gps` spelling. A reported mock fix is rejected. Returns `{ arrived }`. |
| GET/POST | `/api/outings/:id/guests` | Yes | List / invite | Repeated invites preserve pending or accepted membership and its original timestamp. |
| POST | `/api/outings/:id/invitations/accept` | Yes | Accept invite | → Member |
| POST | `/api/outings/:id/invitations/decline` | Yes | Decline | |
| DELETE | `/api/outings/:id/guests/:userId` | Yes | Remove guest | Owner; self-leave forbidden |
| GET/POST | `/api/outings/:id/vote-options` | Yes | List / add option | Owner add; resets votes |
| PUT | `/api/outings/:id/vote-options` | Yes | Replace options | resets votes; keeps deadline |
| DELETE | `/api/outings/:id/vote-options/:optionId` | Yes | Delete option | resets votes |
| GET/POST | `/api/outings/:id/votes` | Yes | List / add one selection | Idempotent current-round selection; deadline closure |
| PUT | `/api/outings/:id/votes` | Yes | Replace complete ballot | `{ option_ids: UUID[], round_number?: number }`, 0–5 distinct options. Flutter submits the displayed round and the server applies the deadline. |
| DELETE | `/api/outings/:id/votes` | Yes | Remove my vote | if open |
| DELETE | `/api/outings/:id/votes/:optionId` | Yes | Remove my vote for option | |
| GET | `/api/outings/:id/voting-state` | Yes | Tallies / closure state | Ordered `options` with `vote_count`, `my_option_ids`, distinct `voted_count`, legacy first `my_option_id`, and `eligible_voter_count`. |
| PUT | `/api/outings/:id/confirmed-venue` | Yes | Creator confirms a proposed option | Body `{ option_id }`. Atomically closes voting. Repeating the confirmed choice is idempotent. |
| POST | `/api/outings/:id/tie-break` | Yes | Owner RNG among tied leaders | |

Flutter consumes these via `OutingsRemoteDataSource` / `ApiConstants.outing*`.

Special-event create accepts up to 50 `guest_phones`, requires `guest_phones_whatsapp_opt_in: true`, a `create_request_key`, a future schedule and a fixed named venue. Phone numbers are normalized and deduplicated. The creator receives `manual_whatsapp_urls`. Active registered guests can also receive in-app invitations. A phone without an active registered match does not satisfy the registered-invitee requirement for publishing a standalone event. Reuse the same request key for retries.

V2 storage targets: `outings`, `outing_participants`, `outing_attendance`, `outing_arrivals`, `outing_vote_options`, `outing_votes`, `outing_drafts`.

Possible errors: 400 validation, 401, 403 forbidden, 404, 409 conflict (closed voting, attendance closed, etc.).

## Saved outings / places

| Method | Path | Auth | Purpose | Flutter |
|--------|------|------|---------|---------|
| GET | `/api/outings/saved` | Yes | List saved outings, including nested `outing.occasion` for cover selection | `savedOutings` |
| POST | `/api/outings/:id/save` | Yes | Save outing | `savedOuting(id)` |
| DELETE | `/api/outings/:id/save` | Yes | Unsave | |
| GET | `/api/places/saved` | Yes | List saved places | `savedPlaces` |
| POST | `/api/places/:id/save` | Yes | Save place | `savedPlace(id)` |
| DELETE | `/api/places/:id/save` | Yes | Unsave | |

Entities: `saved_outings`, `saved_places`.

## Places — `/api/places`

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| GET | `/api/places` | No* | List / filter |
| GET | `/api/places/nearby` | No* | Haversine nearby |
| GET | `/api/places/:id` | No* | Detail |
| POST/PATCH/DELETE | `/api/places`… | Yes | CRUD (curator only) |
| POST, GET | `/api/places/contributions` | Yes | Submit private evidence or list your own submissions |
| GET | `/api/places/contributions/queue` | Curator | Pending evidence submitted by others |
| PATCH | `/api/places/contributions/{id}/decision` | Curator | Approve or reject evidence once |
| GET/PUT/DELETE | `/api/places/:id/hours`… | mix | Hours (writes curator only) |
| GET/POST/DELETE | `/api/places/:id/images`… | mix | Images (writes curator only; url accepts http(s) or `media://<uuid>`) |
| GET/POST/DELETE | `/api/places/:id/prices`… | mix | Prices (writes curator only) |

\*List/get/nearby are public in route file (no `authMiddleware` on those GETs). Catalog writes require a Firebase bearer token **and** a curator UID listed in the server-only `PLACES_CURATOR_UIDS` environment variable (comma-separated). The allowlist fails closed when unset, so an ordinary authenticated user receives 403. This is configuration, not a product role: the authorization model still has no global admin role.

Flutter Discover uses list/detail (+ saved places) and calls Nearby with `lat`, `lng`, `limit` and `offset` after obtaining foreground location. It reads all pages within the default 5 km radius and applies the vibe filter to the loaded pins and list. Latitude and longitude must be valid numeric coordinates. Results come from active geocoded rows in `places`, ordered by `distance_km` with a stable ID tie-break. The outing location picker uses a separate geocoding flow.

An outing participant can request `GET /api/outings/:outingId/messages?messageId=<uuid>` for an exact notification target. It returns one message in the existing list envelope and a null cursor. Omit `before` and `limit`. A missing message or a message from another outing returns 404.

## Media — `/api/media`

Media routes return object-storage URLs and metadata. Firebase Bearer authentication is required for uploads, confirmation, and deletion. URL resolution also accepts anonymous requests within the permissions below. Clients upload directly to R2 using the issued URL. The development mock routes carry image bytes.

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| POST | `/api/media/upload-url` | Yes | Create or re-issue an upload intent. Body fields are `purpose` (`profile`\|`group`\|`outing`\|`place`\|`chat`\|`review`), `mime_type`, `file_size`, optional `entity_id`, and optional `media_id` (pending retry). Chat and review require their outing or place ID as `entity_id`. Returns `media_id`, `object_key`, `visibility`, `status`, `upload_url`, `upload_expires_at`. |
| POST | `/api/media/:id/confirm` | Yes | Validate the private staging object's contents, then publish a server-owned delivery key and mark the asset `ready`. Missing or expired upload → `409`. Invalid image → `400`. |
| POST | `/api/media/signed-urls` | Optional | Batch resolve up to 50 ids. Body `{ media_ids: [...] }`. Returns `data: [{ media_id, url, visibility, expires_at }]` for assets the caller may view. |
| GET | `/api/media/:id/url` | Optional | Resolve one asset to a delivery URL after the same access check. |
| DELETE | `/api/media/:id` | Yes | Delete an owned asset (also used to clean up a failed upload). |

Delivery policy:

- `place` → `visibility=public`. When the `r2` provider is active **and** a real (non-placeholder) `R2_PUBLIC_BASE_URL` is configured, the response URL is the CDN `https://<domain>/<object_key>` with `expires_at: null`; in mock mode or before the CDN domain exists, a short-lived signed URL is returned so the app never receives the placeholder host.
- `profile`, `group`, `outing`, `chat` → `visibility=private`. Delivery uses a short-lived signed GET URL (`expires_at` set); the client must never persist it as the entity value or as the image-cache identity.
- View authorization: profile avatars are visible to authenticated users. Group, outing, and chat media require membership or participant access. Public catalog assets require authentication. Anonymous requests can resolve photos attached to visible reviews by active authors. Ownership mismatch returns `404` for confirm/delete.
- Upload authorization: `profile` = self; `group`/`outing` with `entity_id` = group owner/outing creator (entity-less covers are allowed before creation and authorized when attached); `chat` requires an outing id and participant eligibility; `place` mutations are gated by the catalog APIs.
- Failed uploads are removed after rejection and the cleanup job reaps expired or abandoned rows and objects. An R2 lifecycle rule on the private `uploads/` prefix catches any staged object replayed within a valid PUT window. The ready key is outside the staging prefix.
- Entity integration: create/update payloads accept `image_url` as an absolute http(s) URL or `media://<uuid>`; local file paths are rejected. The Flutter client uploads first, then sends the reference. Response fields remain plain strings for backward compatibility.

Flutter: `ApiConstants.mediaUploadUrl`, `mediaSignedUrls`, `mediaConfirm`, `mediaAssetUrl`, `mediaDelete`; `core/media/` owns reference parsing, upload, URL resolution/caching and account-scoped eviction.

When `R2_*` credentials are absent the backend uses the in-memory mock adapter and registers `PUT /api/media/mock-upload/:key` + `GET /api/media/mock-download/:key` for local development only. Those routes disappear automatically once the provider resolves to `r2`.

## Notifications — `/api/notifications`

| Method | Path | Auth | Purpose | Flutter |
|--------|------|------|---------|---------|
| GET | `/api/notifications` | Yes | Inbox includes `eventType` and optional `messageId` for navigation. `limit` defaults to 20 (maximum 100); opaque `cursor` returns a stable newest-first page with `pagination.nextCursor` and compatibility alias `next_cursor`. | `notifications` |
| PATCH | `/api/notifications/read` | Yes | Mark all read | `notificationsReadAll` |
| PATCH | `/api/notifications/:id/read` | Yes | Mark one | `notificationRead` |

## Chat — outing sub-resource `/api/outings/:outingId/...`

| Method | Path | Auth | Purpose | Flutter |
|--------|------|------|---------|---------|
| GET | `/api/outings/:outingId/messages` | Yes | List messages | `outingChatMessages` |
| POST | `/api/outings/:outingId/messages` | Yes | Send `{ text, clientMessageId? }` | same |
| PATCH | `/api/outings/:outingId/read` | Yes | Mark read | `outingChatRead` |

History, read receipts and sending require an accepted outing participant with current entitlement. Group-derived participation also requires current group membership. Sending and own-message editing/deletion require draft/voting/confirmed status and close at scheduled start + two hours. Past/cancelled mutations are blocked (409 CHAT_CLOSED).

### Socket.IO realtime (same origin/port, path `/socket.io`)

| Direction | Event | AuthZ | Payload |
|-----------|-------|-------|---------|
| Handshake | — | Firebase ID token in `auth.token` or `auth.idToken`, or a Bearer header | UID from the verified token and an active V2 account |
| C→S | `outing:join` | Participant (`assertChatParticipant`) | `{ outingId }` → ack `{ ok, room? }` / `{ ok:false, error }` |
| C→S | `outing:leave` | Authenticated | `{ outingId }` |
| S→C | `outing:message` | Room members only | Same shape as REST Prisma message (`id`, `outing_id`, `sender_id`, `text`, `sent_at`, …) |
| S→C | `outing:read` | Room members only | `{ outing_id, user_id, last_read_at }` |
| S→C | `data:changed` | Server-selected `user:{uid}` rooms from verified identity | `{ kind, id?, cursor: {epoch, sequence} }`; kinds `group`, `membership`, `outing`, `outings`, `profile`, `inbox` |
| C→S | `data:reconcile` | Authenticated; journal filtered by verified UID | `{epoch?, sequence?}` → ack `{ok, reset, cursor, changes}` |

Room name: `outing:{outingId}`. Persistence is REST-only; sockets never create chat rows.

`data:changed` is an invalidation hint: clients reload authorized REST resources. `outing` targets detail/votes/attendance/lifecycle; `outings` also invalidates the list. Membership invalidates groups/outings and active chats. Removed users receive revocation hints for revalidation. Message delivery filters joined sockets against the current participant audience. A single-process invalidation journal retains up to 512 changes for 10 minutes. Reconciliation returns only changes whose recorded audience includes the verified UID. Invalid/old/future cursors, process restart or retention expiry return `reset:true` for REST revalidation. This journal is not durable and does not replay chat content.

Chat POST accepts `clientMessageId` (UUID). PostgreSQL deduplicates `(outing_id, sender_id, client_message_id)`, returning the original canonical row on retry. A committed send can still be acknowledged after chat closure, following the participant check. An unsent closed-chat message remains a permanent conflict. Chat sends and authenticated activity display receipts support offline replay. Other chat writes require online success.

## Related

- OpenAPI freeze notes: `docs/system-design/openapi-contract-freeze.md` (may lag — prefer route sources)
- Older mismatch matrix: `docs/system-design/api-contract-matrix.md` is **historical** and partly superseded by `/api` prefix + compliance fixes

### Map search and atomic creation

- `POST /api/places/geocoding` requires a Firebase bearer token. Supply `{kind:"search", query, language}` or `{kind:"reverse", latitude, longitude, language}`. Language is `en` or `ar`. The response envelope contains `data.available`, `data.results` (rows with `id`, `name`, `area`, `latitude`, `longitude`), and, when configured, `data.attribution` and `data.cache_seconds`. A disabled provider returns `available:false`. Invalid requests return 400, the process quota returns 429 with `Retry-After`, and upstream failure returns 502.
- `GET /api/outings/cuser?include_voting=true` includes a `voting_details` object keyed by voting outing ID alongside the existing `data` list. Each entry contains the current round, ordered options and tallies, and the caller's ballot. Attendance contains the current roster for eligible callers and is null for callers who may read the outing while their invitation is pending. Deploy this response before releasing clients that depend on it for feed progress and RSVP data.
- `POST /api/outings` accepts optional `initial_vote_options` with 2–5 options in array order for a group outing without a fixed venue. Each uses the existing option fields. Coordinates may be absent or a valid pair. The backend assigns zero-based `sort_order`, rejects duplicate identities, and commits the options, outing and owner attendance together. A valid retry with the same `create_request_key` for the same creator returns the original outing. The first successful request wins for that key. The older individual and replacement option routes remain available. Deploy the backend change before clients that send `initial_vote_options`.
- The same request accepts optional `smart_meetup_selection` with UUIDs `session_id`, `calculation_id`, and 1–5 distinct `place_ids`. Supply `create_request_key` and the matching `location_place_id` for one venue or matching `initial_vote_options[].place_id` values for a group ballot. The option array determines ballot display order. The server builds location snapshots from the catalog. Unpublished, superseded, expired or invalidated calculations return 409 with `code: stale_meetup_result`. A missing session or an inaccessible Quick Meetup session returns 404 with the same code. Mismatched place selections return 400 and unauthorized group use returns 403. A valid replay of a successful request returns the original outing even after its source expires.
- Fixed custom venues can include `location_category_id` and `location_address`. Custom vote options can include `category_id` and `address`. Confirming a winning option copies its snapshot to the outing under the existing attendance, voting and outing-access rules. Device-local place identifiers are excluded from these requests.

For chat history, Flutter sends `limit=40` and passes `next_cursor` as `before` when loading older messages. The API accepts page sizes from 1 to 100 and retains the legacy unpaged response when query parameters are omitted. REST history, send responses, and Socket.IO messages carry the sender’s `sender` display name and `avatar` fields. Existing message IDs and `client_message_id` remain the deduplication keys.

`outing:arrival_changed` carries only `{ outing_id }` and is emitted after a new verified write. Flutter reloads the roster over authenticated REST. The socket server chooses recipients from current outing participants and joins sockets to user rooms from their verified Firebase identity.


## Chat mention text and invalidation replay — 2026-11-11

POST message `text` accepts inline `<@URI-encoded-user-id|URI-encoded-display-name>` tokens. The ID is authoritative; the backend replaces supplied names with Neon names. IDs outside current chat participants, malformed ID percent encoding, more than 50 distinct mentions, or canonical text longer than 2000 characters return 400. The REST response, history (including cursor pagination/messageId lookup), socket message, and offline resend retain the same tokens. Legacy `@name` text remains readable and receives no identity semantics. No new database field is required. Supply `clientMessageId` for retry idempotency; repeated requests preserve the committed text and notification key.

S→C `data:changed` carries `{kind,id?,cursor:{epoch,sequence}}`. Invalidation kinds remain group, membership, outing, outings, profile and inbox; complete attendance events are documented below. C→S `data:reconcile` sends the last cursor (or `{}` initially); acknowledgement is `{ok:true,reset,cursor,changes}`. Only invalidations addressed to the authenticated socket UID are returned. Reset requests bounded cache reconciliation after restart/expiry; it never bypasses REST authorization. This is Socket.IO, not an HTTP operation in OpenAPI.


## Centralized synchronization contract — 2026-11-11

All events share the existing Firebase-authenticated `/socket.io` transport. REST URLs, bodies, authorization and response envelopes are preserved.

| Direction / event | Payload | Handling |
| --- | --- | --- |
| C→S `group:join`, `group:leave` | `{groupId: UUID}` | Join checks current Neon membership; ack `{ok,room? ,error?}`. Errors: `INVALID_GROUP_ID`, `UNAUTHORIZED`, `FORBIDDEN`. Leave removes only this socket. |
| S→C `data:changed` | `{kind,id?,cursor:{epoch,sequence},payload?}` | User-scoped committed changes; group/membership/outing/outings/profile/inbox hints remain supported. |
| S→C `data:changed`, `kind=attendance` | `{kind:"attendance",id: outingId,payload:{user_id,status,updated_at},cursor}` | Complete committed attendance row; statuses `going`, `not_going`, `maybe`. Only owner, accepted guests and group members receive it; pending-only guests do not. Apply directly when the outing is loaded; otherwise target that outing. |
| C→S `data:reconcile` | Last acknowledged `{epoch,sequence}`, or `{}` | Ack `{ok:true,reset,cursor,changes}`. Each replay entry now includes its original cursor for deduplication. Attendance replays as an `outing` identifier without historical domain data; REST checks current access. |
| Existing chat events | `outing:join/leave`, `outing:message`, `outing:read`, `outing:arrival_changed` | Preserved. Message/read recipients are filtered using current membership even for stale room occupants. |

`user:{uid}` is server-assigned; `group:{groupId}` is joined only after authorization; `outing:{outingId}` retains existing participant authorization. Group subscriptions are synchronized from the loaded group list, without another connection. Domain delivery uses deduplicated user rooms so list screens receive changes without needing a detail route subscription. The replay checkpoint advances on reconciliation acknowledgement only, never on live delivery. See [implementation and verification report](audit/CENTRALIZED_REALTIME_SYNC.md).

## Password recovery APIs — 2026-11-11

All three endpoints are public, use the standard `{success,data}` envelope, return `Cache-Control: no-store`, and reject additional body properties. Never put secrets in URLs or persist response secrets.

| POST path | Body | Success `data` | OpenAPI operation |
|---|---|---|---|
| `/api/auth/recovery/start` | `{phone}` | `{requestToken, expiresIn:600, resendAfter:60}` | `startPasswordRecovery` |
| `/api/auth/recovery/verify` | `{requestToken, phoneVerificationToken}` | `{resetToken, expiresIn:300}` | `verifyPasswordRecovery` |
| `/api/auth/recovery/reset` | `{resetToken, newPassword, confirmPassword}` | `{updated:true}` | `resetRecoveredPassword` |

Secrets are 32 random bytes encoded as 43 base64url characters. Verification requires a fresh, current, non-revoked Firebase phone-provider ID token for the request's exact existing UID and phone; body phone/UID/verified flags are never accepted. Reset policy: 8+ characters with uppercase, lowercase, digit and symbol; maximum 72 UTF-8 bytes; exact confirmation. Existing login/signup/change-password contracts remain unchanged.

Errors: 400 validation/unavailable account or changed binding/password; 401 invalid/old/wrong/replayed proof or expired/consumed authorization; 429 shared rate limit or cooldown; 500 infrastructure failure. The same unavailable message covers missing passwords, unregistered and unbound phones. Limits: 30 API attempts/IP/minute; five starts/phone/hour and 60-second cooldown; five verify attempts/request and reset attempts/secret per ten minutes. Swagger definitions live beside the auth routes. Test evidence is in [PASSWORD_RECOVERY_REPORT](audit/PASSWORD_RECOVERY_REPORT.md).

## Confirmed API corrections — 2026-11-13

- The existing `/api-docs/swagger-ui-init.js` serves the generated OpenAPI document used by `/api-docs/`. Existing operation IDs and endpoint paths are preserved.
- Signup accepts either `phone` or `phoneNumber`, with at least one required, plus `name`, `password`, and `phoneVerificationToken`. After trimming, phone strings accept 8–20 characters matching `^\+?[0-9\s().-]+$`; verified identity checks remain unchanged.
- All `/api` HTTP routes share a single-process limit of 300 requests/IP/minute. Existing login/signup limits remain 20 attempts/IP/minute, and recovery limits remain stricter. 429 uses `{success:false,message}` and `Retry-After`. Socket.IO and Swagger assets are outside this limiter. Proxy trust is not broadened.
- `GET /api/notifications` defaults to 20 rows with a limit of 1–100. It uses an opaque, ownership-checked cursor and orders rows by `created_at DESC, id DESC`. The response retains `{success,data}`, `next_cursor` and `pagination:{limit,nextCursor}`.
- `GET /api/notifications/sync` incrementally replays the authenticated recipient's inbox changes after a decimal cursor. The response data includes `events`, `cursor` and `has_more`. Socket.IO sends the same upsert or deletion envelope. The existing mark-all read route accepts an optional `through_cursor` to replay an offline action without marking newer arrivals. [Inbox synchronization](NOTIFICATIONS.md#persistent-inbox-synchronization).
- `POST /api/outings` ignores client initial status; server selects voting/options, confirmed/fixed venue, or draft/no venue. It never creates cancelled/past outings. Flutter no longer sends status or server-owned suggestion attribution.
- Outing reads use a dedicated access check (creator, group member, pending/accepted outing invitee), independent of chat lifecycle. Chat operations retain their existing authorization.
- Owner cancellation notifies eligible participants via `outing_cancelled`, including outing/group IDs, title and navigation fields. A stable owner-cancellation event key deduplicates inbox and outbox rows. The controller publishes the existing Socket.IO change event.
- Draft operations remain GET/POST `/api/outings/drafts`, PATCH/DELETE `/api/outings/drafts/:id`. Optional POST `Idempotency-Key` is a stable UUID used as the existing draft ID; retry returns the owned existing row without replacing content. Optional PATCH/DELETE `If-Match` is the exact loaded `updated_at` timestamp; conflicts return 409. Updates/deletes lock the draft row and version checks use the API's millisecond precision. New Flutter writes always send the version when updating/deleting a loaded draft. Older callers omitting it retain compatibility. Responses retain their existing envelopes.
- `GET /api/outings/:id/guests` includes a `users` projection containing only `name` and `image_url` for participant management. Guest deletion remains creator-only. Group deletion remains owner-only and now requires that owner to be the sole active member; other active members or any outings return 409. It does not cascade-delete outings. The client uses DELETE group when the sole owner leaves, while other members use the existing self-member DELETE with the last-owner restriction.
- Arrival coordinates are client-reported evidence, not attested GPS. `is_mocked=true` is rejected; false/omitted grants no trust. Server checks identity, current participation, confirmed pinned venue, coordinate/accuracy bounds, sample age, server time window and distance before its existing upsert. Persisted arrival time is server-generated.

Runtime evidence and unverified authenticated scenarios: `audit/CONFIRMED_FIXES_OPENAPI_RESULTS.json` and `audit/CONFIRMED_FIXES_IMPLEMENTATION_REPORT.md`.

## Phase 2 roster response extension — 2026-11-13

`GET /api/groups/:id/members` retains `success`, active profiles in `data`, and `pending_members`. It adds `invitation_history`, newest first, containing `{ invitation_id, invited_phone, invitee_name: string|null, inviter_name, status, created_at }`; status is `pending|accepted|declined|expired|revoked`. It is scoped to the requested group and protected by the existing active group-member authorization. Pending rows include verified identity-linked invitations (`user_id` may be non-null); linking never makes a member or removes the Pending display. The active membership list and member count are unchanged.

No route, request body, invitation decision behavior or Socket.IO event changed. Flutter's owner name editor forwards the already-supported optional `name` field on the existing group PATCH. Old roster payloads without history decode as an empty history list. Deploy the backend response extension with the client to populate group invitation history. Verification: [OpenAPI results](audit/PHASE_2_OPENAPI_RESULTS.json), [scope and limits](audit/PHASE_2_UI_UX.md).


## Phase 3 multi-location ballot contract — 2026-11-14

`replaceOutingBallot` accepts a full `option_ids` array. Empty array clears the caller’s selections; duplicate, invalid or foreign options fail with 400, nonparticipants with 403, missing outing with 404, and closed/expired voting with 409. Success is `{ success: true, data: { votes: Vote[], resolution: VoteResolution | null } }`. State reads return all caller selections and a distinct voter count, separate from the sum of per-option tallies. Existing POST/DELETE routes remain, and all vote writers reject deadline expiry. Existing realtime outing invalidation is emitted after commit; no Socket.IO wire event changes. `breakTie` now explicitly documents its existing 403/404/409 paths.

## Phase 4 special-event contract extension — 2026-11-14

Existing POST/PATCH `/api/outings` and draft schemas now accept `occasion: none|birthday|wedding|celebration|other`. Type remains server-derived: `none` requires a group and means `group`; every other occasion means `special_event` regardless of group_id. For a special event, group_id may be omitted/null or an accepted-member group. A supplied group receives the existing group authorization checks (403 for nonmembers or pending invitations; 404 for a missing group). Creator-only update rules still apply. Group association gives current accepted group members the existing outing access; removing the association removes that route to access.

Creation of any special event requires a future scheduled_at and a fixed location_name; initial_vote_options remain the regular group-outing flow. Image references, idempotency, RSVP, app guest invitations and opted-in phone guests retain their contracts, including for group-associated events. No new outing_type, endpoint, event field or Socket.IO wire event was introduced. Draft and entity enum decoders round-trip the new occasions. Existing map/geocoding HTTP contracts are unchanged. Port the compatible backend and client to V2 and verify this behavior against the updated API before release.


## Create voting deadline selection — 2026-11-14

The existing POST /api/outings accepts vote_ends_at as an absolute ISO-8601 instant with an offset/Z and vote_deadline_hours as optional duration metadata, now 1–168 inclusive. At least one is required. Explicit vote_ends_at takes precedence; it must be future-dated and strictly before scheduled_at when that field is supplied. Relative-only clients use server-time resolution and the same checks. Invalid/missing/elapsed/equal-or-after-start deadlines return 400 before persistence. Flutter calculates the absolute timestamp immediately before POST and displays the returned outing.vote_ends_at on success; local summaries use toLocal(). The draft API retains its existing vote_deadline_hours field with range 1–168. No route, field name or response envelope changes.


## Unanswered RSVP projection — 2026-11-14

GET /api/outings/:id/attendance data and PUT items use AttendanceRosterEntry: outing_id, user_id, status (going/not_going/maybe/no_response), nullable updated_at, and users { name, image_url }. Missing persisted rows serialize as no_response with no invented update time; the creator stays Going. my_response is explicit and summary includes all four counts. PUT request status still accepts only going/not_going/maybe; no_response is a default/read projection, not a selectable mutation. Existing membership checks gate the roster and exclude pending invitees. No database column/enum migration or endpoint is added.


## Phase 5 outing-message mutations — 2026-11-14

| Method | Path | Operation | Contract |
|--------|------|-----------|----------|
| PATCH | `/api/outings/{outingId}/messages/{messageId}` | `editOutingMessage` | `{text: string}` trimmed, 1–2000 characters; canonical `ChatMessageResponse` |
| DELETE | same | `deleteOutingMessage` | 200 `ChatMessageResponse` with empty text tombstone; repeated delete remains 200 while open |

Both use the existing Firebase middleware, participant and own-sender authorization. 400 invalid path/text, 401 unauthenticated, 403 nonparticipant/other sender, 404 wrong outing/message, 409 CHAT_CLOSED, MESSAGE_DELETED or MESSAGE_EDIT_WINDOW_EXPIRED. PATCH requires now < sent_at + 60 seconds; the cutoff is also enforced in the database update predicate. DELETE does not have the edit-age limit. Send/edit/delete close at scheduled start + two hours or status past/cancelled. History and mark-read contracts remain readable. Existing rooms and `outing:message` payloads carry canonical updated rows and tombstones; no transport or required response field changes. No migration is needed. The push sender retains APNs category `outing_chat`; the later Android system-push extension uses data-only Android messages and preserves visible iOS APNs alerts.


## Android system push contracts — 2026-11-14

New authenticated operations: GET `/api/notifications/preferences` (`getNotificationPreferences`), PATCH the same path (`updateNotificationPreferences`, strict partial boolean preferences), and GET `/api/notifications/{id}/system-payload` (`getNotificationSystemPayload`, UUID; 403 for a different recipient, 404 missing). The last operation returns `{success,data:{available,payload}}`, uses Cache-Control:no-store and never marks read. Unavailable resources, deleted/read messages, expired/decided invitations, obsolete reminders and preference-disabled displays return available=false/payload=null. Routing IDs never confer access.

Preference keys are `pushEnabled`, `chatMessages`, `mentions`, `mentionPriority`, `groupEvents`, `outings`, `voting`, `invitationNotifications`, `smartMeetup`, `reminders`, `attendance` and `lockScreenPreview`. `pushEnabled` is the master switch: when false, optional pushes and departure reminders are suppressed while inbox rows, unread counts, stored category choices and FCM registrations remain, and turning it back on restores them. `invitationNotifications` maps to `invitation_notifications`; `smartMeetup` maps to `meetup_notifications`.

GET `/api/notifications` retains its category `type`, pagination and response envelope, and adds `unreadCount` for all owned rows plus `preferences` and structured per-row data: notificationId, eventId, notificationType, actionType, createdAt and relevant groupId/outingId/invitationId/messageId. Legacy event keys remain readable. `eventId` is a notification event UUID, never an outing ID. Swagger defines the new responses and preference schema.

Android actions reuse existing message POST/clientMessageId, chat read PATCH, invitation decision POST, and token registration/deletion APIs; no reply/accept/read duplicate endpoint was added. Chat read now atomically marks this user's chat inbox rows in the selected outing as read and publishes inbox invalidation plus a silent cross-device dismissal. Other outings remain unread. Edit/delete APIs and the 60-second authorization window remain; related inbox previews update/tombstone and queued pushes resolve current text. Candidate resets, winners and outing transitions enqueue notifications in their existing business transactions. Existing Socket.IO contracts are unchanged.

See [notification delivery](NOTIFICATIONS.md) and [HTTP/OpenAPI evidence](audit/ANDROID_PUSH_OPENAPI_RESULTS.json). Native action execution is not verified by Swagger.

POST `/api/users/cuser/fcm-token` accepts optional `notificationVersion` (1 or 2; default 1), `previousToken` and `language` (`en`/`ar`). All versions receive system-displayable ordinary alerts; only control messages remain data-only. The previous token is invalidated only if still owned by the authenticated account, preserving other devices. `language` updates `users.preferred_language`; per-device language is not stored. Platforms remain `android`, `ios`, `web`. Body DELETE is used by Flutter so tokens do not appear in request URLs. No schema migration is needed.


## Dynamic places catalog — 2026-11-14

Existing `GET /api/places` retains `{success,data:[...]}` and adds `pagination:{limit,offset,has_more,next_offset}` and OSM attribution. Default limit=50, maximum=100. Query parameters: `search`, comma-separated `categories`, comma-separated `vibes`, legacy `vibe`, `featured=true|false`, `status` (active default), `lat`+`lng`, `radiusKm` (maximum 100), `bbox=west,south,east,north`, `sort=updated|name|distance`, `limit`, `offset`. Dimensions combine with AND; IDs inside a category/vibe dimension combine with OR. Distance sorting requires valid coordinates; coordinates must appear together. Unsupported/invalid values return 400. Existing `/nearby` remains compatible and active-only.

Public `/api/places/categories` and `/api/places/vibes` return active definitions with stable IDs, Arabic/English labels, icon tokens and category group IDs. `GET /api/places/geography` returns active countries and their verified governorates and areas with bilingual names. Catalog list and GeoJSON accept optional UUIDs `country_id`, `governorate_id` and `area_id` and intersect them with the active filters and viewport. A valid non-overlapping selection returns no places. Malformed IDs return 400. Keep the active geography filters unchanged when following a cursor. Curator create and PATCH maintain place metadata, and DELETE archives the venue.

Firebase-authenticated curators (`PLACES_CURATOR_UIDS`) use `POST /api/places/sync` with optional `{dryRun,limit,dueOnly}`, `GET /sync/status`, and paged `GET /sync/history?limit=20&offset=0`. Status includes last full successful synchronization, next due, live lease and last run. POST returns the completed run or a not-due result; a held lease returns 409. The external `POST /sync/worker` requires the separate server-only bearer secret (at least 32 characters), always enforces due-only and ignores client import options. It runs synchronously; use the standalone CLI scheduler when the hosting proxy cannot allow the import duration. Swagger is augmented in `config/places-openapi.ts`; [HTTP verification](audit/PLACES_OPENAPI_RESULTS.json).


## Saved place cards and filter — 2026-11-14

GET /api/places/saved retains saved-place IDs/timestamps and adds nested places (including category and place_vibes). POST/DELETE /api/places/:id/save remain the canonical bookmark mutations. No new endpoint or migration.


## MapLibre client viewport integration — 2026-11-14

No endpoint or schema changed. Both map adapters use existing GET /api/places with status=active, bbox=west,south,east,north, categories, vibes, search, limit=50 and offset. The outing picker retains intersecting nearby coordinates/radius filters. Discover searches the active catalog across bounds while search text is nonempty; clearing search restores the current visible bounds. Discover All/Clear Filters remove category/vibe IDs while retaining search and bounds. Discover orders loaded viewport places locally by user distance without restricting manual exploration to a GPS radius. The client debounces viewport reads, cancels superseded Dio requests, retains next raw-page offset separately from displayed/deduplicated places, and fetches up to ten pages per burst before explicit Load more. Existing details, taxonomy, revision, geocoder and outing creation contracts remain unchanged.

[Read-only served Swagger/OpenAPI results](audit/MAPLIBRE_OPENAPI_RESULTS.json): parameter/response contracts, bilingual taxonomy, empty catalog/bounds responses and invalid-request statuses were verified through HTTP. The configured database has zero active places at verification time, so non-empty pagination, category/vibe result intersection and real-place details/search checks are explicitly NOT_RUN. No records were inserted or migrated to satisfy these checks.


Discover map-first verification: [23 passed read-only Swagger/OpenAPI checks](audit/DISCOVER_MAP_OPENAPI_RESULTS.json), including Arabic/English query acceptance, multiple taxonomy IDs and bounded distance sorting. The configured target returned zero active places; non-empty pagination/search/detail intersections remain NOT_RUN. Existing Create Outing request/authorization contracts are unchanged; the selected-place handoff is client navigation only.


Group DELETE clarification (2026-11-14): `deleteGroup` now returns 409 for other active members as well as existing outings. Ownership is rechecked under the group lock; the response envelope and URL are unchanged. `updateGroup` retains its ordinary owner-only editing rule and has no sole-member restriction. Notification settings retain GET/PATCH `/api/notifications/preferences`; strict partial boolean `pushEnabled` writes remain per caller, independent of OS permission. [Scoped HTTP/OpenAPI verification](audit/HOME_GROUP_SETTINGS_OPENAPI_RESULTS.json).


Arrival startup / mark-all presentation (2026-11-14): no API contract changes. Flutter delays arrival roster GET and GPS verification PUT until the outing’s scheduled start. The response’s existing open/opens_at/closes_at gate remains authoritative; backend arrival verification continues to reject before-start and after-window proofs. Notifications’ app-bar action uses the existing markAllNotificationsRead operation. [Scoped Swagger/OpenAPI HTTP evidence](audit/NOTIFICATIONS_ARRIVAL_OPENAPI_RESULTS.json).


## Current free-source catalog contracts — 2026-11-15

These changes supersede the earlier OSM-only scheduler contract. Existing GET `/api/places` retains its array/envelope and offset pagination, adding all-four `minLat,minLng,maxLat,maxLng` bounds aliases, `category` as an alias for categories, and a filter/sort-bound opaque `cursor`. `pagination.next_cursor` uses stable keyset ordering, retaining PostgreSQL timestamp microseconds. Limits remain 1–100. Mixed incomplete/conflicting bounds and invalid/mismatched cursors return 400. Existing bbox/category/vibe/search/distance filters and public-read/curator-write rules remain.
- Clients reconciling viewport caches use `bbox`, `compact=true`, and `sort=id` with each `next_cursor` until `has_more` is false. The UUID order stays stable across updates to a place's name and details.

GET `/api/places/geojson` (`getPlacesGeoJson`) requires geographic bounds and returns `application/geo+json`: a FeatureCollection with Point [longitude,latitude], place_id/name/bilingual names/category/vibe IDs/icon, pagination and attribution. GET `/api/places/:id` includes category, place_vibes, place_hours, licensed place_images and available place_prices. The nested place images and `GET /api/places/:id/images` both expose nullable `credit` with `provider`, `source_url`, `license`, `license_url`, and `attribution` for approved, available media. Discover displays the selected photo's credit and links to its original and license when present. Missing `price_level` is nullable and missing photos use the existing fallback. Public detail and map payloads omit internal verification evidence, curator flags and administrative logs.

GET `/api/places/licenses` (`getPlacesLicenses`) makes source license text/notices and attribution available; list/GeoJSON responses link it with rel=license. Overture source attribution is additive to OSM. Manual curator POST `/api/places/sync` accepts optional source=overture|osm, city=cairo|giza, dryRun and explicit limit. `/sync/status` reports automatic_sync_enabled=false, manual run history and lease status. The scheduled `/sync/worker` operation, worker secret and dueOnly option are removed. Sync history remains authenticated/curator-only. No automatic places schedule remains in this checkout.

See [real served-Swagger checks and import evidence](audit/PLACES_INGESTION.md). Older zero-place verification statements are historical; use the current results for populated-data checks.

## Home recommendations and Discover viewport

Home uses public GET `/api/places/recommendations?limit=8`. The valid range is 1–24 and the default is 8. It returns a cached random sample of active records with names, area, vibe and one cover URL. Optional paired `lat` and `lng` sample nearby places within 5 km of a center rounded to two decimals. The server refresh window is configured with `PLACE_RECOMMENDATIONS_TTL_SECONDS` and defaults to 900 seconds.

The Discover viewport fallback uses `GET /api/places?bbox=…&compact=true` for card and pin fields. Discovery loads place details by physical place ID when requested. The list endpoint keeps pagination and attribution. A bbox with west greater than east crosses the antimeridian. Clients that omit `compact` continue to receive the original catalog fields.

## Offline place catalog

`POST /api/places/compact` accepts nearby, cells and search requests. The client must check coverage flags. A nearby reset replaces only the bounded nearby membership. `POST /api/places/compact/history` requires the signed-in account. Store each successful page and its cursor in one transaction. Map and national search responses are transient.

Public `GET /api/places/version` reports generation, revision and cursor. The compatibility fields `manifest_url`, `manifest_sha256` and `published_revision` are always null. Retain the changes route for compatible clients. Do not bootstrap a nationwide copy onto a phone.

Public `GET /api/places/changes` returns `{success, data: {changes, cursor, has_more, generation, reset_required}}`. The default page size is 250 and the maximum is 500. Each change carries `kind`, `id` and the current public `record`. A null record removes the entity from the browsing catalogue. The default format continues to return place, brand, category and vibe kinds with the legacy projection.

Pass `format=compact` to use the compact public projection. Compact pages add `schema_version: 1`, decimal `revision`, and `rating_prior` with numeric `sum`, `count` and `weight`. The response can be gzip-compressed when requested. Compact place records contain bilingual names, coordinates, geography, public publication and operating status, category and group IDs, vibe IDs, brand and branch fields, approved cover reference, budget summary and first-party rating statistics. Geography, category group, brand, category and vibe records travel separately to supply filters and index aliases. The global Bayesian prior and per-place rating sums and counts allow local calculation without downloading review content.

Omit the cursor to bootstrap. Each bootstrap emits definitions before place records and the final bootstrap page can lead into newer revisions committed during the bootstrap. Apply each page and cursor atomically. A finished page retains a checkpoint for the next refresh. Malformed compact cursors within the accepted length, wrong generations, future revisions and missing history produce `reset_required: true` with a new bootstrap cursor. Stage another bootstrap or a checksum-verified snapshot before atomically replacing the currently installed public data. Keep private place records and offline maps independent. PostgreSQL repeatable-read transactions keep each response's revision, projection and rating prior consistent. See the [snapshot and publication runbook](development/PLACE_CATALOG.md#distributed-offline-catalogue).

GET `/api/places?bbox=…&details=true` adds image references, hours and prices for explicit offline-region downloads. The Flutter app uses this bounded route when downloading a region and uses demand-driven reads for ordinary browsing.

## Socket lifecycle compatibility — 2026-11-15

No REST or Socket.IO wire contract changes. Clients now acquire the shared authenticated transport only for current feature demand and leave/dispose it on final release or suspend it in inactive/background/offline states. Group/chat join authorization remains server-side; leave/disconnect invalidate pending joins. Existing history/send/read/edit/delete and reconciliation contracts remain authoritative. [188 served Swagger/OpenAPI checks](audit/SOCKET_LIFECYCLE_OPENAPI_RESULTS.json) passed across 111 documented operations (93 protected operations, missing/malformed authentication). Authenticated payloads, live messaging and socket lifecycle were NOT RUN; see [scope and evidence](audit/SOCKET_LIFECYCLE.md).


## Multi-branch places — 2026-11-15

The `brand_id` field reflects optional brand membership. The `branch_id` and `id` fields both carry the canonical physical place UUID, including for independent places. The same place UUID keys map pins, cache entries, recommendations, bookmarks and outing selections. Brand branch endpoints apply public eligibility and filter each destination individually.

V2 catalog rules and provenance are maintained in the [database architecture](DATABASE_ARCHITECTURE.md). Preserve place identity and provider attribution within V2. Historical place IDs need cache invalidation when the catalog generation changes.
GET /api/places accepts brand_id; GET /api/place-brands/:id and /:id/branches expose metadata and paginated physical branches. Nearby and detail DTOs carry brand/branch metadata. Flutter reuses catalog Provider/repository/cache queries for explicit branch selection; map pins and outing payloads retain physical IDs and coordinates. No category/vibe defaults are inherited. Existing manual import operation is retained; no weekly scheduler is restored.

Verification: ten requested scenarios passed through served Swagger/HTTP against local PostgreSQL/WASM, migration applied twice, 15 catalog logic tests passed, TypeScript and Prisma validation passed. Targeted Dart analysis has no errors/warnings and three existing style infos. Flutter runtime, themes/locales/sizes/input states and device/realtime behavior were not exercised. See audit/PLACE_BRANCHES_OPENAPI_RESULTS.json and audit/PLACE_BRANCHES_MIGRATION_DEPLOYMENT.json for deployment status.


## Location tie/revote contract — 2026-11-15

Equivalent existing routes are extended rather than duplicated:

| Method | Route | Behavior |
|---|---|---|
| GET | `/api/outings/:id/voting-state` | Existing results plus `voting_state`, `current_round` (ID/number/deadline/status), eligible `options`/counts, `tiedOptionIds`, confirmed venue, `resolution_method`, creator-only `can_resolve_tie` |
| POST | `/api/outings/:id/tie-break` | `{ method: "random", round_number }`; persisted `outing`, `winningOptionId`, `confirmed_location`, and `confirmed_location_id` for catalog places |
| POST | `/api/outings/:id/voting/revote` | `{ deadline: ISO8601, round_number: positive integer }`; new empty round in the same voting-state envelope |

PUT/POST votes, random resolution, and revote accept `round_number`. DELETE votes accepts it as a query parameter. Omission targets round 1. Resolution routes return 403 for participants other than the outing creator. Results and resolution routes return 404 for missing or inaccessible outings. Invalid input returns 400, missing authentication returns 401, and closed, expired, stale, or conflicting operations return 409. Closed-round tallies use persisted snapshots. The backend selects and saves the random winner before responding.

Outing PATCH locks deadline fields once a round closes or a revote starts. Manual venue confirmation remains available for a single candidate. For multiple candidates, the manual action ends at the voting deadline.

See [served Swagger HTTP verification](audit/LOCATION_TIE_OPENAPI_RESULTS.json). The verifier controls Firebase token verification and uses real route/controller/service/Prisma behavior against local disposable PostgreSQL/WASM. Production business mutations and live Firebase/FCM were not exercised.

## Operational HTTP surfaces

`GET /health/live` reports process liveness. `GET /health/ready` returns 200 or 503 based on initialized dependencies and the shared PostgreSQL probe. `GET /health` retains its legacy 200/500 envelope. `GET /metrics` and `GET /health/dependencies` require the private monitoring bearer. `POST /monitoring/mobile` is opt-in, authenticated with Firebase and limited by account, IP and batch size. OpenAPI JSON is served at `/api-docs/openapi.json` in development and test.

`GET /health/infrastructure` is enabled in the unified Docker container and accepts loopback connections. It reports Prisma and PostgreSQL connectivity, Prisma migration ledger status, backend-to-Valhalla connectivity, an Egypt graph route, and a Smart Meetup road matrix. It returns 200 when the checks pass and 503 with individual check results when a dependency is unavailable or has pending, failed, or divergent migrations. The database check distinguishes Neon and other PostgreSQL targets without returning the connection string.

JSON parsing returns the standard error envelope with 400 for malformed bodies, 413 for oversized bodies and 415 for unsupported encodings or charsets. Production authentication can return 503 when Firebase is unavailable. Production has no mock media routes and reports 503 when a media operation needs unavailable storage.

Every HTTP attempt receives a server-generated `X-Request-ID` support UUID. Client request IDs cannot override it. With observability enabled, the API validates `X-Correlation-ID`, `traceparent` or `sentry-trace`, classifies `X-Client-Source` and `X-Request-Trigger`, and exposes the correlation ID, route template and `Server-Timing`. See [monitoring operations](development/SENTRY_CLOUD.md). Existing application envelopes and route paths remain available. Swagger now documents the vote-option write 403 and the replacement options array. See the [route and Flutter consumer inventory](audit/API_CONSUMERS.md).

## My Locations and default starting location

Current-user operations require Firebase Bearer authentication and identify the owner from the session. Their responses use the standard success envelope and `Cache-Control: private, no-store`.

| Method | Path | Result |
|---|---|---|
| GET | `/api/users/cuser/locations` | Saved locations with the default first, plus account location preferences |
| POST | `/api/users/cuser/locations` | Creates an owned personal location and returns 201 |
| GET, PATCH, DELETE | `/api/users/cuser/locations/:locationId` | Reads, edits or removes an owned location. DELETE returns the selected replacement or null |
| PUT | `/api/users/cuser/locations/default` | Selects the owned point in `{ "locationId": "<UUID>" }` and returns `defaultLocationId` and `defaultLocation` |
| GET, PATCH | `/api/users/cuser/location-preferences` | Reads or atomically updates the caller's account location preferences |
| PUT | `/api/users/cuser/location-preferences/transportation` | Accepts `{ "transportation": "WALKING" }` and an optional `expectedTransportation` |
| PUT | `/api/users/cuser/location-preferences/privacy` | Accepts `{ "privacy": "HIDDEN" }` and an optional `expectedPrivacy` |
| PUT | `/api/users/cuser/location-preferences/private-routing` | Accepts `{ "enabled": true, "consentPolicyVersion": "smart-meetup-location-v1" }`. Disabling requires only `enabled` |
| GET | `/api/users/cuser/location-preferences/private-routing/excluded-groups` | Lists your current private-routing exclusions |
| PUT, DELETE | `/api/users/cuser/location-preferences/private-routing/excluded-groups/:groupId` | Adds or clears your own group private-routing exclusion |
| GET | `/api/users/cuser/group-location-privacy` | Lists the caller's current groups with image, override and inherited visibility |
| GET, PUT, DELETE | `/api/groups/:groupId/cuser/location-privacy` | Reads, sets or clears the caller's group override. PUT accepts `privacy` and optional `expectedPrivacy` |

Canonical location writes accept the released snake-case fields or the aliases `type` (such as `HOME` or `PARENTS_HOUSE`) and `setAsDefault`. The settings response includes `defaultLocationId`, the owner-only `defaultLocation`, `defaultTransportation`, `globalPrivacy`, `privateRoutingEnabled`, `supportedTransportation`, `locationOnboardingCompleted` and the ISO timestamp `version`. The locations collection adds `locations` to that response. Transportation starts at `CAR` when no preference is stored. Canonical changes require matrix support. A changed expected value returns 409 without applying the change.

Group responses include `groupId`, `globalPrivacy`, `overridePrivacy`, `effectivePrivacy` and `isInherited`. Group settings accept `EXACT`, `APPROXIMATE` or `HIDDEN`. Clearing an override restores inheritance and preserves any separately stored routing exclusion. Active membership is checked on every group-specific operation.

Released compatibility routes below share the same owner checks and default invariant. New Flutter callers use the current-user routes above.

| Method | Path | Result |
|---|---|---|
| GET | `/api/users/me/saved-locations` | Personal locations with the default first, then newest first |
| POST | `/api/users/me/saved-locations` | Creates a personal location and returns 201 |
| GET | `/api/users/me/saved-locations/:id` | Reads one owned location |
| PATCH | `/api/users/me/saved-locations/:id` | Updates supplied fields on an owned location |
| DELETE | `/api/users/me/saved-locations/:id` | Removes an owned location and returns `data: null` |
| GET | `/api/users/me/default-starting-location` | Effective starting point or `data: null` when setup is required |
| PUT | `/api/users/me/default-starting-location` | Replaces the default and returns the effective starting point |
| DELETE | `/api/users/me/default-starting-location` | Returns success with no selection when the account has no saved locations. Returns 409 while a personal location exists |

Create requires `name`, `location_type` (`home`, `work`, `gym`, `university`, `parents_house`, `custom`), `latitude`, and `longitude`. The optional `approximate_area`, `address`, and `place_id` accept null. Create and PATCH also accept nullable `preferred_transportation_mode` and `privacy_mode` (`private`, `approximate` or `authorized_exact`; default `approximate`). `group_permissions` is an optional array of up to 100 `{group_id, privacy_mode}` entries; every group must be one the caller currently belongs to, and supplying the array replaces the stored permissions. Reads return transportation, privacy and group permissions. PATCH accepts one or more fields. Coordinates in a PATCH must be supplied together. Location responses add `id`, `is_default`, `created_at`, and `updated_at`. The boolean is true when the owner's preference directly references that personal location.

Both create routes accept the optional boolean `first_location_only`. Flutter onboarding sends it with a stable account-scoped `client_id` and omits privacy, group permissions, transportation and default switches. Under the owner lock the server creates the default or returns the current default for a replay of the same ID. A different existing default returns 409 without inserting a row, even with an explicit default flag. A successful setup response has `is_default: true`. Deploy the API before enabling this client because older strict validators reject the extra field.

POST and PATCH accept `set_as_default: true` to commit the default with the saved point. The first personal location becomes the default automatically. Otherwise, omitting the field or sending false preserves the current choice. Deleting the default chooses the oldest remaining location, with UUID as the tie-breaker. Deleting the last personal location clears the selection. Mobile clients can retry a create with the same UUID in `client_id`. PATCH accepts a `client_edit_id` UUID and the original response's `updated_at` in `base_updated_at`. Sending the same accepted edit again returns its current representation. An edit based on a superseded version returns 409. Retry identifiers are input-only.

The compatibility PUT accepts `{ "source": "saved_location", "referenceId": "<owned location UUID>" }`. Missing and foreign references return 404. A `saved_place` selection returns 409. Bookmarks remain available as explicitly selected starting points for a specific outing or Smart Meetup session.

`locationOnboardingCompleted` and `location_onboarding_completed` reflect whether the owner currently has at least one valid saved location (derived on read and kept transactionally synchronized in `users.location_onboarding_completed` on create and delete, resetting to `false` when the last saved location is deleted). Login, signup, and owner profile responses include `location_onboarding_completed`. Other-account profile summaries omit this field.

## Transportation preferences

| Method | Path | Result |
| --- | --- | --- |
| GET, PATCH | `/api/users/me/transportation-preferences` | Read, set or clear the caller’s transportation preference. The V2 storage field is `users.default_transport_mode` |
| POST | `/api/users/me/saved-locations` | Create a personal location with an optional `preferred_transportation_mode` |
| PATCH | `/api/users/me/saved-locations/{id}` | Update the caller's location, including `preferred_transportation_mode` |
| PATCH | `/api/places/{id}/save` | Set or clear `preferred_transportation_mode` on the caller's existing bookmark |
| GET | `/api/routing/capabilities` | Public capability flags by transportation mode |

All preference mutations require Firebase authentication. Accepted identifiers are `CAR`, `MOTORCYCLE`, `METRO`, and `WALKING`. Send JSON `null` to clear a value. Omitting the transportation field from a personal-location patch preserves its current value. Saved-location reads, the selected default starting location, and saved bookmark reads include their stored preference. A missing or foreign saved record returns 404, and invalid values return 400.

Capabilities report preference storage and the operations enabled by the configured engine. `CAR`, `WALKING`, `BICYCLE`, `MOTORCYCLE`, `MOTOR_SCOOTER` and `TAXI` support road matrices and routes on the pinned sidecar. `METRO` is a valid preference, and its route flag requires verified transit tiles. Its matrix flag stays false. Disabled routing reports `ROUTING_NOT_CONFIGURED`, and a failed graph health check reports `ROUTING_TEMPORARILY_UNAVAILABLE`.

## Smart Meetup location privacy

All operations require Firebase authentication. Successful responses use the standard envelope and `Cache-Control: private, no-store`.

| Method | Path | Contract |
| --- | --- | --- |
| GET | `/api/users/me/location-privacy` | Read the caller's visibility, current consent, required policy version, update timestamp and setup status |
| PATCH | `/api/users/me/location-privacy` | Set `location_visibility` to `EXACT`, `APPROXIMATE` or `HIDDEN` |
| PUT | `/api/users/me/location-consent` | Submit the explicitly accepted `consent_policy_version`. An obsolete version returns 409 |
| DELETE | `/api/users/me/location-consent` | Withdraw consent and return updated settings |
| GET | `/api/users/me/location-consent/excluded-groups` | List the caller's active exclusions as `group_id` and `created_at` |
| PUT, DELETE | `/api/users/me/location-consent/excluded-groups/{groupId}` | Set or clear the caller's exclusion. Both methods require current membership and return `group_id` and `excluded` |
| GET | `/api/groups/{groupId}/members/{userId}/starting-location-area` | Read `status` and `district`. A nonmember caller receives 403. An accepted caller receives 404 for a nonmember target |

Owner setup responses use `CONSENT_REQUIRED`, `STARTING_LOCATION_REQUIRED`, or `READY`. Shared area responses use `APPROXIMATE` with a verified catalog district, or `HIDDEN` or `UNAVAILABLE` with a null district. The shared schema contains no personal coordinates, address, label, consent state or saved source ID.

## Smart Meetup

Group Smart Meetup requires current accepted membership. Its creator manages shared preferences while still a member. Current members can read the same published search and batches. The search initiator manages cancellation. The current backend serves group sessions. All successful requests return the standard envelope with `Cache-Control: private, no-store`.

The shared `/socket.io` transport accepts `meetup:join` and `meetup:leave` with `{ sessionId }`. A successful join returns `{ ok: true, inputVersion }`. An authenticated caller without current session access receives `FORBIDDEN`. Authorized callers receive `CLOSED` for an ended session. A forced leave sends `smart_meetup:subscription_revoked` with the session ID.

The socket publishes `smart_meetup:readiness_changed`, `smart_meetup:preferences_changed`, `smart_meetup:results_invalidated`, `smart_meetup:calculation_completed`, `smart_meetup:session_updated` for cancellation, and `smart_meetup:session_expired`. Events carry `sessionId`, `inputVersion` and `changeType`. The two calculation events also carry `calculationAttempt`. Clients read session readiness from the authenticated session GET and reconcile results through the results GET.

### Recommendation results

The private, non-cacheable result endpoints use the normal success envelope. Current group members can read or refresh a group session.

| Operation | Contract |
| --- | --- |
| `GET /api/smart-meetups/:sessionId/results` | Reads the latest attempt and recomputes current readiness and input version. An active session without an attempt returns deferred or insufficient-data status. |
| `POST /api/smart-meetups/:sessionId/calculate` | Compatibility endpoint. With an empty body, starts discovery or reads the latest current batch. Send `{"after_batch_id":"<current calculation ID>"}` for the next batch. Replaying a cursor returns its current successor. A closed session, stale cursor, exhausted pool or reached limit returns 409. Exceeding the request deadline returns 504 with `DEADLINE_EXCEEDED`. Use the async search endpoints for area selection, progress and explicit cancellation. |
| `GET /api/smart-meetups/:sessionId/calculations/:calculationId` | Revalidates an exact batch for a current member before handoff. A calculation in another session returns 404. |

Result reads include `sessionStatus`. A calculation includes its positive `attempt` within the input version. A candidate change can invalidate that attempt without changing the session input version.

Results include `status`, `inputVersion`, the intended, included and unavailable participant counts, `isPartial`, and applied `preferences`. The nullable `calculation` supplies the ID, evaluated input version, optimization policy version, calculation and expiry times, and a safe failure code when applicable. Statuses also cover queued, calculating, ready, partial, failed and no matching venues.

Each ready or partial batch contains up to 10 ranked physical venue branches. The public venue summary includes branch and brand IDs, coordinates, category, cover image and geographic metadata including `area_id`, `governorate_id` and `country_id`. The legacy `place.city` contains a governorate label for existing clients. Each recommendation contains its actual branch rating and count, budget level, catalog explanations and `discoveryBatchId`. Optional `geographicMetrics` contains distances and fairness when the caller is the sole contributing participant.

`discovery.discoveredPlaceCount` counts unique venues across the legacy calculation input version or the named incremental search. `LIMIT_REACHED` means the configured ceiling has been reached. `EXHAUSTED` means the remaining matching pool was checked. `MORE_POSSIBLE` means another batch can be requested. Legacy calculations have individual expiry. For a committed incremental batch, `calculation.inputVersion` identifies its original inputs and `calculation.expiresAt` is the search expiry. The outer result returns the current input version and omits stale calculation details.

### Incremental discovery sessions

These operations use `/api/smart-meetups/{sessionId}/searches` as their base. The backend defaults to 10 new places per batch and caps each search at 50 unique places. Accepted commands return 202 with the search and batch IDs. Retrieve the status for the terminal outcome.

| Method | Relative path | Contract |
| --- | --- | --- |
| POST | `/` | Reserve the first batch using the meetup's current preferences, an `idempotency_key` and optional `area_ids`. Include `search_preferences` to use requester-only filters. A new key returns 409 if a compatible search already exists. |
| GET | `/current` | Recover the caller's current search or the most recent compatible group search after reconnecting. |
| GET | `/{searchId}` | Read durable search status, result count, limits and latest batch state. |
| GET | `/{searchId}/results` | Read committed recommendations in discovery order. Optional `batch_id` restricts the response to one batch. |
| POST | `/{searchId}/more` | Any current member can append to the search using `after_batch_id` and a fresh `idempotency_key`. Each member can replay their own key. A competing or outdated cursor returns 409. |
| POST | `/{searchId}/cancel` | The search initiator can cancel the identified `batch_id` and preserve completed results. Other members receive 403. Repeating a cancellation leaves newer batches running. |
| POST | `/restart` | Supersede the caller's previous search and reserve a new first batch with an `idempotency_key` and optional `area_ids`. Accepts requester-only `search_preferences` or the existing manager-only shared `preferences` update. |

`search_preferences` accepts optional `categoryIds`, `budgetLevels`, `minimumRating` and `optimization`. An empty object requests All places, Any budget, Any rating and Balanced in the default country. The server stores the effective configuration and uses it to validate continuation and outing selection. `canManage` identifies the search initiator. Other members receive `null` for requester-only preferences and an empty `areaIds` array.

`COMPLETED` means the batch filled. `PARTIAL` indicates a short batch that can continue. `EXHAUSTED` means expansion reached its bounds and there are no more matching places. `LIMIT_REACHED` means the result cap was reached. Failed or cancelled batches can be retried with a fresh key. A safe failure code can describe an authorization input, catalog availability, a participant cap or the deadline. Start, restart, more and compatibility calculate share a limit of 36 commands per account per minute.

Catalog branches must meet the selected hierarchy and filters and be within the shared geographic area. A location or consent change supersedes the search and hides its old results. Eligible pins can outlive a calculation if the venue remains discoverable at the evaluated point.

After `meetup:join`, the member running a batch receives its progress over Socket.IO. Current members receive `smart_meetup:batch_results_ready` when places commit. Payloads carry `sessionId`, `searchId`, `batchId`, `inputVersion`, `stage`, `candidateCount` and `rankedCount`. Clients reconcile through REST. Results provide `locationParticipantCount`, `excludedParticipantCount` and a nullable geographic `sharedGeometry`. The group area is withheld when another participant contributed.

### Session and preferences

| Method | Path | Inputs and response |
| --- | --- | --- |
| POST | `/api/groups/{groupId}/smart-meetup` | Optional `outing_id` belonging to this group. Returns the existing or new active session. |
| GET | `/api/smart-meetups/{sessionId}` | Current session and readiness. |
| GET | `/api/smart-meetups/{sessionId}/readiness` | Readiness summary. Closed sessions return 409. |
| POST | `/api/smart-meetups/{sessionId}/refresh` | Re-resolves current inputs and returns the session. |
| GET | `/api/smart-meetups/filter-options` | Active `countries`, `governorates` and `areas` with UUIDs and bilingual names. Governorates provide `country_id`. Areas provide `governorate_id`. Returns active catalog categories, supported options and defaults. The legacy `cities` array contains governorate codes. |
| GET | `/api/smart-meetups/{sessionId}/preferences` | Current session preferences. Same visibility as the session. |
| PUT | `/api/smart-meetups/{sessionId}/preferences` | Manager replaces the complete preference object for the active session. Returns the updated session. |
| POST | `/api/smart-meetups/{sessionId}/preferences/reset` | Manager restores optional filter and optimization defaults and keeps the geographic selections. Returns the updated session. |
| PATCH | `/api/smart-meetups/{sessionId}/preferences` | Compatibility operation for updating the active optimization strategy. |
| DELETE | `/api/smart-meetups/{sessionId}` | Manager closes the identified session. Retrying returns the closed state. |

Session responses embed `preferences`. Use the UUIDs from filter options for `countryId` and `governorateIds`. For a search, send optional `area_ids` in its start or restart body. Area selections must fit the selected country and any selected governorates. For compatibility, `cityIds` accepts verified governorate codes such as `EG-C` and `EG-GZ`. An empty selection adds no filter. Category and budget filters are optional. Rating accepts `null`, 3, 4 and 4.5. `additionalPriorities` supports `TOP_RATED` and `BUDGET_FRIENDLY`. `plannedMeetupAt` requires an explicit UTC offset or `Z`. Optimization supports `BALANCED`, `SHORTEST_DISTANCE` and `MAXIMUM_FAIRNESS`. New sessions use Balanced by default. Unsupported, duplicate or incompatible selections return 400. Only the session creator may write or reset preferences. Changing effective preferences advances `input_version`. Reordering an identical selection keeps the version.

A session has its own lifecycle status, calculation status, input version and expiry. Active sessions return counts and display-safe participant readiness, with an optional verified district. Closed sessions return null readiness. Roster or coordinate input is rejected with 400. Pending invitees and removed members receive 403.

Smart Meetup search accepts geographic and catalog preferences and runs without routing. The transportation endpoint separately reports which modes can reach a selected branch.

## Quick Meetup

Every request requires Firebase authentication. Successful responses use the standard envelope and `Cache-Control: private, no-store`. The session owner is the only authorized caller. Another account receives 404.

| Method | Path | Inputs and response |
| --- | --- | --- |
| POST | `/api/smart-meetups/standalone` | Empty body. Opens or resumes the owner's active standalone session. |
| GET | `/api/smart-meetups/{sessionId}/participants` | Lists the owner projection and active guest points. |
| POST | `/api/smart-meetups/{sessionId}/participants` | Requires both coordinates. Accepts optional nullable display name, approximate area and transportation. Returns the updated session with 201. |
| PATCH | `/api/smart-meetups/{sessionId}/participants/{participantId}` | Accepts at least one editable field. Changing coordinates requires both. Returns the updated session. |
| DELETE | `/api/smart-meetups/{sessionId}/participants/{participantId}` | Removes the identified guest and returns the updated session. |

The shared read, readiness, refresh, search, preferences and cancel routes also accept standalone session IDs. Standalone sessions return null group and outing IDs, a `standalone_participants` array and the server's `manual_participant_limit`. Entries are typed `OWNER` or `MANUAL` and carry no account identifier. The owner projection uses the session ID and has nullable coordinates. Guest coordinates are rounded to three decimals. Send `null` to clear an optional field. Closed sessions return null readiness and an empty array. Closed participant operations and attempts to exceed the guest limit return 409.

## Temporary starting location

Both paths support authenticated GET, PUT and DELETE. All three return the signed-in caller's effective inputs in the standard envelope with `Cache-Control: private, no-store`.

| Path | Access |
| --- | --- |
| `/api/smart-meetups/:sessionId/my-starting-location` | Current group member or owner of a private Quick Meetup. The session must be active. |
| `/api/outings/:outingId/my-starting-location` | Outing creator, current group member or accepted outing guest. The outing must be scheduled and open. |

PUT replaces the caller's override. Use `location_source` with one of the payloads below. DELETE is idempotent and re-resolves the authorized default.

| Source | Required fields besides `location_source` |
| --- | --- |
| `DEFAULT` | `transportation_mode` or `consent_policy_version` |
| `PERSONAL_LOCATION` | `personal_location_id`, `consent_policy_version` |
| `SAVED_PLACE` | `saved_place_id` (catalog place ID from the caller's bookmark), `consent_policy_version` |
| `MANUAL_POINT` | `latitude`, `longitude`, `consent_policy_version` |

The last three sources accept optional `transportation_mode`. Sending the current version from GET records explicit calculation consent for the selected point in this context. Smart Meetup may also use a default covered by automatic consent. For an individual outing, authorize its default point by sending the contextual policy version with `DEFAULT`. A transport-only request leaves location authorization as is for Smart Meetup and leaves the default unavailable in an individual outing. Group exclusions apply to both forms of location consent. The response includes `status`, nullable `location` with the temporary indicator, `transportation` with its source, nullable `override` with expiry, `input_version` and the current `consent_policy_version`. The returned version is the meetup input version or outing travel input version. Invalid source shapes return 400. A stale consent version or closed context returns 409. Missing owner-scoped location references return 404. Group readiness continues to omit private planning inputs. The owner response also supplies `routing_consent_policy_version` and `routing_consent_granted`. Send the current routing version in PUT only after the owner explicitly permits the private routing engine to use the selected source. Existing context-only permissions continue to authorize location readiness. Reset clears the routing permission for the context.


## Place ratings and reviews

All IDs in the review routes refer to physical catalog branches. The API returns the standard `{ success, data }` envelope.

| Operation | Access | Data |
| --- | --- | --- |
| `GET /api/places/:placeId/ratings` | Public | `averageRating`, `ratingCount`, `writtenReviewCount`, `distribution` keyed by 1–5, and `updatedAt` |
| `GET /api/places/:placeId/reviews?cursor=&limit=` | Signed in | `{ items, nextCursor }` with visible written reviews after applying the viewer's blocks |
| `GET /api/places/:placeId/my-rating` | Signed in | Own review or `null` |
| `PUT /api/places/:placeId/my-rating` | Signed in | Creates or replaces the caller's rating. Returns `{ review, statistics }`. |
| `PATCH /api/places/:placeId/my-rating` | Signed in | Updates the caller's existing rating or returns 404. Returns `{ review, statistics }`. |
| `DELETE /api/places/:placeId/my-rating` | Signed in | Idempotent for an existing place. Returns `{ review: null, statistics }`. |
| `POST /api/places/:placeId/reviews/:reviewId/report` | Signed in | Accepts `reason`. Repeats return the existing report ID and status. |
| `PUT /api/places/:placeId/reviews/:reviewId/block` | Signed in | Hides the review author's written reviews for the caller. |
| `GET /api/places/review-blocks`, `DELETE /api/places/review-blocks/:id` | Signed in | Lists or removes the caller's blocks by opaque block ID. |
| `GET /api/places/review-reports`, `PATCH /api/places/review-reports/:id/dismiss` | Review moderator | Lists open reports or dismisses a report. |
| `PATCH /api/places/:placeId/reviews/:reviewId/moderation` | Review moderator | Accepts `moderationStatus` of `hidden` or `visible`. Returns `{ review, statistics }`. |

Write requests require an integer `rating` from 1 to 5. `reviewText` is optional and capped at 1,000 characters. Missing, null and trimmed blank text all produce rating-only entries. Reviews are ordered by immutable `createdAt DESC, id DESC`. Request 1–50 items per page and reuse `nextCursor` while it is non-null. Reviewer profiles expose only a display name and each item has a viewer-specific `isMine` flag. Own and moderator responses can include visibility. Report reasons are `spam`, `harassment`, `inappropriate`, `off_topic` and `other`.

The additive `rating_statistics` property uses the ratings response shape in catalog list, nearby, detail, branch, saved, Home recommendations, change feed and catalog-linked voting options. An unrated branch returns `averageRating: null`, zero counters and an all-zero distribution. Manual and private venue snapshots have no catalog rating.

`GET /api/places`, `GET /api/places/nearby`, `GET /api/place-brands/{id}/branches` and `GET /api/places/geojson` accept `sort=top_rated`, `minRating` from 1 through 5 and `includeUnrated` (default `true`). A minimum rating applies to the unrounded actual average and excludes unrated venues. Top Rated orders by Bayesian weighted rating descending, then eligible rating count descending and place ID ascending. Unrated matches follow rated matches by ID. Nearby defaults to distance and includes pagination when a rating option affects its results.

Top Rated sets `pagination.rating_ranking_available` to `false` when the global eligible count is zero. The branch statistics retain their actual values. For ranked pagination, send `next_cursor` with the same filters. A rating or prior change that invalidates the cursor returns HTTP 409, and the client requests page one again. Offset callers can continue using the compatible offset API. Rating-dependent responses use `Cache-Control: no-store`.


## Personal Smart Meetup transportation

`GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation?calculation_id={id}&input_version={version}` requires Firebase authentication and current group membership. The calculation and branch must be current and accessible. Request parameters identify the recommendation. The server resolves points and the member identity.

The private response returns `placeId`, `inputVersion` and `options`. Each option contains `mode`, `durationSeconds`, `distanceMeters`, `isAvailable`, `isBest` and the detailed `availability` status. Available estimates are sorted by ascending duration and the first receives Best. Unavailable options follow with null measurements. Authentication and access failures return 401 or 403. Unknown branches return 404. A closed session or stale input version returns 409. Unsupported services, missing private-routing consent and provider failures appear in the option statuses. A committed incremental branch can still be routed to while its search is current and the published branch stays eligible at the same coordinates.

## Personal route preview

| Endpoint | Inputs |
| --- | --- |
| GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route | Required query parameters: calculation_id (UUID) and input_version (positive integer) |
| GET /api/outings/{outingId}/my-route | The current confirmed venue is resolved from the outing snapshot. |

Both operations require Firebase authentication and return private, non-cacheable responses. Request bodies and extra query parameters, including member identifiers and origin or destination coordinates, return 400. The backend uses the caller's effective start and transportation and the authorized venue. Meetup previews require a current READY or PARTIAL result and a venue in that result. A stale result or unavailable destination returns 409. Ineligible callers receive 403, and missing contexts or recommendations return 404.

The 200 data envelope includes input_version, expires_at, starting_location_status, a nullable origin, destination, mode and a tagged routing result. AVAILABLE includes distance_meters, duration_seconds, calculated_at, estimate_quality, capabilities, and geometry. Geometry is a GeoJSON LineString with finite [longitude, latitude] pairs and at least two distinct points. Valhalla previews use `ESTIMATED` quality and include the graph version. Disabled or saturated infrastructure returns `ROUTING_UNAVAILABLE`. An engine-confirmed disconnected pair returns `NO_ROUTE`. `ROUTING_CONSENT_REQUIRED` means the caller needs to authorize the private engine in the starting-location editor. Other states cover unsupported modes, missing inputs and invalid route responses. [OpenStreetMap data attribution and ODbL](https://www.openstreetmap.org/copyright)


## Location requests and departure reminders

All operations require Bearer authentication and return a private, no-store response.

| Method | Path | Contract |
| --- | --- | --- |
| POST | `/api/smart-meetups/{sessionId}/location-requests` | Accepts `target_user_id`. Returns `REQUESTED`, `COOLDOWN` with UTC `retry_at`, or `UNAVAILABLE`. Outsiders, self-requests and Quick Meetup sessions receive 403. Closed group sessions receive 409. |
| GET | `/api/users/me/departure-reminder-preferences` | Returns `enabled`, `preparation_buffer_minutes` and `updated_at`. The implicit default is false, 10 minutes and null. |
| PATCH | `/api/users/me/departure-reminder-preferences` | Updates one or both settings. Preparation values are 0, 5, 10, 15 and 30. |
| GET | `/api/outings/{outingId}/my-departure-reminder` | Returns current eligibility and the caller's own authorized starting location label and effective transportation preference. |
| PUT | `/api/outings/{outingId}/my-departure-reminder` | Uses the same eligibility checks as GET. Its body accepts no estimate, location, schedule or user fields. Eligible requests return `ROUTING_UNAVAILABLE` with null journey and departure fields until a trusted backend source is configured. |
| DELETE | `/api/outings/{outingId}/my-departure-reminder` | Removes the caller's pending reminder if present and returns null. |

Group readiness may include `request_target_user_id` for another current member whose starting location setup is incomplete. Credentials, transportation preference, exact coordinates and another member's departure estimate stay outside the shared readiness response. The location request appears in the existing notifications feed as `meetup_location_requested` with a session ID, setup destination and expiry.


## Group activity counters and receipts

`GET /api/groups/cuser`, `GET /api/groups` and `GET /api/groups/{id}` return the caller's non-negative `unread_messages_count`, `unseen_outings_count`, and `unseen_voting_sessions_count`. `/cuser?ids=<id>,<id>` accepts up to 50 group UUIDs for a scoped refresh and omits memberships the caller lacks. Each `activity_items` entry contains the outing ID and title, unread chat count and latest unread message ID, unseen outing flag and deadline, and unseen voting round number and deadline. Items are returned only while they contribute to a counter.

| Operation | Receipt |
| --- | --- |
| `PATCH /api/outings/{outingId}/read` with `{"through_message_id":"<uuid>"}` | Advances the authenticated participant's existing cursor through a message in that outing. An unknown message ID returns 404. An omitted or empty JSON body marks the latest available message for older clients. |
| `PATCH /api/outings/{id}/activity-view` with `{}` | Records the current group member and outing participant's outing details view. |
| `PATCH /api/outings/{id}/activity-view` with `{"round_number":1}` | Records a view of the specified round for the current group member and outing participant. The round must belong to this outing. |

Repeated and out-of-order receipts leave the effective view unchanged. Group detail reads and destination list reads have no receipt side effects. A voting view leaves all ballots unchanged.

## Place Details and review photos

- `GET /api/places/catalog/{placeId}?details=true` returns the physical place's published gallery, hours, prices, category, vibes, brand logo and verified brand flag (when supported), governorate labels, and its own rating aggregate. It never substitutes data from another branch.
- `GET /api/places/catalog?brand_id={brandId}&limit={n}&cursor={cursor}` is the paginated branch source. Supply `lat` and `lng` for proximity ordering. The existing catalog search query filters branches. Noncompact brand pages include each branch's recorded effective local-day `opening_hours` (or null when unavailable).
- `GET /api/places/{placeId}/ratings` returns actual average, count, and five-star distribution. `GET /api/places/{placeId}/reviews` is readable without authentication and accepts `sort=recent|highest|lowest`, `rating=1..5`, `withPhotos=true|false`, `limit<=50`, and opaque `cursor`. Authenticated reads exclude blocked authors.
- `PUT` and `PATCH /api/places/{placeId}/my-rating` accept one to five stars, optional review text, and up to four unique confirmed `imageIds`. Upload each image through the existing R2 media flow using `purpose=review` and `entity_id={placeId}`. Only the owner can edit or delete a rating; one rating per account and physical place is enforced by the existing unique key. Deleted or replaced review images are archived.
- `POST /api/media/signed-urls` and `GET /api/media/{id}/url` allow anonymous reads only when the media access policy permits them. Review photos require a visible review by an active author; authenticated users' blocks are respected. All upload, confirmation and deletion endpoints remain authenticated.

The existing `data:changed` envelope carries `{kind:"group_activity",id:<group UUID>,cursor}` on authenticated user rooms. Activity lifecycle changes go to the existing outing audience. A receipt invalidates every connection for its caller. Chat sends and tombstones use the same group invalidation alongside their existing outing message event. Payloads contain group IDs and journal cursors. Clients coalesce the IDs, refresh that subset from `/cuser`, and use existing cursor reconciliation after reconnect.

## Outing chat typing indicator and mentions

The shared authenticated Socket.IO connection (`/socket.io`, room `outing:{outingId}`) handles ephemeral typing indicators without persisting state to PostgreSQL or SQLite:

- Client → server: `outing:typing` with `{ outingId: uuid, isTyping: boolean }` (optional acknowledgement `{ ok: boolean, error?: "UNAUTHORIZED" | "INVALID_PAYLOAD" | "NOT_IN_ROOM" | "RATE_LIMITED" | "CHAT_CLOSED" | "FORBIDDEN" }`).
- Server → other authorized clients in `outing:{outingId}`: `outing:typing` with `{ outing_id, user_id, display_name, is_typing, timestamp }`.
- Sender identity (`socket.data.uid`) and `display_name` (active Neon `users.name`) are always derived on the backend; client-supplied identity or display names are ignored.
- Starting typing requires active room membership plus `assertCanChat` (participant and open chat). Stopping typing checks room membership and `assertChatParticipant` and is automatically broadcast on `outing:leave` and socket `disconnect`.
- Rate limiting enforces both the global per-socket event budget (`<= 20` `outing:typing` events per 10 seconds) and a per-outing minimum interval (`500 ms`) for `isTyping: true`. Revoked sockets encountered during broadcast are evicted from the outing room.
- Clients throttle outgoing updates (`2 s`), emit stop after inactivity (`3 s`), input clear, send, background, or leave, and auto-expire remote indicators (`5 s`) to avoid flicker.

Mentions continue to use canonical inline stable-ID tokens `<@URI_ENCODED_UID|URI_ENCODED_NAME>` stored in `chat_messages.text` with no schema migration or breaking wire change. The backend validates all mentioned user IDs against current eligible outing participants (`v2_can_participate`) and active Neon users, canonicalizes display names, and reuses the existing `ChatDatasource.createMessage` notification outbox. Messages without mention tokens remain fully supported.

## Reverse WhatsApp verification & BSUID contact sharing

- `POST /api/auth/whatsapp` creates a reverse-verification challenge (`{ phone, purpose, session, language? }`, plus `currentPassword` for `change` on password accounts). Returns `{ id, credential, expiresAt, link }` (`201`). Persists `language` (`en` | `ar`).
- `POST /api/auth/whatsapp/status` and `POST /api/auth/whatsapp/cancel` accept `{ id, credential }`.
  - Backward-compatible top-level `data.state`: `PENDING` | `VERIFIED` | `EXPIRED` | `CANCELLED` | `FAILED` | `CONSUMED`.
  - Additive fields: `phase` (`WAITING_FOR_WHATSAPP_MESSAGE`, `WAITING_FOR_CONTACT_SHARE`, `CONTACT_RECEIVED`, `PHONE_MISMATCH`, `VERIFIED`, `CONSUMED`, `EXPIRED`, `CANCELLED`, `FAILED`), `phoneRequired`, `phoneShareRequest` (`PENDING` | `ACCEPTED` | `UNAVAILABLE`), `contactRequestStatus`, `failureReason`, `attempts`, `maxAttempts`, `expiresAt`.
  - Terminal states (`CONSUMED`, `EXPIRED`, `CANCELLED`, `FAILED`) are preserved after `expiresAt`.
- `POST /webhooks/whatsapp` verifies HMAC-SHA256, account and destination, and deduplicates inbound WAMIDs. A signed native self-share can complete the original challenge automatically when the BSUID, time window and attested number match. A supplied request WAMID must match exactly. If omitted, the sender must have one unambiguous accepted prompt with an outbound digest. Concurrent prompts block inference. `CONTACT_RECEIVED` remains a legacy phase. A contact event that arrives during prompt reservation can receive 503 for a provider retry. Share and confirmation delivery depend on the production messaging credential. See the [reverse verification guide](development/WHATSAPP.md).

- Protected `GET /monitoring/whatsapp` distinguishes `verificationConfigured`, `contactRequestsConfigured` and `verificationRepliesConfigured`. These describe local configuration only.
