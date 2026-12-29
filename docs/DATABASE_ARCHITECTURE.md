# Yalla 5roga database architecture

Saved-location operations use a transaction-local identity on standalone operations. The guarded [RLS rehearsal](../database/security/rls-rehearsal.sql) is outside the deployment chain. See [live role evidence and cutover requirements](audit/SECURITY_HARDENING_2026_12.md#neon-and-rls).

Database V2 is the persistence contract for this checkout. The repository contains 94 Prisma models, the `20261202000000_database_v2_initial` baseline, and forward migrations. The baseline verification recorded two restored accounts and a rebuilt provider catalog on Neon PostgreSQL 18.7 with PostGIS 3.6.4. See the dated [baseline verification](database-v2/verification-report.md) and [account preservation evidence](database-v2/user-preservation-report.md).

The separately developed `codex/geographical-restructuring` checkout has its own schema and migration chain built around `geographical_entities`. Use the schema and migrations from the checkout you are running. The two implementations have distinct area foreign keys and migration histories.

## Authority and reference

- [Prisma schema](../backend/prisma/schema.prisma) defines modeled columns, enums, composite keys, relations and indexes. [Baseline SQL](../backend/prisma/migrations/20261202000000_database_v2_initial/migration.sql) defines the exact PostgreSQL types, generated columns, triggers, views, functions, partial indexes and deferrable constraints.
- Read the [ERD](database-v2/ERD.md), [column and enum dictionary](database-v2/data-dictionary.md), [foreign-key matrix](database-v2/relationship-matrix.md) and [deletion policies](database-v2/deletion-policies.md) for reference. The [legacy mapping](database-v2/legacy-mapping.md) records the migration from the retired schema.

## Domain boundaries

| Domain | V2 contract |
| --- | --- |
| Accounts | Firebase proves identity and `users.id` preserves the UID. PostgreSQL stores user status, unique E.164 phones, optional bcrypt hashes and `default_transport_mode`. Account erasure preserves the row and stamps `deleted_at` when the cleanup journal is complete. The existing unique index allows multiple erased rows with null phones. [Deletion and retention](database-v2/deletion-policies.md#account-deletion-and-cleanup) Notification and location privacy settings initialize without routing or WhatsApp consent. |
| Personal locations | `saved_locations` stores typed private points, per-location visibility and retry metadata. `saved_location_group_permissions` restricts visibility by current group membership. `default_starting_locations` stores one personal default whenever an account has personal locations. A legacy bookmark default may exist for an account with zero personal locations. |
| Catalog and geography | `places.area_id`, `areas.governorate_id`, and `governorates.country_id` are required foreign keys. Each physical destination has one place row with a primary category. A place may have one `branches` membership pointing to a brand with a market in that place's country. `places.brand_id` is a transactional compatibility projection. PostGIS derives the location point from latitude and longitude. The [place catalog guide](development/PLACE_CATALOG.md) covers publication and ingestion. |
| Media and reviews | Entity asset keys resolve through `media_assets`. Place images have identity, rights, availability and publication controls. Review summaries and Bayesian ranking derive from eligible first-party reviews. External ratings retain independent provenance. |
| Membership and outings | `groups.owner_id` references a group member through a deferred constraint. `outing_participants` owns outing participation. Attendance and arrival use separate rows. Composite foreign keys scope ballot options and winners to the correct outing and round. Chat is outing-scoped and uses client message IDs and tombstones. |
| Meetup and delivery | Meetup preferences use governorate, category and budget joins. Consent and input versions govern calculation and recommendation visibility. Discovery results are capped at 50 positions per search. The outbox uses scoped idempotency, leases and checked delivery state. Departure reminders are invalidated when their inputs change. |
| Synchronization | The backend exposes a catalog generation, commit-ordered revisions and an opaque head cursor. Compact changes update Flutter's installed SQLite public catalog and its spatial and text indexes. A generation change or expired cursor triggers verified snapshot recovery. [Discover synchronization](development/DISCOVER_LOCAL_CATALOG.md) |

## Personal location settings

The location settings migration extends `location_visibility` with `exact` and permits null `group_location_privacy_overrides.visibility_override` for routing-only overrides. The existing composite membership foreign key removes a group override when its membership is deleted. A first-location trigger creates the personal default and marks onboarding complete. A deferred trigger checks the default invariant on changes to the selection. The existing owner-and-location composite foreign key enforces ownership. REST mutations lock the account row and commit default replacement with deletion. The migration preserves valid existing personal defaults and backfills missing personal selections deterministically.

The personal-default migration removes legacy bookmark-only default rows and adds a check to the existing relation. Saved-place bookmarks and context-specific overrides retain their own records. The setup flag belongs to the account and remains true after the last saved location is removed. Backend startup checks that this migration has been applied.

## Smart Meetup spatial discovery

Geographic search uses the existing `places_location_idx` GiST index over the generated WGS84 point. PostGIS intersects conservative origin bounds for index lookup and checks spheroidal distance from each authorized origin. Public eligibility and country, governorate and area relations govern branch eligibility. `ranking_details` stores evaluated points and geographic metrics for a policy-versioned calculation.

Migration `20261228000000_remove_transport_preferences` drops preference columns on users, locations, bookmarks, starting overrides and meetup participants. Calculated estimates keep their mode.

The forward migration `20261210030000_smart_meetup_geographic_search` changes the deferred travel-tally rule for geographic policy version 5. Historical results and transportation preferences keep their original types and data. New geographic batches write zero to legacy travel totals and store no route rows. Mode-only preference changes preserve the Smart Meetup input version while retaining outing reminder invalidation. The existing spatial index and tables serve the new pipeline.

## Migration and application cutover

For the optional private PostgreSQL container rehearsal while keeping Neon authoritative, see [VPS deployment](../VPS_DEPLOYMENT.md#private-postgresql-rehearsal).

Create future forward migrations after the V2 baseline. Rehearse the exact SQL and recovery on an isolated PostgreSQL/PostGIS database, then verify the target and deployed catalog. Keep application startup separate from schema changes. Follow the [production runbook](development/PRODUCTION_DEPLOYMENT.md) and [database verification procedure](database-v2/verification-report.md).

The application port includes forward migrations for private chat erasure, catalog updates, notification settings, invitation decision time, voting eligibility, and the manual catalog source. The baseline rollout and isolated backend compatibility checks have separate evidence. Check actual migration status on the intended target before any release. The [application cutover report](database-v2/application-impact-report.md) records the remaining release gates.

The Discover dependency migration completed on Neon Database V2 on 4 December 2026. The nine migration checksums matched the deployed history. Prisma reported an empty schema diff, and PostgreSQL-only object definitions matched the local replay and the Neon snapshot rehearsal. Counts and row fingerprints matched across all 94 application tables before and after deployment. [Database deployment receipt](audit/DISCOVER_LOCAL_CATALOG_DATABASE_DEPLOYMENT.json)


## Group activity receipts

Migration `20261205000000_group_activity_views` adds nullable `outing_participants.outing_seen_at` and `outing_voting_views(outing_id, round_number, user_id, seen_at)`. Views cascade with the existing participant or voting round and use a unique composite primary key. The participant lookup index supports receipt access and cascades. A partial chat index on outing, timestamp and message UUID includes sender ID and omits tombstones. Existing `chat_reads` remains the per-participant cursor.

```mermaid
erDiagram
    OUTING_PARTICIPANTS ||--o| CHAT_READS : "has chat cursor"
    OUTING_PARTICIPANTS ||--o{ OUTING_VOTING_VIEWS : records
    OUTING_VOTING_ROUNDS ||--o{ OUTING_VOTING_VIEWS : "is viewed"
```

The projection reads current accepted membership, then uses membership joining time, participant acceptance time and the chat cursor to exclude earlier messages. The timestamp and UUID tuple orders messages sharing a timestamp. Outings and rounds use their original creation timestamps and exclude work created by the caller. Seen timestamps are checked against the current membership period. The migration leaves existing rows in place. Eligible active work created since an existing user's join can initially appear unseen.

## WhatsApp BSUID & contact-sharing verification

Forward migration `20261227000000_whatsapp_bsuid_contact_verification` expands `whatsapp_challenges` with `language`, `sender_identity_type`, `sender_bsuid_hash`, `contact_request_status`, `contact_request_message_id_hash`, `contact_sharing_origin`, `verified_message_id_hash`, `failure_reason`, and transition timestamps (`contact_requested_at`, `contact_received_at`, `failed_at`, `cancelled_at`, `consumed_at`, `updated_at`). The state check constraint accepts `PENDING`, `WAITING_FOR_CONTACT_SHARE`, `CONTACT_RECEIVED`, `PHONE_MISMATCH`, `VERIFIED`, `CONSUMED`, `EXPIRED`, `CANCELLED`, and `FAILED`. Partial indexes support active BSUID lookup and outbound `contact_request_message_id_hash` correlation. `database/v2-runtime-grants.sql` explicitly grants runtime DML on `whatsapp_challenges`, `whatsapp_events`, `whatsapp_consent`, and `whatsapp_dispatch`.

## Settings feedback

Migration `20261229000000_settings_feedback` adds an account-owned queue and a trigger on account deletion states. See [access and retention procedures](SETTINGS.md). No database write is required to load the [bundled landmark atlas](MAP_DISCOVERY.md). Map references without a public place ID must stay separate from catalog venues.

## Outing chat voice messages & FCM renderer v3 — 2026-12-29

- Forward-only additive migration `20261230000000_chat_voice_messages` extends `chat_messages` with `message_type` (`VARCHAR(16) NOT NULL DEFAULT 'text'`), nullable `audio_media_id` (`UUID`, FK to `media_assets(id) ON DELETE SET NULL`), nullable `audio_duration_ms` (`INTEGER`, CHECK `500..300000`), and nullable `audio_waveform` (`JSONB`), plus `chat_messages_message_type_check` (`'text'`, `'voice'`) and index `chat_messages_audio_media_id_idx`. Existing rows default cleanly to `'text'`.
- Forward-only additive migration `20261230120000_fcm_renderer_v3` (PR #3) updates `ck_user_fcm_tokens_renderer_version` on `user_fcm_tokens` to allow `renderer_version IN (1, 2, 3)` so Android 8–16 clients registering `notificationVersion: 3` receive high-importance `yalla_*_v2` channels while older tokens remain compatible on `v1`.

