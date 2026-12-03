# Application impact of Database V2

The backend in this checkout uses Database V2 and has recorded verification on disposable PostgreSQL/PostGIS. The historical findings below describe the initial port. Use the [database architecture](../DATABASE_ARCHITECTURE.md) for the current data model and the [production runbook](../development/PRODUCTION_DEPLOYMENT.md) for release procedures.

## Current cutover status

| Surface | Status |
| --- | --- |
| Backend | The current server checks for the V2 baseline and required forward migrations. Public catalog reads, curator ingestion and the catalog changes endpoint use V2. Separate hosted acceptance is pending. |
| Flutter catalog | The repository watches the catalog version and Socket.IO invalidation and refreshes viewport coverage and caches. The remote data source exposes the changes feed, but the repository has no call site for incremental replay or the server's `reset_required` response. |
| Flutter Smart Meetup | Current Flutter reads the governorate compatibility fields and the legacy expansion payload. Adopt the canonical filter IDs and contour response, then verify upgrade, recommendation, and routing flows on devices. [Client handoff](../development/SMART_MEETUP_SEARCH.md#flutter-handoff) |
| Hosted environment | Verify the migration status of the intended target, the restricted runtime role, and the connected Firebase, R2, FCM, WhatsApp and Valhalla services as applicable before a release. The isolated verification used local substitutes. |

## Historical dependencies before the port

| Surface reviewed | Observed dependency | Work for the compatibility release |
| --- | --- | --- |
| REST and Socket.IO authentication | `backend/src/middleware/auth.middleware.ts` and `backend/src/realtime/socket-auth.ts` share Firebase session verification. Login and `repositories/auth/password-recovery.repository.ts` use the stable UID and existing password hash. | Preserve OTP proof, hash verification and Firebase audience validation. Gate protected REST and socket rooms on V2 account status. Update new-profile initialization, notification preferences and profile-media lookup. |
| Catalog, discovery and map data | `backend/src/datasources/places/catalog.datasource.ts` uses raw SQL and legacy brand includes. `catalog-changes.datasource.ts` supplies cursors. `services/places/bulk-sync.ts` owns legacy imports. | Read public places and their area, governorate, category pin, brand market and approved media. Use a generation and committed revision for catalog cursors. Migrate import identities, reviewed staging, suppressions, provider licensing and manual corrections. |
| Ratings and reviews | `repositories/places/place-review.repository.ts` queries legacy status and deletes blocks by surrogate ID. `place-rating-statistics.repository.ts` projects an average from counts. | Use composite block keys, V2 moderation and transactional statistics. Keep ratings from external providers separate. |
| Groups and access | `datasources/groups/group.datasource.ts` and `repositories/groups/group.repository.ts` manage membership and roles. | Atomically create or transfer the one owner and membership, preserve explicit invitation acceptance and verify phone ownership. Rebuild room memberships against accepted participants. |
| Outings, voting, arrivals and drafts | `datasources/outings/outing.datasource.ts` reads `outing_guests`, legacy image fields, a current round and draft payloads. `services/outings/vote-resolution.ts` implements resolution. | Write normalized guest and place lists, scoped ballots, participant rows and snapshots. Exercise fixed-place, multi-option, ties, retry, RSVP and GPS check-in independently. |
| Smart Meetup, location and routing | `repositories/meetups/meetup-preferences.repository.ts`, the meetup validators and `datasources/users/saved-location.datasource.ts` use region selections, saved starts and prior calculation shapes. | Use governorate and budget links, one scoped override, participant consent versions, normalized candidates and per-participant estimates. Pass input versions and expire stale search pages and routes. |
| Notifications, account deletion and retention | `jobs/notification-worker.job.ts` executes reminders before processing outbox batches. `datasources/notifications/notification-event.datasource.ts`, `repositories/notifications/departure-reminder.repository.ts` and `datasources/users/account-deletion.datasource.ts` own writes. | Port leasing, retry, idempotency, verified contact consent and deletion journals. Schedule V2 expiry and abandoned-lease routines from a compatible worker. Keep channel dispatch and remote deletions disabled on this isolated database. |
| Chat | `repositories/chat/chat.repository.ts` handles outing-scoped messages. Socket.IO verifies Firebase tokens and periodically rechecks connected users. | Preserve sender-scoped idempotency and message tombstones. Verify roster access for history, sends, reads, reconnect and room membership. Chat currently supports text. |
| Transport contracts | `controllers/places/catalog.controller.ts`, `controllers/outings/outing.controller.ts`, `types/meetups/meetup-preferences.ts`, `validators/meetups/meetup-preferences.validator.ts` and `config/*-openapi.ts` expose the current API. | Coordinate DTO and OpenAPI changes with the mobile release. A Prisma relation name is not a versioned API field. Exercise served routes and authenticated contract tests before directing traffic to V2. |
| Flutter serialization, providers and repositories | `features/smart_meetup/data/models/meetup_preferences_model.dart` serializes `cityIds`. The discovery, session, recommendation and calculation models consume existing payloads. `features/discover/presentation/providers/place_catalog_provider.dart` and `features/outings/domain/entities/place.dart` own catalog state and venue projections. | Port geography IDs, place and brand presentation, media, price availability, consent, travel estimates and pagination. Review optimistic actions and selected branches after invalidation. |
| Flutter SQLite and queued writes | `features/discover/data/datasources/places_local_store.dart` creates catalog, checkpoint, coverage, private places and previous-fix tables. `core/cache/offline_snapshots.dart` and `features/chat/data/datasources/chat_send_queue.dart` hold account-scoped client data. | Compare catalog generation before incremental sync. Rebuild server-derived rows and cursors while preserving device-only pins and map tiles. Reauthorize pending chat operations, check the account on replay and handle deleted outing IDs. |

Paths in the last two rows are relative to `flutter/lib`. Other abbreviated backend paths are relative to `backend/src`. This was a source audit. Application compilation, endpoint operation against V2 and device acceptance belong to the synchronization release.


## Original implementation and acceptance plan

| Phase | Required work | Evidence before advancing |
| --- | --- | --- |
| 1. Backend foundations | Generate Prisma Client from V2. Port fixtures, repositories and raw SQL. Enforce V2 account status in Firebase-backed REST and Socket.IO middleware. Define least-privilege grants for the runtime role. | Build, migration replay, runtime grants, authentication, recovery and deletion verified on disposable PostgreSQL/PostGIS. |
| 2. Backend domain compatibility | Port memberships, snapshots, ballots, catalog and media joins, meetup consent and input versions, outbox leases, chat authorization and reminders. Update DTOs, OpenAPI and Socket.IO invalidations. | Isolated HTTP, Swagger, Socket.IO and database suites passed. Hosted provider and staging checks remain before deployment. |
| 3. Flutter compatibility | Port repositories, DTOs and providers to the agreed contract. Reconcile geography IDs and meetup result versions. Rebuild server-derived SQLite catalog caches on generation changes, preserve device-only content and revalidate queued chat sends. | Run analyzer and focused tests. Verify authenticated, offline and account-switching flows in English and Arabic on supported devices. Test upgrades with a populated legacy catalog cache. |
| 4. Cutover | Verify target, migration status and recovery. Configure the compatible API and workers for V2 and distribute the compatible client. | Check health, realtime, worker and device behavior in staging. Run production smoke checks before reopening access. See the [production runbook](../development/PRODUCTION_DEPLOYMENT.md). |

## Historical initial read-only rehearsal

The first pass generated Prisma Client against V2 and restored Express and Swagger import with API-owned notification and meetup enum values. Those enum changes keep the existing Swagger values available while the corresponding domain code is ported.

| Surface | Source changes and verification |
| --- | --- |
| Accounts | Profile images and group covers resolve through V2 media assets. The shared session gate and missing-profile, directory and password recovery reads were exercised through Prisma with no users in the local target. Firebase-backed success and the authenticated account lifecycle still require fixtures. |
| Groups and invitations | Group creation writes the owner and membership in one transaction. Reads derive roles from `groups.owner_id`; owner-only writes recheck ownership under a group row lock. The invitation inbox maps the V2 invitee and media references. Phone claims link live rows while acceptance remains explicit. Verified unauthenticated denial and empty membership and roster queries. Group writes and realtime join/revocation still require fixtures. |
| Public catalog | List, place detail, nearby, GeoJSON, recommendations, brand and branch reads use `discoverable_places` and V2 geography, source, budget and approved media. Version reports the current catalog generation and committed revision. Verified populated public reads, page cursors and published images through the served API. The incremental `/api/places/changes` feed, curator ingestion and writes still need porting. |

At that point, legacy consumers blocked the backend build. The V2 Client typecheck went from 681 errors to 633, with no diagnostics in the changed application modules. Remaining port work at that point included account deletion and settings, media, reviews and saved places, outings and voting, chat, Smart Meetup, and workers.

The isolated loopback target used read-only transactions, the reviewed V2 baseline and 8,028 discoverable venues. Prisma migration status was current and the database-to-schema diff was empty. The Express app served the checks without jobs or external delivery. All 117 focused tests passed with the test database disconnected. Authenticated mutation fixtures and least-privilege runtime grants were still open during this rehearsal.

## Completed backend port on disposable PostgreSQL

The follow-up ports the backend and its runtime checks to V2. The first-pass limits above describe the earlier read-only verification. The application starts only after it finds the V2 baseline and all required forward migrations. The [runtime role grants](../../database/v2-runtime-grants.sql) keep database ownership, catalog generation reset and reference taxonomies with the operator.

| Surface | Implemented V2 path |
| --- | --- |
| Accounts and invitations | The active-account gate protects REST and Socket.IO. Firebase still supplies identity, with password grants and phone binding in V2 repositories. Invitation acceptance writes membership at the actual decision time. Account erasure transfers eligible group ownership, cancels active outings, scrubs archived chat and records isolated Firebase and object-cleanup steps in V2 journals. |
| Groups, outings and chat | Outing access, ballots, arrivals, attendance and chat all use the V2 accepted participant roster. Group admission enrolls users in ongoing outings. Ballots are scoped to the outing, round and option. Revocation before the deadline removes open ballots and closed history remains stable. Chat mutations, receipts and replay use the composite sender and outing identity. |
| Catalog and media | Public reads use the V2 eligibility view and approved assets. Curator changes resolve verified geography before publishing. Ingestion uses normalized source identities and candidate staging. Catalog changes carry a generation-aware reset instruction. Place uploads are private until curator identity and provenance checks allow publication. |
| Smart Meetup and locations | Preferences persist governorate, budget and category links. The backend asks callers to restart a stale discovery when inputs or consent change. Catalog suggestions remain usable when travel estimates are unavailable. Routing results query only the caller's authorized travel rows. Session expiry clears private inputs through the V2 routine. Explicit cancellation removes the session's overrides. A standalone participant's optional free-text `approximate_area` is accepted for compatibility and returns null in V2. |
| Inbox, channels and reminders | User preferences and FCM renderer support live in normalized V2 rows. Outbox workers claim a lease, recheck recipient access, and fence completion by lease token. Phone-only invitations can be shared manually. Automatic WhatsApp delivery requires an active identified recipient and persisted consent. Departure reminders revalidate current inputs before creation and dispatch. |

Six forward migrations repair chat erasure, catalog trigger writes, independent notification controls, invitation timestamps and ballot cutoff eligibility, and provision the manual catalog source. The reviewed baseline is unchanged. A compatible Flutter release and production cutover are separate phases. Hosted Firebase, R2, FCM, WhatsApp and Valhalla acceptance require approved staging credentials and environments.

## Isolated backend verification on 2026-12-03

| Check | Result |
| --- | --- |
| Build | Prisma Client generated and the strict TypeScript compilation completed with zero diagnostics. |
| Database | All seven migrations were current on local PostgreSQL 18.7 with PostGIS. Prisma reported no schema drift. V2 integrity scenarios rolled back successfully. The restricted runtime role passed startup, reference locking, group and venue writes, and worker routine checks. |
| Swagger | Express and OpenAPI matched across 192 operations. Operation IDs were unique and local references resolved. Authenticated integration tests used the served schema and exercised allowed and denied routes. |
| Backend tests | 444 passed in the combined suite. Its single catalog test runs only on the separate catalog database and passed there, for 445 passed and zero failures across the two runs. Authentication, object storage, delivery and routing provider checks used synthetic or local substitutes. |
| Cleanup | The disposable databases were dropped and the temporary PostgreSQL cluster was stopped and removed. |
