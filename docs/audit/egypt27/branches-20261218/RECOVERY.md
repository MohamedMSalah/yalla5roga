# Branch migration recovery

## Before deployment

1. Verify project `rough-mountain-69896781`, main branch `br-fragrant-heart-avfm4h2t`, database `yalla5roga_database_v2`, schema `public`, direct TLS and the configured migration role. Record Prisma status and pending migration checksums. Confirm that the intended branch migration is the only pending migration.
2. Take a complete custom-format `pg_dump` over the direct connection. Encrypt with Windows CurrentUser DPAPI under the operator's account. Verify the encrypted SHA-256, decrypt in memory, round-trip compare bytes and run `pg_restore --exit-on-error` through the archive. Keep the encrypted artifact outside source control and retain access to the decrypting Windows profile. [Neon PostgreSQL backup and restore](https://neon.com/faqs)
3. Restore the catalogue subset and DDL into disposable PostgreSQL/PostGIS. Rehearse the exact Prisma migration and raw SQL replay. Preserve both place and relationship fingerprints. Run [the compatibility probe](rehearse.sql) there. Check protected table fingerprints on main immediately before and after deploying.
4. Keep the reviewed catalogue batch separate from the schema migration. Check the expected location IDs, names, addresses, areas, near duplicates, current brand identities and evidence. On the restored copy, execute the batch twice and compare branch IDs and catalogue revision after the first and second transactions.

## Migration failure

The migration runs in a transaction and has a bounded lock wait. A statement failure rolls back the table, backfill, functions and triggers. Verify the production counts, catalogue revision, compatibility column and migration history before retrying. If Prisma recorded a failed migration, resolve it as rolled back after confirming that the SQL transaction did roll back. Keep applied migration bytes immutable.

## Regression after a successful migration

The deployed API can continue to read and write `places.brand_id` through the bridge. A new application release can be rolled back independently while the bridge remains installed.

If recovery requires a database change, pause catalogue writers. Confirm the legacy projection matches `branches` for every place and archive both representations plus the current revision. Rehearse a forward corrective migration on the archived catalogue. Preserve the committed place IDs, branch membership IDs and revision history. Resume writers only after compatibility and incremental sync pass. Restore an encrypted archive only into an isolated database, then use row comparison to recover affected catalogue assignments.

For a faulty reviewed assignment, compare the recorded batch IDs and evidence with the current membership and its update timestamp under a place row lock. Restore only the affected assignment through `v2_set_place_branch`. That produces a normal incremental revision. Preserve the place, prior history and other applications' references. Review the affected brand's evidence and verification status separately before any correction. Re-query missing links and duplicates after the correction.
