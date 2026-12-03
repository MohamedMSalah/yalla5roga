# Yalla 5roga database architecture

Database V2 is the application persistence contract. Neon `yalla5roga_database_v2.public` runs PostgreSQL 18.7 with PostGIS 3.6.4 and the single Prisma baseline `20261202000000_database_v2_initial`. It has 94 application tables. Both original accounts were restored. The catalog was rebuilt from provider data. The retired databases and their migration chains are outside the current architecture. See the [deployment and verification evidence](database-v2/verification-report.md) and [account preservation evidence](database-v2/user-preservation-report.md).

## Authority and reference

- [Prisma schema](../backend/prisma/schema.prisma) defines modeled columns, enums, composite keys, relations and indexes. [Baseline SQL](../backend/prisma/migrations/20261202000000_database_v2_initial/migration.sql) defines the exact PostgreSQL types, generated columns, triggers, views, functions, partial indexes and deferrable constraints.
- Read the [ERD](database-v2/ERD.md), [column and enum dictionary](database-v2/data-dictionary.md), [foreign-key matrix](database-v2/relationship-matrix.md) and [deletion policies](database-v2/deletion-policies.md) for the normalized contract. Use the [legacy mapping](database-v2/legacy-mapping.md) only to locate consumers that need porting.

## Domain boundaries

| Domain | V2 contract |
| --- | --- |
| Accounts | Firebase proves identity and `users.id` preserves the UID. PostgreSQL stores user status, unique E.164 phones, optional bcrypt hashes and `default_transport_mode`. Notification and location privacy settings initialize without routing or WhatsApp consent. |
| Catalog and geography | An area belongs to a governorate, which belongs to a country. A place has one area and primary category, optional brand through a valid market, and a generated spatial point derived from latitude and longitude. PostGIS enforces spatial rules. `discoverable_places` applies publication, eligibility and suppression rules. `place_sources` owns provider identity and `place_import_candidates` holds unresolved observations. |
| Media and reviews | Entity asset keys resolve through `media_assets`. Place images have identity, rights, availability and publication controls. Review summaries and Bayesian ranking derive from eligible first-party reviews. External ratings retain independent provenance. |
| Membership and outings | `groups.owner_id` references a group member through a deferred constraint. `outing_participants` owns outing participation. Attendance and arrival use separate rows. Composite foreign keys scope ballot options and winners to the correct outing and round. Chat is outing-scoped and uses client message IDs and tombstones. |
| Meetup and delivery | Meetup preferences use governorate, category and budget joins. Consent and input versions govern calculation and recommendation visibility. Discovery results are capped at 50 positions per search. The outbox uses scoped idempotency, leases and checked delivery state. Departure reminders are invalidated when their inputs change. |
| Synchronization | A catalog generation and commit-ordered revisions drive cursor invalidation. Flutter must treat a changed generation as a server-derived cache rebuild. |

## Migration and application cutover

Create future forward migrations after the V2 baseline. Rehearse the exact SQL and recovery on an isolated PostgreSQL/PostGIS database, then verify the target and deployed catalog. Keep application startup separate from schema changes. Follow the [production runbook](development/PRODUCTION_DEPLOYMENT.md) and [database verification procedure](database-v2/verification-report.md).

The baseline and its SQL protections are deployed. The application port includes forward migrations for private chat erasure, catalog updates, notification settings, invitation decision time and voting eligibility. Apply those migrations only to the verified cutover target after rehearsal and release approval. The [application cutover](database-v2/application-impact-report.md) records backend verification and the remaining release gates.
