# Yalla 5roga database architecture

Database V2 is the persistence contract for this checkout. The repository contains 94 Prisma models, the `20261202000000_database_v2_initial` baseline, and forward migrations. The baseline verification recorded two restored accounts and a rebuilt provider catalog on Neon PostgreSQL 18.7 with PostGIS 3.6.4. See the dated [baseline verification](database-v2/verification-report.md) and [account preservation evidence](database-v2/user-preservation-report.md).

The separately developed `codex/geographical-restructuring` checkout has its own schema and migration chain built around `geographical_entities`. Use the schema and migrations from the checkout you are running. The two implementations have distinct area foreign keys and migration histories.

## Authority and reference

- [Prisma schema](../backend/prisma/schema.prisma) defines modeled columns, enums, composite keys, relations and indexes. [Baseline SQL](../backend/prisma/migrations/20261202000000_database_v2_initial/migration.sql) defines the exact PostgreSQL types, generated columns, triggers, views, functions, partial indexes and deferrable constraints.
- Read the [ERD](database-v2/ERD.md), [column and enum dictionary](database-v2/data-dictionary.md), [foreign-key matrix](database-v2/relationship-matrix.md) and [deletion policies](database-v2/deletion-policies.md) for reference. The [legacy mapping](database-v2/legacy-mapping.md) records the migration from the retired schema.

## Domain boundaries

| Domain | V2 contract |
| --- | --- |
| Accounts | Firebase proves identity and `users.id` preserves the UID. PostgreSQL stores user status, unique E.164 phones, optional bcrypt hashes and `default_transport_mode`. Notification and location privacy settings initialize without routing or WhatsApp consent. |
| Personal locations | `saved_locations` stores typed private points, transportation, per-location visibility and retry metadata. `saved_location_group_permissions` restricts visibility by current group membership. `default_starting_locations` stores one personal default whenever an account has personal locations. A legacy bookmark default may exist for an account with zero personal locations. |
| Catalog and geography | `places.area_id`, `areas.governorate_id`, and `governorates.country_id` are required foreign keys. Each branch is a physical place row with a required primary category and an optional brand. Brand attachment requires a market in the branch's country. PostGIS derives the location point from latitude and longitude. The public eligibility view and source ingestion are explained in the [place catalog guide](development/PLACE_CATALOG.md). |
| Media and reviews | Entity asset keys resolve through `media_assets`. Place images have identity, rights, availability and publication controls. Review summaries and Bayesian ranking derive from eligible first-party reviews. External ratings retain independent provenance. |
| Membership and outings | `groups.owner_id` references a group member through a deferred constraint. `outing_participants` owns outing participation. Attendance and arrival use separate rows. Composite foreign keys scope ballot options and winners to the correct outing and round. Chat is outing-scoped and uses client message IDs and tombstones. |
| Meetup and delivery | Meetup preferences use governorate, category and budget joins. Consent and input versions govern calculation and recommendation visibility. Discovery results are capped at 50 positions per search. The outbox uses scoped idempotency, leases and checked delivery state. Departure reminders are invalidated when their inputs change. |
| Synchronization | The backend exposes a catalog generation, commit-ordered revisions and an opaque head cursor. Compact changes update Flutter's installed SQLite public catalog and its spatial and text indexes. A generation change or expired cursor triggers verified snapshot recovery. [Discover synchronization](development/DISCOVER_LOCAL_CATALOG.md) |

## Personal location settings

The location settings migration extends `location_visibility` with `exact` and permits null `group_location_privacy_overrides.visibility_override` for routing-only overrides. The existing composite membership foreign key removes a group override when its membership is deleted. A first-location trigger creates the personal default and marks onboarding complete. A deferred trigger checks the default invariant on changes to the selection. The existing owner-and-location composite foreign key enforces ownership. REST mutations lock the account row and commit default replacement with deletion. The migration preserves valid existing personal defaults and backfills missing personal selections deterministically.

## Smart Meetup spatial discovery

The search queries `discoverable_places` and joins the administrative hierarchy for country, governorate, and area filters. The V2 `places_location_idx` GiST index supports a bounding-box prefilter on the generated `places.location` point. PostGIS `ST_Covers` applies the exact polygon predicate, including the boundary and excluding hole interiors.

A shared reachable region comes from the intersection of participants' routed polygons. PostGIS stores the result as `geometry(MultiPolygon,4326)` in `meetup_calculations.shared_area`. It may cross administrative boundaries or contain disconnected components and holes. The calculation record and invalidation rules tie it to the session input version and current routing consent. Administrative `areas` retain their own geography. Country and governorate preferences use V2 relations. Optional area IDs are validated against the hierarchy and stored in the requester search configuration snapshot. See [Smart Meetup search](development/SMART_MEETUP_SEARCH.md).

Nationwide ingestion uses the existing `governorates`, `areas`, source identities and GiST indexes. The forward migration `20261203010000_catalog_outdoor_and_learning_categories` adds six localized taxonomy rows and extends the active Egyptian eligibility policies with those category IDs. It adds no Prisma models or columns. [Place catalog runbook](development/PLACE_CATALOG.md)

The compact catalog dependency migration extends the existing revision feed to cover related publication inputs, brand aliases and media changes. The forward migration `20261204010000_compact_catalog_public_detail_dependencies` tracks public gallery credit changes and shared global brand logo media using that feed. Trigger routines with a fixed search path can append dependency revisions for a restricted writer. Direct execution of the private bulk routine remains restricted. The migrations retain the V2 public eligibility projection and canonical ID hierarchy. SQLite adds device-local search and spatial indexes. PostgreSQL keeps its existing PostGIS discovery path for Smart Meetup and legacy fallback.

The catalog state row lock orders revision allocation with commits. A publication reads that state and public records in one repeatable-read transaction. The automatic job defers an active bulk import lease within that transaction. The verified R2 manifest is the durable publication checkpoint. An independent PostgreSQL session lock serializes the publisher and CLI operations without locking catalog rows during R2 uploads. Direct SQL changes and deletes between successful publications remain represented in the existing revision feed. [Catalog publication workflow](development/DISCOVER_LOCAL_CATALOG.md#publisher-and-development-distribution)

The compact feed and downloadable archive derive their rating prior from first-party aggregates for venues in `discoverable_places`. Withdrawn, prohibited and otherwise ineligible places are outside this public calculation. The 2026-12-05 main target had zero ineligible venues with nonzero first-party rating counts, so this correction does not change its published rating prior.

## Migration and application cutover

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
