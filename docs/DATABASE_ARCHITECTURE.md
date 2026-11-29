# Yalla 5roga — Database Architecture

| Metadata | Value |
|----------|-------|
| Last verified | 2026-11-13 |
| Documentation version | 1.1.0 |
| Source of truth | `backend/prisma/schema.prisma` → Neon PostgreSQL |
| Configured Neon schema | **34** migrations applied as of 2026-11-27, with zero pending, changed, unexpected or failed. The three latest migrations add starting-location overrides, place reviews and meetup preferences. A private backup of 48 tables and 212,214 rows was restored with matching checksums; all three migrations passed rollback-only rehearsal before deployment. Post-deployment Prisma diff found no schema difference. Earlier evidence is in the [catalog change migration](audit/PLACE_CATALOG_CHANGES_MIGRATION_DEPLOYMENT.json), [read index deployment](audit/DATABASE_READ_PERFORMANCE.md#neon-deployment), [voting rounds deployment](audit/LOCATION_TIE_MIGRATION_DEPLOYMENT.json), [release sync evidence](audit/NEON_RELEASE_SYNC_RESULTS.json), [notification deployment](audit/NOTIFICATION_MIGRATION_DEPLOYMENT.json), and [places deployment](audit/PLACES_MIGRATION_DEPLOYMENT.json). |
| Needs verification | Live production index usage stats |

Neon PostgreSQL is the **only** application data store. Firebase is not an app database.

## 1. Entity relationship overview

```mermaid
erDiagram
  users ||--o{ saved_locations : owns
  users ||--o| default_starting_locations : sets
  users ||--o| user_location_privacy : controls
  users ||--o{ user_location_group_exclusions : sets
  groups ||--o{ user_location_group_exclusions : scopes
  places |o--o{ saved_locations : may_link_to
  saved_locations |o--o| default_starting_locations : personal_source
  saved_places |o--o| default_starting_locations : bookmark_source
  users {
    string id PK "Firebase UID"
    string phone UK "E.164 for real accounts"
  }
  users ||--o{ password_recoveries : authorizes_reset
  users ||--o{ groups : creates
  users ||--o{ group_members : joins
  groups ||--o{ group_members : has
  groups ||--o{ group_invitations : invites
  users |o--o{ group_invitations : claims
  users ||--o{ outings : creates
  groups |o--o{ outings : associates
  places ||--o{ outings : location
  outings ||--o{ outing_guests : members
  outings ||--o{ outing_attendance : attendance
  outings ||--o{ outing_arrivals : physical_check_in
  users ||--o{ outing_arrivals : participant
  outings ||--o{ outing_vote_options : candidates
  outings ||--o{ outing_votes : votes
  outing_vote_options ||--o{ outing_votes : receives
  outings ||--o| outing_vote_options : winning_option
  outings ||--o{ chat_messages : chat
  outings ||--o{ chat_reads : reads
  users ||--o{ saved_outings : bookmarks
  users ||--o{ saved_places : bookmarks
  users ||--o{ notifications : receives
  users ||--o{ user_fcm_tokens : devices
  users ||--o{ media_assets : owns
  groups |o--o{ media_assets : linked
  outings |o--o{ media_assets : linked
  places |o--o{ media_assets : linked
  places ||--o{ place_images : images
  places ||--o{ place_prices : prices
  places ||--o{ place_hours : hours
  notification_events ||--o{ notification_delivery_logs : logs
  account_deletions ||--o{ account_deletion_media : queues
```

## 2. Tables

### `users`

The stable Firebase UID is the primary key. The unique E.164 phone is the lookup and invitation address. New registration requires verified phone proof. The approved cleanup removed legacy email and password-update timestamps and made the phone required.

| Column | Type | Notes |
|--------|------|-------|
| `id` | `VarChar(128)` PK | Firebase UID |
| `name` | `VarChar(30)` | required |
| `phone` | `VarChar(16)` unique, NOT NULL | E.164 format checked by PostgreSQL |
| `password_hash` | `VarChar(255)?` | bcrypt credential for phone/password login. A legacy row may have no hash. |
| `image_url` | `VarChar(2048)?` | |
| `created_at` / `updated_at` | timestamptz | defaults / `@updatedAt` |

### Account deletion journal

`account_deletions` is keyed by the SHA-256 digest of the UID. It tracks the pending Firebase UID, disable time, retry schedule and completion. `account_deletion_media` stores pending object keys, buckets and purge deadlines and references the journal. A PostgreSQL trigger prevents a deleted UID from being reinserted. The single historical identity uses reserved phone `+0` and has no credential. Real profiles still require an E.164 number.

### `groups`

UUID PK (`gen_random_uuid()`). Fields: `name`, `bio`, `image_url`, `created_by` → `users.id` (`NoAction`), timestamps. Cascades: members/invitations on group delete.

### `group_members`

Composite PK `(group_id, user_id)`. `role` enum `group_role` default `member`. Cascade delete from group/user. Index on `user_id`. Group creation and the initial owner membership are atomic. Owner removal locks the group while enforcing the last-owner rule.

### `group_invitations`

Phone association for group membership. PK UUID. `invited_phone`, `status` (`invitation_status` default `pending`), legacy `expires_at`, and optional `user_id`. The partial unique index permits one pending association per group and E.164 phone. Pending associations remain eligible until linked or revoked. The expiry timestamp is retained for schema compatibility and existing historical statuses retain their meaning.

Phone values use E.164 normalization (default region Egypt). Invitations begin pending for registered and unregistered recipients. Verified signup/login/sync locks the matching profile and unlinked pending rows and sets user_id only. Explicit accept/decline locks the invitation row before reading status. Accept inserts group_members with skipDuplicates and records accepted in the same transaction; decline links identity for history without membership. Existing active memberships and historical rows are preserved. Owner revocation changes only pending rows. Current-user group lists continue to use actual group_members.


### `places`

Catalog places. UUID PK. `vibe` (`outing_vibe`), `price_level`, optional lat/lng, `featured`, `is_active`. Child tables: `place_images`, `place_prices`, `place_hours` (unique `place_id+day`).

### `outings`

| Column | Notes |
|--------|-------|
| `id` | UUID PK |
| `title` | VarChar(20) |
| `group_id` | optional FK groups |
| `created_by` | Owner (users.id) |
| `status` | `outing_status` default `draft` |
| `type` | `outing_type` default `group` |
| `occasion` | `outing_occasion` default `none` |
| `scheduled_at` / `ends_at` | optional |
| location_* | place_id / name / area / lat / lng |
| `vote_deadline_hours` | optional smallint |
| `vote_ends_at` | **required by product / create validator** |
| `vote_closed_at` | set when ballots lock |
| `vote_close_reason` | enum, including `owner_confirmed` for explicit creator choice |
| `winning_option_id` | composite FK `(winning_option_id, id)` → `(outing_vote_options.id, outing_id)` |

Indexes: status, group, scheduled, created_by, vote_ends_at, (status, vote_ends_at).

### `outing_guests`

Outing membership and invitation state. Composite PK `(outing_id, user_id)`. The `invitation_status` default is `pending`. Acceptance remains explicit. Outing and user deletion cascade to their membership rows.

### `outing_attendance`

Composite PK `(outing_id, user_id)`. `status` `attendance_status` (`going|not_going|maybe`). Independent of votes.

### `outing_arrivals`

Composite PK `(outing_id, user_id)`, with an `arrived_at` timestamp and cascading foreign keys. The table records the first physical check-in and its `verification_method`. New arrivals use `gps`. The check constraint requires finite distance and positive finite accuracy for GPS methods, in meters. The migration preserves earlier rows, including former organizer records. Those organizer records are excluded from the verified roster and can be replaced by valid GPS verification. The presence of a verified row represents arrival, and raw device coordinates are discarded. `outings.create_request_key` is nullable and unique per creator so retrying the same submission can reuse the original outing. The group index is nonunique and no scheduling exclusion applies.

### `outing_vote_options`

UUID PK. FK outing (cascade). Optional `place_id`. Unique `(outing_id, place_id)`, unique `(id, outing_id)` for composite winner FK.

### `outing_votes`

**Multiple location selections per ballot.** PK `(outing_id, user_id, option_id, round_number)`. The option FK still uses `(option_id, outing_id)`, preventing cross-outing selections. `20261113180000_multi_location_ballots` expands the primary key without deleting rows, changing IDs or replacing foreign keys. Existing single selections remain valid. Distinct user IDs determine participation; option rows determine each candidate tally.

### `outing_drafts`

Server-side drafts are canonical for authenticated users; Flutter keeps the existing account/origin-scoped preferences cache and pending changes. PostgreSQL checks that `guest_ids` and `selected_places` are JSON arrays.

### `chat_messages` / `chat_reads`

Messages use an optional `client_message_id` unique per `(outing_id, sender_id, client_message_id)`. Reads use a composite key and a `last_read_at` timestamp. The update preserves the highest timestamp and group seen state is derived from it.

### `notifications`

In-app inbox. Unique nullable `event_key` for idempotency. Types: `notification_type`.

### `user_fcm_tokens`

Globally unique `token` with a separate `user_id` index for delivery. Re-registration can update the owning user in one write.

### `saved_outings` / `saved_places`

Composite PKs `(user_id, outing_id)` and `(user_id, place_id)`. Each table has a `(user_id, saved_at DESC)` index for the current-user saved list.

### `notification_events` / `notification_delivery_logs`

Outbox + delivery audit. Unique `event_key` on events. Claim index `(status, next_attempt_at)`.

### `media_assets`

Object-storage metadata only — image bytes never enter Neon. `object_key` is unique and immutable per stored version; replacing an image creates a new asset/key. `bucket`, `mime_type`, `file_size` (refreshed from storage on confirm), `visibility` (`public` | `private`), `status` (`pending` → `ready`, or `failed`), `purpose` (`profile` | `group` | `outing` | `place` | `chat`), `owner_id` (Firebase UID), optional `user_id`/`group_id`/`outing_id`/`place_id` links, `verified_at`, and `upload_expires_at` for orphan cleanup.

Entity image fields (`users.image_url`, `groups.image_url`, `outings.image_url`, `places.cover_image_url`, `place_images.image_url`) keep storing strings. A row may hold a legacy absolute http(s) URL or the stable reference `media://<media_assets.id>`. Public place assets resolve to the CDN URL; private assets resolve on demand through short-lived signed GET URLs after permission checks. Linking the asset to an entity is a separate column update, so covers may be uploaded before the group/outing row exists (`group_id`/`outing_id` null until attach).

Indexes: owner, cleanup `(status, upload_expires_at)`, and each optional entity link.

## 3. Enums (Prisma)

`attendance_status`, `group_role`, `notification_type`, `outing_occasion`, `outing_type`, `outing_status`, `vote_close_reason`, `outing_vibe`, `price_level`, `weekday`, `invitation_status`, `notification_event_type`, `notification_channel`, `notification_event_status`, `media_visibility`, `media_status`, `media_purpose`.

## 4. Important invariants

1. Firebase UID = `users.id`.
2. Outing Owner = `outings.created_by` (not a global role).
3. One selection per `(outing_id, user_id, option_id, round_number)`; multiple selections form one caller ballot.
4. Winner option must belong to same outing (composite FK).
5. Attendance changes must never mutate `outing_votes`.
6. Confirmed winning location must stay consistent with `winning_option_id`.
7. Notification outbox + in-app rows use `event_key` for idempotency.
8. Pending invitations are not eligible voters.
9. Database constraints enforce outing type/group consistency, an end after a start, vote-deadline duration metadata range (1–168 hours), and draft clock fields (hour 0–23, minute 0–59). Existing historical rows must be audited before constraints are validated.
10. Chat seen state is derived from `chat_reads`; `chat_messages.delivery_status` was removed.
11. Media binaries are never stored in Neon; only `media_assets` metadata/object keys are persisted.
12. An entity image field holds either an absolute http(s) URL or a `media://<uuid>` reference — never a signed URL, local path, or binary.
13. `media_assets.status` must be `ready` and the reference must match the entity purpose before an asset can be attached.

## 5. Transaction requirements

| Operation | Requirement |
|-----------|-------------|
| Create outing | Create outing + owner attendance Going |
| Replace candidates | Delete votes + options + insert options; preserve `vote_ends_at` |
| Cast vote | Lock outing, validate current round/deadline, persist selection; remain open |
| Deadline close / tie-break | Lock outing row; resolve tallies; update status/winner |
| Zero votes at close | Freeze all current candidates as tied; await creator |

## 6. Data ownership

| Data | Owner |
|------|-------|
| Profile | User (self) |
| Group | Group creator / group owner role |
| Outing lifecycle | Outing creator |
| Votes | Eligible member (own vote only) |
| Attendance | Participant (owner forced Going) |
| Chat | Participants |
| Saves | User |
| Media assets | Uploader (`owner_id`); group/outing/chat visibility follows participants |
| Places catalog | Backend content APIs (auth for mutations) |

## 7. Current vs future

Current schema matches product scenario rebuild (`draft/voting/confirmed/cancelled/past`, vote PK, saved_places, notification outbox). Do not document obsolete enums (`upcoming`, `not_voted`) as current.

Historical notes and audits: `docs/audit/`, `docs/system-design/`.

## Related

- [`BUSINESS_LOGIC.md`](BUSINESS_LOGIC.md)
- [`SYSTEM_DESIGN.md`](SYSTEM_DESIGN.md)

### Nearby place search

The service computes nearby results from active rows in `places` with coordinates. It uses indexed geographic bounds followed by a spherical distance filter and nearest-first ordering. Discover and Nearby do not have separate tables.

### Initial vote candidates and fixed locations

Initial group vote candidates reuse `outing_vote_options` and `sort_order`. The outing transaction stores them together with the outing and owner attendance. It uses the existing creator-scoped unique request key and PostgreSQL transaction advisory lock to replay a committed create safely. Fixed catalog selections use `outings.location_place_id`; latitude and longitude remain nullable, including for older catalog entries. No map-specific migration is required.


## Stable chat mention storage — 2026-11-11

Mentions are encoded inline in existing `chat_messages.text` as `<@URI-encoded-user-id|URI-encoded-display-name>`. IDs are stable Firebase UID/Neon user primary keys; labels are canonicalized from Neon at write time. Existing message/client UUID and notification/outbox uniqueness provide retry deduplication. No schema migration is introduced. The realtime invalidation buffer holds no durable application state and is intentionally lost on process restart.

## Password recovery security state — 2026-11-11

Additive migration `20261111180000_password_recovery` introduces two tables. It was applied to the configured application schema on 2026-11-11 with `prisma migrate deploy`, after confirming it was the only pending migration. The real recovery preflight subsequently succeeded without sending SMS or changing a password.

- `password_recoveries`: request digest PK, existing `user_id` FK with delete cascade, bound E.164 phone, SHA-256 version digest of existing bcrypt hash, creation/expiration timestamps, unique nullable phone-sign-in proof digest and reset-secret digest, nullable consumed timestamp. Expiry is indexed. Successful consumption and password CAS update are one transaction; competing grants are invalidated.
- `password_recovery_limits`: digest key PK, integer attempts, indexed expiry. Atomic upsert provides shared fixed-window limits, without storing raw IP addresses or opaque credentials.

No plaintext passwords, OTPs, Firebase ID tokens or raw recovery secrets are persisted. Only the existing `users.password_hash` is updated. Replay markers survive beyond accepted proof lifetime; rows expired more than a day ago and expired limit buckets are cleaned during recovery starts.

## Confirmed-fixes persistence notes — 2026-11-13

No schema or migration changed. Retry-safe draft creation reuses the existing UUID primary key via Idempotency-Key. Update/delete optional If-Match checks reuse updated_at inside a row lock. Updates advance the timestamp by at least one API millisecond to distinguish consecutive writes. No tables, roles, Redis store or location-verification provider were added. The existing draft schema has no guest-phone column; phone-contact selections stay in the local cache and are not cross-device canonical data. Legacy unscoped preferences are retained untouched and are not silently attributed to another signed-in account.

## Neon migration synchronization check — 2026-11-13

The owner requested deployment of any pending database changes before committing and pushing the local working tree. Live Prisma Migrate status on the configured Neon direct endpoint reported all 12 local migrations applied, through `20261112120000_media_assets`. A separate read of `_prisma_migrations` confirmed 12 completed/non-rolled-back migrations and matching SHA-256 checksums for every local migration.sql. There were no pending or mismatched migrations, so no migration deployment or application-data change was needed. The initial pooled connection failed; retry used the same direct-host/channel-binding normalization already present in backend database configuration. No schema diagram change was required.


## Phase 3 migration verification — 2026-11-14

A private logical snapshot and rollback-only recovery rehearsal are recorded in `audit/PHASE_3_DATABASE_BACKUP.json`. Every application table plus Prisma history was restored with matching row checksums and foreign keys before applying the exact vote-key migration to the restored schema. The migration was deployed with Prisma Migrate. `audit/PHASE_3_DATABASE_DEPLOYMENT.json` confirms the applied file checksum, primary key, valid constraints, preserved source vote checksum and absence of disposable schemas. No `db push`, reset or data deletion is used.

## Phase 4 prepared migration — 2026-11-14

`20261114000000_special_event_occasions` adds `celebration` and `other` to outing_occasion (also used by drafts). It replaces outings_type_group_consistency with `(type=group AND group_id IS NOT NULL AND occasion=none) OR (type=special_event AND occasion<>none)`. Special-event group_id is optional; existing UUIDs and foreign keys are untouched. The existing NOT VALID historical-row policy remains; new and updated rows are constrained. A 5-second lock timeout bounds migration lock acquisition. The migration is verified against existing Birthday/Wedding fixtures in a disposable schema, **not deployed to the configured application schema by this task**. The ER diagram's optional group relation is corrected above.


## Seven-day deadline duration metadata — 2026-11-14

Migration 20261114010000_voting_deadline_durations expands only outings_vote_deadline_range and outing_drafts_vote_deadline_range from 72 to 168 hours. Existing nullable smallint columns, absolute vote_ends_at, IDs and FKs are retained. No new column, table or endpoint is required. Backup/recovery rehearsal and scoped Prisma deployment were verified against the configured Neon target; unrelated pending feature migrations were excluded. VOTING_DEADLINE_DATABASE_DEPLOYMENT.json records checksums, source row preservation and validated live checks. The before-start rule is enforced at backend creation; historical rows are not rewritten.


## No-response default semantics — 2026-11-14

No schema migration is required for No response. An absent outing_attendance response is the durable unanswered state, combined with current persisted participation on authorized reads. It is serialized as no_response in the read roster with nullable updated_at, while actual stored responses retain the existing three-value enum. No synthetic response is inserted on a GET or inferred from location votes.


## Phase 5 chat deletion representation — 2026-11-14

No database migration. Existing chat_messages.text permits an empty string, used by DELETE as a tombstone. The UUID, outing/sender keys, client-message unique key and sent_at remain, preserving deduplication/read/pagination behavior. PATCH cannot restore a tombstone. Its existing-row update predicate also requires sent_at > application current time minus 60 seconds; no timestamp column or migration is added. API creation still requires nonblank text; Flutter renders empty canonical text as a localized deleted-message label. This is logical content deletion, not physical row removal or erasure of previously delivered notifications/device caches.


## Android system notification additions — 2026-11-14

Migration `20261114030000_android_system_notifications` adds only `users.notification_preferences JSONB NOT NULL DEFAULT '{}'`, `notifications.data JSONB NOT NULL DEFAULT '{}'` plus `user_fcm_tokens.notification_version SMALLINT NOT NULL DEFAULT 1` constrained to 1/2, and notification_event_type values for group/membership/outing/voting/RSVP/arrival/reminder events and silent update/read controls. Existing inbox/outbox/read/token/delivery-log tables and event-key uniqueness remain. Firebase stores no application records. Empty preference JSON resolves to defaults in the backend, with lock-screen previews hidden.

Business mutations persist deterministic notification IDs and event-keyed outbox rows in the same PostgreSQL transaction. Existing chat UUID retry uniqueness is unchanged. Worker attempts increment on claim; expired processing leases are reclaimed after five minutes and exhausted rows dead-letter. Successful device-token row IDs are retained in existing delivery-log JSON to retry only failed devices. No new queue, notification history table, read table or Firebase database is introduced.

The migration was initially exercised only in disposable verification schemas. On 2026-11-14, the owner-authorized release/deployment task applied it to the configured Neon application branch (`br-fragrant-heart-avfm4h2t`, project `rough-mountain-69896781`). All 16 local migrations are now applied with matching checksums. A private logical backup and rollback-only restore/migration rehearsal covered 27 public tables and 662 rows; original application-column checksums remained unchanged after deployment. The three new NOT NULL/defaulted columns, validated token-version constraint and all added enum labels were read back. See `audit/NOTIFICATION_MIGRATION_DEPLOYMENT.json` and `audit/RELEASE_APK_NEON_DEPLOYMENT.md`. ER diagram relationships are unchanged; these are additive attributes.


## Places catalog extension — 2026-11-14

Migration `20261114040000_places_catalog_sync` extends `places` without replacing its UUIDs, cover images, prices, hours, outing options, saved places or media links. `cover_image_url` is reused as the image field; catalog list responses additionally expose `image_url`. New fields cover bilingual names, nullable category, contact/address/opening-hours data, OSM identity/region/tags, lifecycle status/evidence timestamps, manual management and consecutive complete-cycle absence count. Existing rows default to source=manual; legacy inactive rows receive unverified status and remain inactive. No fabricated category/address/contact backfill occurs.

`place_categories` (36 stable bilingual entries, seven groups, icons and legacy outing-vibe projection), `vibes` (15 bilingual entries), and `place_vibes` (composite PK and mapping provenance) supply taxonomy. `place_sync_runs` records timing, completeness, dry-run, coverage/progress, counters and errors. `place_sync_lock` is the single expiring/fenced worker lease. `place_status_changes` records old/new status, run ID and JSON evidence. Status/source checks, source identity uniqueness, category/status/region/vibe indexes and the existing coordinate index are retained/extended; a partial active-coordinate index is intentionally SQL-managed. Categories/vibes carry revision timestamps. Foreign keys restrict deletion of referenced catalog data.

The deployment script verifies the configured Neon target and migration checksums, backs up all public rows privately, rehearses restore/migration in a rolled-back schema and checks original-column checksums after Prisma Migrate. See [deployment evidence](audit/PLACES_MIGRATION_DEPLOYMENT.json).


## Release migration review — 2026-11-14

Current UI/map/Home/Settings/group-leave changes introduce no Prisma schema or migration SQL changes. All 17 local SQL SHA-256 checksums match successful Neon history, with no incomplete migration or pending SQL. The target-checked Prisma migrate deploy command completed with no pending migrations. Before/after schema, migration history and application-row fingerprints are unchanged. No migration was reapplied and no backup/restore was needed for this no-op check. Group deletion remains an application transaction/authorization change, not a schema change. [Review and release notes](audit/NEON_GITHUB_RELEASE.md). No ER diagram change is required.


## Free-source ingestion and provenance — 2026-11-15

The deployed migrations `20261114050000_places_free_ingestion` and `20261114051000_places_unknown_price_absence` extend the existing catalog. `places.source_id` is widened to 128 characters and the source check accepts validated Overture place identities alongside manual/OSM identities. Unknown `price_level` is nullable with no fabricated default; existing values remain unchanged. `place_vibes` adds nullable confidence and evidence. Hours, images and prices gain source ownership; images also carry license/attribution/source URL. Manual ancillary rows remain protected.

The audit found `place_sync_logs` absent, so it was added with a restrictive run FK and run/time index. Existing `place_sync_runs` gains source and processed_count. `place_source_records` holds unique (source,source_type,source_id), canonical place FK, separate raw evidence/license/attribution/release/region and seen/absence metadata. last_absence_release prevents counting one release twice, including city-scoped runs. The existing place UUID, all outings/votes/saved-place/media FKs, source uniqueness and coordinate/partial-active indexes are retained. No table reset, truncation or place deletion occurs. No new spatial extension is required for indexed bounded coordinate queries.

```mermaid
erDiagram
  places ||--o{ place_source_records : provenance
  places ||--o{ place_vibes : classified
  vibes ||--o{ place_vibes : defines
  place_categories ||--o{ places : categorizes
  place_sync_runs ||--o{ place_sync_logs : diagnostics
  places ||--o{ place_status_changes : availability
  places ||--o{ place_hours : sourced_hours
  places ||--o{ place_images : licensed_images
  places ||--o{ place_prices : evidenced_prices
```

Scheduling tables are not added: imports are manual only at the owner's request. See [schema audit, backup/deployment evidence and real import counts](audit/PLACES_INGESTION.md).


## Release verification — 2026-11-15

The owner-authorized GitHub/Neon release check verified all 19 local migration checksums against the configured Neon project/branch. Both places migrations (free ingestion and unknown price/absence tracking) were already applied. Prisma migrate deploy succeeded with no pending SQL. Schema, migration history and application-row fingerprints were unchanged. Evidence: `audit/NEON_RELEASE_SYNC_RESULTS.json`. This was a no-op deployment verification, not a second application of the migrations.


## Multi-branch places — 2026-11-15

Places remain physical branches with stable UUIDs and existing outing/vote, taxonomy, hours, image and price relations. Nullable place_brands association and bilingual aliases identify shared brands. Explicit brand evidence and conservative address/distance matching prevent name-only physical merges; ambiguous matches are logged. Independent places remain supported. Existing source/type/source_id fields provide namespaced external identity, with an additional SQL uniqueness index.

GET /api/places accepts brand_id; GET /api/place-brands/:id and /:id/branches expose metadata and paginated physical branches. Nearby and detail DTOs carry brand/branch metadata. Flutter reuses catalog Provider/repository/cache queries for explicit branch selection; map pins and outing payloads retain physical IDs and coordinates. No category/vibe defaults are inherited. Existing manual import operation is retained; no weekly scheduler is restored.

Verification: ten requested scenarios passed through served Swagger/HTTP against local PostgreSQL/WASM, migration applied twice, 15 catalog logic tests passed, TypeScript and Prisma validation passed. Targeted Dart analysis has no errors/warnings and three existing style infos. Flutter runtime, themes/locales/sizes/input states and device/realtime behavior were not exercised. See audit/PLACE_BRANCHES_OPENAPI_RESULTS.json and audit/PLACE_BRANCHES_MIGRATION_DEPLOYMENT.json for deployment status.

```mermaid
erDiagram
  place_brands ||--o{ places : branches
  place_brands ||--o{ place_brand_aliases : names
  places ||--o{ outings : selected_branch
```


## Voting rounds migration — 2026-11-15

`20261115010000_location_voting_rounds` adds `outings.current_voting_round`, `resolution_method`, `resolved_at`, plus `outing_voting_rounds` and `outing_voting_round_options`. Existing `outing_votes` gains default round 1 and a four-column primary key. Round options persist eligible option IDs, frozen counts and tied flags. Composite foreign keys prevent cross-outing/round votes; SQL checks, unique round numbers and a partial index enforce one active round. The current-round FK is deferred; insert triggers initialize round 1 and its candidates for existing creation paths. These SQL-only checks/triggers/partial index supplement the Prisma model.

Existing outings/ballots are backfilled without changing original columns or historical confirmed locations. Deployment to the verified configured Neon branch passed backup/restore rehearsal for 37 tables / 200,478 rows; original application columns were unchanged, five initial rounds were backfilled and no orphan votes remain. Metadata evidence: [deployment](audit/LOCATION_TIE_MIGRATION_DEPLOYMENT.json). Private backup rows remain ignored under `backend/.database-backups/`. No historical zero-vote cancellations were reopened. Historical confirmed rows retain their original close metadata; new transitions populate resolution method/time.

## Read-path indexes — 2026-11-20

Current-round ballots use `(outing_id, round_number, user_id)` alongside the existing
multi-place primary key. The notification inbox counts unread rows using
`(user_id, is_read, created_at)` and retains the existing chronological index for normal paging.
The default catalog uses `(status, is_active, updated_at DESC, id ASC)` for the first page
and timestamp cursor bounds. Viewport and radius filters continue to use the coordinate indexes.

The catalog index builds concurrently in a single-statement migration. The two other indexes
build in a transaction with a five-second lock acquisition timeout. Both migrations were deployed
to the configured Neon branch and all three indexes were verified. See the
[database indexing audit](audit/DATABASE_READ_PERFORMANCE.md) for deployment, inventory and local evidence.

## Outing location snapshot — 2026-11-22

`20261121000000_outing_location_snapshot` adds nullable address and category snapshots to confirmed outings and vote options. Old rows remain valid. The application may be rolled back independently of these columns. The Prisma model maps the installed voting-round keys and the referential actions on vote options, recoveries and place brands. The current-round foreign key's deferrability is defined in SQL.

The migration was applied after restoring and checksumming the verified Neon branch backup on disposable PostgreSQL. Readback confirmed all 25 migration records, four new columns and no Prisma-detectable difference. See the [production readiness report](audit/PRODUCTION_READINESS.md).

## Saved personal locations and starting preferences — 2026-11-26

Migration `20261126000000_saved_starting_locations` adds the `saved_location_type` enum, `saved_locations`, and `default_starting_locations`. No backfill is required. Existing bookmarks and device-local private pins keep their current storage and IDs.

- `saved_locations` has a generated UUID, a required Firebase UID FK, a nonblank name (up to 100 characters), a required type, checked double-precision latitude/longitude, optional approximate area, optional private address, an optional catalog place UUID, and created/updated timestamps. A user owns zero or more locations. Account deletion cascades to personal rows. The optional place association becomes null if the catalog place is deleted. Deleting a personal location leaves the catalog intact.
- `default_starting_locations` has one row per configured user, keyed by the required user UID, with nullable personal and bookmark reference columns and a required updated timestamp. The check constraint requires exactly one reference per row. Composite foreign keys include the owner UID. They cascade deletion when the referenced location or bookmark is removed. Clearing a preference deletes its row. The existing coordinated profile deletion cascades to both tables in its PostgreSQL transaction.
- `saved_locations(user_id, id)` is unique for ownership checks and the composite reference. `(user_id, created_at DESC, id)` supports the owner list. `(place_id)` supports catalog unlinking. For dependent preference lookups the primary key already locates at most one row per UID. The existing `saved_places(user_id, place_id)` primary key backs the bookmark lookup.

## Transportation preferences

Migration `20261126000100_transportation_preferences` adds one nullable `transportation_mode` enum column to each of `users`, `saved_locations`, and `saved_places`. It depends on `20261126000000_saved_starting_locations`. Existing records start with a null preference. Bookmark metadata belongs to the composite `(user_id, place_id)` association. Public catalog storage and ER relationships are unchanged. Migration `20261129000100_add_road_transportation_modes` extends the shared enum with `BICYCLE`, `MOTOR_SCOOTER` and `TAXI` for account, saved-location, bookmark and temporary preferences. Existing enum values and records are preserved.

## Smart Meetup location privacy

Migration `20261126000200_location_privacy` adds the `location_visibility` enum and a one-to-one location settings extension to the user profile. Absent rows resolve to approximate visibility and disabled consent. Stored rows carry the same defaults, an update timestamp and a coordinate-free authorization revision. A check constraint requires both the consent timestamp and version when enabled and clears both fields when disabled.

Exclusions use `(user_id, group_id)` as the primary key and a group index for cascading deletion. The application checks membership separately. The user foreign keys cascade when the coordinated deletion transaction removes the account. The exclusion's group foreign key cascades when the group is deleted.

## Group Smart Meetup

Migration `20261126000300_meetup_sessions` adds `meetup_sessions` with its own lifecycle and calculation statuses, expiry, optimization, version and a digest of input metadata. Participant coordinates remain in the existing location records. Partial unique indexes allow one active general session per group and one active session per group and outing pair. The group, outing and creator foreign keys cascade on deletion.

The configured Neon database received the meetup and three prerequisite migrations on 26 November 2026. A pre-release backup restored 42 tables and 212,209 rows with matching checksums. The four migrations passed rehearsal, and the Neon migration journal and session indexes were verified after deployment.

## Quick Meetup

The standalone session uses the existing creator FK, a null group and outing, and a partial unique index that allows one active standalone session per owner. The current default starting point is resolved through the owner's existing selection. No separate owner participant row is written.

`meetup_manual_participants` stores a session FK, a generated UUID, an optional name of up to 60 characters, an optional approximate area of up to 96 characters, coordinates, an optional transportation mode and timestamps. PostgreSQL checks coordinate ranges and label lengths. The session FK is indexed and cascades on deletion. Expiry and cancellation clear guest rows and the standalone input digest in the transaction that closes the session.

```mermaid
erDiagram
    USERS ||--o{ MEETUP_SESSIONS : owns
    MEETUP_SESSIONS ||--o{ MEETUP_MANUAL_PARTICIPANTS : contains
    USERS ||--o| DEFAULT_STARTING_LOCATIONS : chooses
```

Migration `20261126000400_standalone_meetups` was applied to the configured Neon branch on 26 November 2026 after restoring and verifying 47 tables and 212,213 rows and rehearsing the exact SQL in a rollback-only transaction. Readback matched the Prisma journal checksum and validated the two indexes and cascade FK. User, group, membership, invitation and session row counts were unchanged.

```mermaid
erDiagram
  GROUPS o|--o{ MEETUP_SESSIONS : scopes
  OUTINGS o|--o{ MEETUP_SESSIONS : scopes
  USERS ||--o{ MEETUP_SESSIONS : creates
```

## Temporary starting-location overrides

`starting_location_overrides` has one owner and exactly one context. Unique owner/context keys permit one row per owner for each meetup or outing. Composite foreign keys enforce ownership of saved locations and Saved Places and cascade on deletion. Only manual points store coordinates. The expiry index supports the scheduled sweep. A meetup override expires with its session or linked outing, whichever ends first. An outing override expires at `ends_at` or six hours after `scheduled_at`. If an outing moves earlier, the existing expiry can shorten.

Lifecycle, group exclusion and access changes delete affected rows. Withdrawal explicitly removes the owner's overrides and account deletion cascades. Override changes invalidate `meetup_sessions.input_version` or increment `outings.travel_input_version`. The latter provides the version for future travel estimates. The migration leaves permanent defaults and voting data in their existing tables.

### Meetup preferences

Migration `20261127000000_meetup_preferences` adds optional one-to-one session preferences and category selections referencing `place_categories`. The session owns the preference lifetime. PostgreSQL constrains the allowed ratings and travel-duration thresholds and uses enums for the travel mode, selected budget levels and selected priorities. The city search keeps these legacy travel fields in storage for compatibility. Existing sessions keep their other preferences and initially have no governorate selections.

```mermaid
erDiagram
  meetup_sessions ||--o| meetup_preferences : owns
  meetup_preferences ||--o{ meetup_preference_categories : selects
  place_categories ||--o{ meetup_preference_categories : identifies
  meetup_preferences ||--o{ meetup_preference_search_regions : selects
  search_regions ||--o{ meetup_preference_search_regions : identifies
  search_regions o|--o{ places : classifies
```

Migration `20261129000000_meetup_search_regions` adds ISO 3166-2 governorates, bilingual labels, active status and the existing catalog's OpenStreetMap administrative boundaries. A nullable indexed place FK uses coordinate containment on initial backfill, insert and changes to coordinates. Unmatched or overlapping boundaries leave the FK empty. Existing display city, district and import metadata retain their values. The session preference join uses a composite key and a reverse index. The place indexes cover governorate, active status, category and price level. A partial expression index supports minimum-rating filtering. Adding a governorate uses another catalog row and region boundary. Existing place coordinates can be reclassified through `classify_place_search_region` after boundary changes.

The earlier read-only Neon catalog check found 11,607 active places with no price summary level or minimum. Eleven itemized EGP entries had evidence for free admission. Admission is a separate measurement from cost per person, so those entries can support comparable admission ranking within a category and do not establish a venue budget level. The migration adds no price thresholds.

### Meetup calculation results

Migration `20261127000200_meetup_realtime` records evaluated public place IDs on existing calculation rows. Previously stored attempts are backfilled from their recommendations. Targeted candidate changes can stale those attempts, while effective input changes advance the session's existing `input_version`. Triggers coalesce cascaded changes to the same dirty session within one transaction.

The existing `notification_events` table stores Meetup event IDs, type, timestamp and processing status. A database constraint limits the event payload to the session ID, input version, change type and calculation attempt when applicable. The Meetup expiry job removes processed and dead Meetup events after seven days.

Migration `20261127000100_meetup_results` records calculation attempts by session and input version with an input fingerprint, policy version, readiness counts, status and expiry. Migration `20261129000200_meetup_discovery_batches` expands ranks to 1–10, adds a pool-exhaustion marker to each calculation, and supports a seeded UUID range walk with a partial index on active `(search_region_id, id)`. Unique calculation/place and calculation/rank pairs enforce batch uniqueness.

`meetup_discovered_places` uses a composite primary key of session, input version and place ID. The discovery use case atomically appends up to 50 entries per version with recommendation publication. The ledger retains a place ID if its venue row is deleted and cascades on session deletion. Recommendation estimate snapshots store normalized routing outcomes with no origin coordinates or geometry. The stale transition trigger and expiry job clear snapshots when they leave the valid calculation window. Legacy aggregate columns remain for historical rows.

Migration `20261129000300_meetup_incremental_search` adds requester-scoped searches, durable batches and a per-search place ledger. Each search stores its city and filter snapshot, fingerprint, seed, scan position, result count and lifetime. Each batch stores its idempotency key, cursor, input version, stage, lease and committed place IDs. The batch can reference an existing calculation for the recommendation rows. Unique requester and session keys protect start retries, and partial indexes enforce one current search per requester and one running batch per search. The ledger enforces one row per search and place and permits only one row per position from 1 to 50. Publication writes the batch, recommendations, ledger positions and new count in one transaction.

```mermaid
erDiagram
  meetup_sessions ||--o{ meetup_calculations : owns
  meetup_sessions ||--o{ meetup_discovered_places : tracks
  meetup_calculations ||--o{ meetup_recommendations : ranks
  places ||--o{ meetup_recommendations : identifies
  users ||--o{ meetup_discovery_searches : requests
  meetup_sessions ||--o{ meetup_discovery_searches : scopes
  meetup_discovery_searches ||--|{ meetup_discovery_batches : contains
  meetup_discovery_searches ||--o{ meetup_discovery_places : tracks
  meetup_discovery_batches o|--o| meetup_calculations : publishes
```

Session version or lifecycle changes and relevant venue deactivation, removal and coordinate changes invalidate the affected attempts. Session deletion cascades through results. Venue deletion removes the affected recommendation rows and marks their calculations stale.

```mermaid
erDiagram
  USERS ||--o{ STARTING_LOCATION_OVERRIDES : owns
  MEETUP_SESSIONS o|--o{ STARTING_LOCATION_OVERRIDES : scopes
  OUTINGS o|--o{ STARTING_LOCATION_OVERRIDES : scopes
  SAVED_LOCATIONS o|--o{ STARTING_LOCATION_OVERRIDES : references
  SAVED_PLACES o|--o{ STARTING_LOCATION_OVERRIDES : references
```


## Smart Meetup outing creation

The create transaction consumes the calculation ID and selected catalog IDs. It stores the accepted venues in the existing `outings` and `outing_vote_options` fields with their catalog snapshots. The creator-scoped `create_request_key` still identifies the first successful submission. The outing has no dependency on the source session or calculation, so deleting either leaves the outing available. Saved drafts retain the source IDs on the first entry of the existing `selected_places` JSON array for revalidation on submit. The handoff requires no new schema and stores only catalog venue details and source IDs in the draft.

## Branch ratings and reviews

Migration `20261126000600_place_reviews` adds the following relations and keeps existing catalog and user rows intact.

```mermaid
erDiagram
  places ||--o{ place_reviews : receives
  places ||--o| place_rating_statistics : summarizes
  users ||--o{ place_reviews : writes
  place_reviews ||--o{ place_review_reports : receives
  users ||--o{ place_review_reports : submits
  users ||--o{ place_review_blocks : blocks
  users ||--o{ place_review_blocks : is_blocked
```

The branch/author key is unique and PostgreSQL checks the rating range, moderation enum, and aggregate consistency. A trigger applies visible rating deltas to a branch row in the same transaction as the review operation. The average is derived from sum and count. The statistics timestamp increases per branch and the statistics trigger records a catalog change and sends the existing transaction-committed invalidation. A visibility-hidden review is excluded from all public statistics. Account deletion cascades from the user to reviews, reports and both sides of reviewer blocks. The branch foreign key restricts hard deletion while reviews exist. Normal import refreshes reuse branch IDs and archival preserves history.

Top Rated derives the global prior and its cursor version from populated `place_rating_statistics` rows in the same PostgreSQL statement that ranks candidates and reads the page's public aggregates. The version incorporates the configured weight and the per-branch sums and counts, so a redistribution can invalidate a cursor even when global totals match. This query uses the existing aggregate table and branch primary key. It adds no stored score, statistics table or index.

Run `pnpm project production tsx scripts/reconcile-place-ratings.ts` to count drift. `--repair` target-checks the database and briefly locks review and statistics writes while replacing only drifted rows. Repair triggers the catalog invalidation. The backup utility supports both ratings trigger functions for future restore rehearsals. See [release verification](audit/PLACE_REVIEWS_VERIFICATION.md) for the Neon rollout status.


## Personal route preview data

Route previews reuse contextual starting locations, temporary overrides, current meetup recommendations and outing venue snapshots. Per-participant estimates and preview geometry stay in process memory. The existing override consent-version column records the combined contextual and routing permission when the owner explicitly grants both. The routing cache has a bounded TTL and derives its keys from account scope, graph version, points and routing profile.


## Location request and departure reminder storage

`20261127000300_location_requests_departure_reminders` extends the existing push event enum and adds partial indexes to query recent requests by sender or recipient. The inbox and outbox retain their event-key constraints. Account deletion removes location requests involving that account.

`departure_reminder_preferences` has one optional row per user. `departure_reminders` has one row per user and outing for the departure purpose, with a unique deduplication key, an estimate reference, input fingerprint and UTC schedule and lifecycle timestamps. The status/schedule index supports a future due scan. The outing and user indexes support scoped invalidation and account cleanup. Foreign keys cascade on account and outing deletion. Pending rows are invalidated transactionally when relevant outing, participant and travel inputs change.
