# Database V2 deployment and verification

## Release procedure

1. Verify the Neon project, branch, database, owner, schema and writer isolation. Export and verify all existing accounts and take the recoverable rollback archive described in the [account preservation report](user-preservation-report.md).
2. For the dedicated empty V2 database, run the guarded `database/01_reset_database.sql` and `database/02_create_database.sql` with `psql`. The latter accepts `expected_database`, `expected_role`, `expected_project` and `expected_branch` as psql variables and verifies the empty target. It delegates schema creation to Prisma.
3. Run Prisma 6.19.1 `migrate deploy` using `backend/prisma/schema.prisma` and a verified direct connection to V2. Use the supplied destination-checked deployment utility on the configured Neon setup. The baseline creates PostgreSQL objects in one transaction. The active project has one migration.
4. Apply `database/03_seed_reference_data.sql` using UTF-8. Restore only verified account rows through `database/accounts.ps1`.
5. Prepare the catalog SQL via `python database/prepare_catalog.py --geography PATH --observations PATH --output FILE` with Shapely 2 and the four checksum-pinned extracts plus the checksum-pinned Wikidata response. Use the two manifests in the observations folder. Keep generated bulk SQL in ignored local storage. This release used catalog SQL with SHA-256 `f1ab5b39e4bf7463c48f6ab11dac7f8af0e488ed07f721f6dacaf02095762fb5`. Run the generated file using verified psql target parameters as in step 2. A completed import with the two matching receipts can be replayed safely.
6. Run `database/04_validate_database.sql`, Prisma migration status, and Prisma schema diff. Run `database/test_integrity.sql` only on the isolated loopback database.

## Evidence

| Check | Result |
| --- | --- |
| Prisma 6.19.1 validation and client generation | Passed against the V2 datamodel. |
| Clean install and migration history | Passed on local PostgreSQL 18.7 with PostGIS 3.7.0. Prisma reports one completed migration. |
| Actual database to Prisma schema diff | Empty on the final local baseline. PostgreSQL owns triggers, deferrable and partial constraints, generated columns and views. |
| Rollback SQL scenarios | Passed for spatial containment, markets, owner membership, invitations, voting and ties, chat, images, opening hours, routing and consent, access scopes, discovery and catalog revisions. |
| Local catalog import and replay | 8,028 discoverable venues and source identities, 33,455 staged observations and 382 suppressions. The replay recognized both receipts and skipped writes. |
| Real catalog query plans | Area plus category used the composite bitmap index. A selective Cairo viewport used the spatial GiST bitmap index and returned 50 rows in 1.073 ms on the local rehearsal. A broad viewport used a sequential scan and completed in 0.127 ms. The empty outbox query completed in 0.053 ms. |
| Neon rollout | Deployed to the owner-only `yalla5roga_database_v2.public` on project `rough-mountain-69896781`, branch `br-fragrant-heart-avfm4h2t`. PostgreSQL 18.7 / PostGIS 3.6.4. The migration history contains one successful baseline with SHA-256 `b28d470d8537276f6f4baae29b80a86494e958fbc4a04633363dd26b17dd0869`. |
| Neon SQL integrity and readback | Passed. The target contains 94 application tables, two restored accounts, 8,028 discoverable venues, 8,028 source identities, 33,455 staged candidates and two published photos. Spot checks returned zero groups, outings, messages, device tokens, recoveries, meetups, notifications, reviews, bookmarks and saved locations. |
| Neon catalog comparison | Matched the final local rehearsal across all 940 column definitions, 1,056 constraints, 186 indexes, 173 triggers, 288 enum members, 51 routine definitions and ACLs, and four views. The comparison excluded PostGIS-owned system objects. |
| Neon Prisma status and diff | Passed through a temporary certificate-verified Neon TLS route after the direct native connection timed out. Prisma reported one completed migration, an up-to-date schema and an empty diff. |

## Catalog results from the release candidate

| Governorate | Verified areas | Discoverable venues |
| --- | ---: | ---: |
| Alexandria | 13 | 1,355 |
| Cairo | 31 | 5,201 |
| Giza | 8 | 1,472 |
| Total | 52 | 8,028 |

The two sources supplied 11,715 OpenStreetMap observations and 185,936 Overture observations. V2 published 1,981 OpenStreetMap and 6,047 Overture source identities, linked 21 corroborated Wikidata brands and imported 245 explicit 24-hour opening days for 35 venues. There were two licensed branch images with verified venue identity and working original URLs. The import produced zero verified prices or external ratings. The run receipts are partial to reflect the withheld coverage.

| Held source observations | Count |
| --- | ---: |
| Unresolved area | 3,021 |
| Same name in close proximity | 650 |
| Primary prohibited source classification | 382 |
| Conflicting physical branch evidence | 12 |
| Mixed or ambiguous venue | 6 |
| Closed or unverified access | 7 |
| Unclassified source | 10,213 |
| Low source confidence | 18,938 |
| Same normalized name and address | 110 |
| Coincident coordinates | 116 |

Fifteen reviewed source areas were deferred. Seven failed strict parent containment and eight lacked a resolved standalone geometry or verified display name. The Alexandria branch images use CC BY 4.0 with Marsupium attribution and independent originals. [Raml Station photo](https://commons.wikimedia.org/wiki/File:Mostafa_Gad_restaurant_branch_at_Al_Iskandar_Al_Akbar_Street,_Raml_Station,_Alexandria.jpg) · [Ahmed Oraby Square photo](https://commons.wikimedia.org/wiki/File:Mostafa_Gad_restaurant_branch_at_Ahmed_Oraby_Square,_Alexandria_02.jpg)

## Legacy database retirement

The user approved an intentional outage after the verified V2 deployment. The configured device health endpoint was unreachable and local. The production profile had no public API origin. The local process, service and scheduled-task checks found no application writers. The branch inventory identified two app-owned legacy databases. The empty, unreferenced `prisma_shadow_yalla` had zero sessions. It was fenced and deleted, and PostgreSQL confirmed its absence.

The `neondb` retirement started in default read-only mode. The two accounts matched the verified V2 restore after the fence. A full restore of the encrypted archive matched all 212,243 rows in the 76 legacy tables, including duplicate counts. The archive's schema SQL matched a fresh source schema dump byte for byte. Two idle sessions left by failed backup transfers were closed and the connection fence reached zero sessions, prepared transactions and replication slots. The retirement then deleted `neondb` and confirmed its absence.

The final branch inventory contained `yalla5roga_database_v2` and the Neon-managed `postgres`, `template0` and `template1` databases. A fresh connection verified the single baseline, two restored accounts and 8,028 discoverable places after both legacy databases were gone. The existing app requires the separate compatibility release before it can resume. See the [account preservation report](user-preservation-report.md) for the encrypted recovery artifacts.

## Decisions and limits

- The designated destination is an isolated database on the verified Neon branch. It started with an empty public schema and had no configured application writers. The legacy application profiles still use the source database.
- The V2 schema has 94 application tables. Current chat is text-only, so the conditional attachment table is omitted. The seven existing transport enum values retain their current encodings. PostGIS geometry is stored in PostgreSQL and exposed to Prisma as `Unsupported`.
- The catalog retains source data and accepted or suppressed identities. Nearby same-name or co-located candidates and address collisions go to review. This avoids automatic same-brand branch merging. The initial importer uses a country-exclusive transaction and accepts a single pinned release pair. Refresh, curation and worker scheduling are future integration work.
- The selected catalog uses source polygons for the three target governorates. Disputed polygons and ambiguous same-name or parent/component areas were deferred. The optional Egypt polygon is empty. The published venues must pass the available area and governorate boundaries.
- Source venues without clear admission, geography or licensing evidence stay in staging. Incompatible venue categories were filtered from the broad provider inputs. Coverage beyond the verified polygons, complex opening schedules, other images and approved third-party ratings remain open. Prices require explicit EGP source amounts. Unknown values remain unset.
- Current client compatibility, live authorization enforcement and dispatch by a V2 application service belong to the separate application integration release. Database triggers cover integrity and consent states within the database, while Firebase identity validation and authenticated user roles need the application layer.

The provider inputs and terms used for catalog reconstruction are described in [Geofabrik Egypt](https://download.geofabrik.de/africa/egypt/), [Overture Places](https://docs.overturemaps.org/guides/places/), [geoBoundaries Egypt ADM2](https://www.geoboundaries.org/api/current/gbOpen/EGY/ADM2/), and [the Cairo governorate portal](https://cairo.gov.eg/ar/governorate-entities/neighborhoods/).
