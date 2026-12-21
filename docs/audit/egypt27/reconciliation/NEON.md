# Neon consolidation · 2026-12-18

The configured Yalla 5roga project has ten branches with one application database per branch. The default main is authoritative. The separate project was excluded. The restored national research fixture is not a Neon branch and was not imported.

## Read-only comparison before migration

| Branch | Tables | FK constraints | Applied migrations | Row versions | Older versions | Superseded policy | Branch-only |
|---|---:|---:|---:|---:|---:|---:|---:|
| preview/codex/smart-meetup-and-departure-reminders | 96 | 164 | 1 | 67850 | 3 | 1 | 0 |
| location-settings-rehearsal-20261210 | 99 | 170 | 15 | 67921 | 4 | 0 | 0 |
| pre-notification-inbox-sync-20261211 | 99 | 170 | 15 | 67921 | 3 | 0 | 0 |
| pre-location-settings-migrations-20261210 | 98 | 168 | 13 | 67919 | 4 | 0 | 0 |
| saved-locations-migration-rehearsal-20261205 | 97 | 166 | 11 | 67876 | 2 | 0 | 0 |
| saved-locations-pre-migration-20261205 | 97 | 166 | 11 | 67876 | 2 | 0 | 0 |
| pre-place-review-images-20261205 | 97 | 166 | 12 | 67880 | 3 | 0 | 0 |
| discover-release-restore-rehearsal-20261204 | 96 | 164 | 8 | 67870 | 3 | 0 | 0 |
| pre-catalog-detail-migration-20261204 | 96 | 164 | 9 | 67872 | 4 | 0 | 0 |

All 875 non-main public table instances had primary keys and corresponding main tables. No older branch had additional application columns. Neon schema comparisons covered each branch against main. Matching migration names and checksums formed subsets of the 26 completed main migrations. No failed migration or unvalidated public foreign key was found. All branches had the same 8,028 place rows and source links. All area, country, governorate and brand tables matched. The early preview lacked six categories now present in main.

The dry run compared ordered hashes of primary keys and JSON row values for every table, then individual hashed keys and values for differences on shared columns. It checked the ordered change-feed prefix and compared migration identities by name and checksum. Newer main-only columns were projected out for comparisons. It classified differences by update time and checked the policy delta against 20261203010000_catalog_outdoor_and_learning_categories. The only policy difference is the six allowed categories added by that migration. Comparisons were separate read snapshots. Hash agreement is evidence of equality, without transferring private records. The same logical row may appear in many snapshots. Counts include database reference and history tables.

Of 610,985 non-main row versions, 610,956 matched under those comparisons, 28 were older (five differed only in update metadata) and one policy was superseded. Zero branch-only keys, zero newer versions and zero unresolved branch conflicts. No records were inserted, overwritten, physically deduplicated or deleted. All 610,956 equivalent versions were skipped, and 29 stale or superseded versions were excluded. No unique candidate required test-data or eligibility screening. This does not independently validate the real-world quality of every existing production record.

## Backup and rollback

The private dry-run report is backend/.places-data/egypt27/audit/neon-private/dry-run.json. SHA-256 A4081083E9EB9B654023A51B754ED9343F7169EAB5EA1E80693F55FAFB55B189.

Before migration, pg_dump connected directly to the configured main with verify-full. The logical archive was protected in memory with Windows DPAPI CurrentUser. It is at backend/.places-data/egypt27/audit/neon-private/main-20261218-preconsolidation.dump.dpapi. SHA-256 8FB24EAD727CB840144A9934D55E6E84B4199D05E63B59637FDBB5CF31D98273, 8,838,438 bytes. Verified by decrypting from disk, comparing plaintext bytes in memory and streaming the complete archive through pg_restore --exit-on-error --file=NUL. Production data was not restored into a second server. The separate national research restore was tested independently.

Keep this Windows user profile and DPAPI keys available. To recover, verify the encrypted checksum under that profile, use System.Security.Cryptography.ProtectedData.Unprotect with CurrentUser and no optional entropy, and pipe the byte buffer directly to pg_restore standard input via BaseStream into a new private recovery database. Use a compatible PostGIS server, --no-owner, --no-privileges and --exit-on-error. Validate counts, constraints, application history and migrations there before any selective recovery. Roles, provider configuration and grants are outside this logical dump. Never replace main with an older branch. For application rollback the new nullable columns can stay in place. Any destructive schema rollback needs a separate reviewed forward migration and preservation of translations.

## Result

Applied only 20261218000000_place_translations. All 27 production Prisma checksums match repository files. The new trigger and function exist. No invalid indexes, unvalidated foreign keys, invalid place geometries or missing area, governorate, category or assigned brand references were found. The post-migration comparison across all 107 original public tables, excluding the two new columns, found differences only in Prisma migration history. Production retained 8,028 canonical and visible places, 52 areas and 21 brands. The migration did not backfill data.

Local Express on a single read-only Prisma connection to production passed Arabic and English nationwide search, nearby, delta, viewport, place detail and Swagger checks. No production service deployment occurred. The configured production and shared device database URLs both resolve to main. Neither needed editing. No tracked active configuration referencing the other branch or compute identifiers was found, and Neon reported zero deployed functions on all ten branches. External hosting dashboards and independently configured clients remain unverified.

Three authorized 0.25 CU inspection computes were created and removed. The seven original computes were preserved. The final Neon inventory confirms all ten original branches still exist. The branch limit remains occupied until later deletion approval.
