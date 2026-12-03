# Account preservation · 2 December 2026

| Verified item | Result |
|---|---|
| Neon project and branch | `rough-mountain-69896781` / `br-fragrant-heart-avfm4h2t` |
| Read-only export source | `neondb.public`, role `neondb_owner`, PostgreSQL 18.7 |
| V2 restore target | `yalla5roga_database_v2.public`, same project, branch and role |
| Isolation at creation | Created from `template0` with connections disabled. Removed all PUBLIC database privileges before enabling connections. Verified zero initial public relations, zero PUBLIC CONNECT grants, zero other sessions. |
| Accounts in source / encrypted export / committed restore | **2 / 2 / 2** |
| Pending account deletions / media deletion obligations | 0 / 0 at export and at source recheck |
| Firebase UID and verified-phone agreement | 2 matches; 0 disabled; read-only Admin SDK lookup |
| Profiles requiring image reconnection | 0 |
| Passwords, phones and timestamps | All existing bcrypt hashes, UIDs, names, E.164 phones, original UTC timestamps including microseconds and compatible transport values passed full-row equality against the mapped source inside the restore transaction. |
| Consent and private state | Both restored accounts have fresh notification and location-privacy rows. WhatsApp and routing consent are false with no consent timestamp or policy version. Departure reminders default off. Zero old FCM tokens or recovery requests. |

## Preservation and recovery

The Windows-user-only recovery folder is `%LOCALAPPDATA%\Yalla5roga\private-releases\database-v2\dbv2-20261202-account-snapshot`. It holds an AES-256-GCM encrypted full account export, an encrypted PostgreSQL custom-format rollback archive, and a DPAPI-wrapped key. The release folder has an explicit owner-only ACL. Account payloads and dump contents remain outside the checkout.

The export and `pg_dump` used a shared repeatable-read snapshot. The recovery checks decrypted both artifacts, compared the account export to an independent source transaction, checked the dump's authenticated digest and TOC, and decompressed every archived data block through PostgreSQL 18.7 `pg_restore`. A full transactional restore to a temporary, password-authenticated PostgreSQL 18.7 cluster recovered 76 old tables, 49 applied migrations and 11,617 legacy places. Both complete restored account records matched the encrypted export exactly. The test cluster was stopped and removed. The current release contains the full old database exclusively for rollback. Retain the encrypted archive until the owner agrees a post-cutover expiry.

After the source entered read-only maintenance, a second account export completed at 20:33:53 UTC in the separate `dbv2-20261202-retirement` vault. Two attempts to transfer another full dump were interrupted. The complete recovery release is **`dbv2-20261202-account-snapshot`**. To verify its freshness, a private restore was compared against the fenced source. All **212,243 rows across all 76 tables** matched, including duplicates. A newly captured schema-only archive produced exactly the same **259,390 bytes of PostgreSQL schema SQL**, including owners and grants, as the original full archive. The fresh schema archive and the authenticated retirement receipt are stored with the complete release. A final pre-retirement account comparison independently verified both accounts, Firebase status, authentication hashes and consent defaults against V2.

After the authorized deletion of `neondb` and the empty `prisma_shadow_yalla` database, `RestoreRetired` ran against V2. It confirmed the source database was absent, verified the retirement receipt and rollback archive, repeated the read-only Firebase lookup, and compared both existing V2 accounts and defaults in a transaction. Both matched. The retry inserted zero rows. The application profiles still point to the retired database and require the separate application-compatibility and deployment work.

## Mapping and execution

1. Run `database/accounts.ps1 -Action Export -Release <new-release> -PostgresBin <PostgreSQL-bin-directory>` under the preserving Windows account. This rejects reuse of the same release folder. `ResumeExport` recovers a run that already wrote its authenticated archives.
2. Run `-Action Verify` with the same arguments to recheck account rows, Firebase state and archive recovery. `-Action TestRollback` loads the private rollback archive into a temporary loopback-only cluster in the vault, checks its source users and removes that cluster.
3. Apply the rehearsed V2 baseline, seed reference data, then run `-Action Restore`. The utility checks Neon project, branch, role, database and schema, verifies a single successful baseline, and inserts accounts under a serializable transaction. The new data can also be reverified by repeating Restore before enabling writers. Existing nonmatching rows cause a rollback.
4. Before an authorized retirement, `-Action CompareFenced` restores the rollback archive privately and compares all source records and PostgreSQL definitions under the source database's read-only maintenance fence. `-Action VerifyRetirement` rechecks that fence, Firebase and V2 account equality and authenticates the verified release with a retirement receipt.
5. After source retirement, `-Action RestoreRetired` requires the authenticated receipt and checks `pg_database` on the verified destination for the absence of the original database. It verifies the encrypted archives, Firebase and destination rows under the same conditions as Restore. An unreachable source alone cannot activate this path.

The legacy `users` table had nine columns. `id`, `name`, `phone`, `password_hash`, `created_at` and `updated_at` retain their original values. `default_transportation_mode` maps to `default_transport_mode`. The old `image_url` and `notification_preferences` remain solely in the private recovery export. V2 initializes `profile_media_id` and `default_country_id` to NULL and `preferred_language` to the schema default, English. Verified Firebase enabled/disabled state supplies the new account status. Unknown columns, noncanonical phones, malformed hashes, pending deletions or conflicting Firebase mappings stop restoration for review.

The legacy-object inventory used for a separately provisioned clone reset appears in `database/01_reset_database.sql`. This installation used a newly created empty database. Firebase queries read only user identity and disabled state. The database restore does not invoke R2 or Valhalla.
