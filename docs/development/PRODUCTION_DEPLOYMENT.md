# Staging and public backend deployment

> **Updated Production Architecture (25 December 2026):** Production runs on Oracle Cloud Frankfurt Ubuntu 24.04 (`linux/amd64`, with `linux/arm64` also supported) using **self-hosted PostgreSQL `18.7` + PostGIS `3.6.4`** (internal-only Docker network), **Valhalla `3.9.3`**, Blue-Green slots (`backend-blue` / `backend-green`) managed by `deploy/vps/control`, and encrypted daily backups to Cloudflare R2 (`age` + `scripts/ops/r2-backup.mjs`). **Neon is retired as a production dependency.** See:
> - [VPS_DEPLOYMENT.md](../../VPS_DEPLOYMENT.md)
> - [DATABASE_MIGRATION_RUNBOOK.md](../audit/DATABASE_MIGRATION_RUNBOOK.md)
> - [BACKUP_RESTORE_VERIFICATION.md](../audit/BACKUP_RESTORE_VERIFICATION.md)
> - [DEPLOYMENT_MODERNIZATION_REPORT.md](../audit/DEPLOYMENT_MODERNIZATION_REPORT.md)
> - [BLUE_GREEN_REHEARSAL_REPORT.md](../audit/BLUE_GREEN_REHEARSAL_REPORT.md)
> - [RELEASE_READINESS_REPORT.md](../audit/RELEASE_READINESS_REPORT.md)

Before promotion complete the [security release gates and rollback rehearsal](../audit/SECURITY_HARDENING_2026_12.md#required-external-configuration). The local RLS fixture is excluded from production deployment. Use the protected symbol archive for Android and the signed iOS wrapper on macOS.

Use a long-lived Linux service or container with one Node process. The current Socket.IO adapter, replay window, rate limits and job orchestration are process-local. Select a host that supports WebSocket upgrades and HTTP long polling on the same listener. This runbook uses Node 24 and the pnpm version pinned in `backend/package.json`.

For Oracle Ubuntu (`linux/amd64` or `linux/arm64`), follow [the multi-arch runbook](../../VPS_DEPLOYMENT.md). Host Nginx handles TLS and WebSockets. Valhalla uses a private network and persistent read-only graph. During a backend Blue-Green update only one slot owns scheduled work via the shared `/etc/yalla5roga/selfhosted/worker.lock` inode. Apply the staging acceptance criteria below before opening production ingress.

## Configure and build

Before building a release candidate, verify its Git tree excludes database exports and local observability artifacts. Keep private backups in approved encrypted storage outside the checkout. If backup files have been pushed, contain access and remediate the Git history before promoting any affected release.

1. Use isolated V2 databases and separate test service credentials for development and staging. Follow the [environment reference](ENVIRONMENT_CONFIGURATION.md). Verify expected targets and native registration before deployment. Destructive rehearsals require a separately authorized disposable test target and must never use the shared live services.
2. Configure a dedicated Neon connection budget. The current Prisma client normalizes Neon pooler URLs to a direct connection and maintains a process-local pool. Set `connection_limit` and `pool_timeout` explicitly for your tier and instance count. Keep a separate migration role and credential. The place catalog listener also opens its own dedicated direct connection.
3. Configure `R2_BUCKET_NAME` as the private bucket with `r2.dev`, custom domains and anonymous gateways disabled. To serve public place imagery anonymously, configure `R2_PUBLIC_BUCKET_NAME` and `R2_PUBLIC_BASE_URL` on a separate public image bucket. Restrict the R2 service credential to these buckets and give that credential object access only. Audit existing keys, stored image URLs, bucket policies and CDN caches before rollout. Copy verified images to the public image bucket before switching any retained public image origin. Preserve referenced paths or update their catalog metadata. Purge any formerly cached private responses.
4. Configure the host's HTTPS ingress and redirect HTTP there. Restrict direct access to the Node listener. Configure `TRUST_PROXY` with the actual ingress IPs or CIDRs and have the ingress overwrite forwarded client identity headers. `CORS_ORIGINS` contains allowed HTTPS browser origins. Keep health and monitoring credentials separate from Firebase credentials.

```sh
cd backend
node --version
pnpm --version
pnpm install --frozen-lockfile
pnpm typecheck
pnpm build
pnpm exec prisma validate
pnpm audit --prod
```

Pin the same Node major and compatible Linux ABI for build and runtime. Install the release's dependencies for the target Linux distro and architecture so native bcrypt and Prisma binaries match it. Keep `backend/licenses` with the deployment. The API stores durable data in Neon and R2. Local files and optional Grafana/Prometheus volumes have separate retention needs.

## Database migration and application cutover

For the optional [PostgreSQL 18 container rehearsal](../../VPS_DEPLOYMENT.md#private-postgresql-rehearsal), use the dedicated overlay and snapshot procedure. Keep the Neon release environment unchanged. Do not run the standard slot controller against the overlay or permit writes before reconciliation and approval.

1. Review the isolated V2 backend and Flutter evidence, then complete the remaining device, signing and hosted gates against the release candidate. [Cutover report](../database-v2/application-impact-report.md) · [Flutter verification](../audit/FLUTTER_DATABASE_V2_VERIFICATION.md)
2. Verify the Neon project, branch, database `yalla5roga_database_v2`, schema, database role and direct TLS connection. Take a pre-deployment Neon snapshot and confirm it can be restored on an isolated branch. Rehearse the exact SQL on disposable PostgreSQL/PostGIS and keep PostgreSQL-only objects in reviewed migrations.
3. Inspect Prisma migration status and checksums. Apply approved pending migrations with Prisma `migrate deploy` using the verified direct connection and `backend/prisma/schema.prisma`. The initial V2 migration is already applied. Check status, drift and relevant DB invariants after deployment, following the [verification report](../database-v2/verification-report.md). Use the baseline-specific V2 helper for verifying that release. Future migration chains need a runner that supports their actual history.
4. Use a separate login for the application. Rehearse the [runtime grants](../../database/v2-runtime-grants.sql) against the approved target with `psql` variables `expected_database` and `runtime_role`. Run the script as the migration owner. The API checks the required migration history at startup.
5. Update the compatible release configuration as part of cutover and use distinct development and production targets. Start the compatible backend as one long-lived process after the schema and staging gates pass. Check `/health/ready`, ingress and Socket.IO. Enable notification and routing jobs after checking their V2 authorization, consent and lease behavior. Verify Android and other supported clients before reopening access.

Use a service manager that allows at least 25 seconds after SIGTERM. Keep protected metrics and dependency reports behind ingress authentication. Run Swagger acceptance tests on isolated staging.

### Discover catalog migration recovery

The compact catalog dependency migration is transactional and changes catalog feed functions and triggers. The exact SQL replayed on a restored Neon snapshot and through Prisma on loopback PostgreSQL/PostGIS. The restricted writer could append revisions through installed triggers while direct access to the private revision writer remained denied. Production verification matched counts and row fingerprints for every application table. [Database deployment receipt](../audit/DISCOVER_LOCAL_CATALOG_DATABASE_DEPLOYMENT.json)

1. If deployment fails, inspect Prisma history and compare PostgreSQL function and trigger definitions with the pre-deployment receipt before retrying. Verify that the failed transaction rolled back and resolve the failed migration record through the migration recovery procedure.
2. If behavior regresses after a successful deployment, keep the applied migration immutable. Rehearse a forward corrective migration to restore the affected trigger behavior. Preserve the catalog generation, committed revisions, and application rows.
3. If data recovery is necessary, restore the saved snapshot into a separate branch. Verify its lineage and reconcile any writes committed after the snapshot before restoring selected data. Keep the live branch in place and leave snapshot finalization disabled.

## Staging verification and Android release

### Backend and ingress sign-off

1. Capture the build revision, migration checksums and staging resource IDs. Start the compiled artifact on the private listener. Check that liveness returns 200, readiness stays 503 until startup completes, jobs show ready, and the monitoring endpoints require the monitoring token. Send SIGTERM with a connected socket and an active request. Confirm readiness leaves rotation, the socket closes, the catalog listener and scheduled workers stop, Prisma disconnects, and the service exits within 25 seconds. Start it again and verify readiness and job timestamps.
2. Run the two requests below against the staging HTTPS ingress. Expect a successful Engine.IO open packet for the staging browser origin and 403 for the untrusted origin. Verify the HTTP endpoint redirects to HTTPS and that the TLS certificate validates without disabling verification.

```sh
curl -i -H "Origin: $STAGING_WEB_ORIGIN" "$API_ORIGIN/socket.io/?EIO=4&transport=polling"
curl -i -H "Origin: https://untrusted.example.invalid" "$API_ORIGIN/socket.io/?EIO=4&transport=polling"
```

3. Use `socket.io-client` from the backend workspace with the staging origin, path `/socket.io`, and `auth: { token }`. Connect with `transports: ["websocket"]`, then with `["polling"]`. With separate staging owner, member and outsider identities, check that a missing token fails, the member receives a successful `group:join` and `outing:join` acknowledgment, and the outsider receives `FORBIDDEN`. Leave each room and verify delivery stops. Restart the single process and confirm a stale `data:reconcile` cursor requests a REST reset.
4. Confirm the ingress overwrites forwarded identity headers and that the Node listener is unreachable directly. From a controlled staging IP, exhaust the 300-request API bucket within one minute and check 429 plus `Retry-After`. Repeat with altered `X-Forwarded-For` values and confirm the bucket stays exhausted. Confirm a separate egress IP can still call the route. Use `GET /api/places/licenses` to isolate the shared limiter from credential-specific limits.

### Firebase, deletion and media sign-off

1. In the isolated Firebase project create disposable users A, B and an outsider. Mint custom sessions using the staging backend and verify Firebase `verifyIdToken(token, true)` with the Admin SDK. Open REST and Socket.IO sessions for A. Use Admin `revokeRefreshTokens(uid)` after the token's `auth_time` second. Once Firebase reports revocation, expect REST and a new socket to reject the old token. Allow up to 40 seconds for an established connection to close, including an already-running verification and the next check. Reauthenticate and verify the new socket can join allowed rooms. Repeat with `updateUser(uid, { disabled: true })` and verify refresh and reconnect denial. Re-enable A and sign in again for the deletion check. [Firebase session management](https://firebase.google.com/docs/auth/admin/manage-sessions)
2. Give A a group with B, an outing, both sent and received invitations, a chat message and a private image. Create another group for A with historical outings but no remaining member. From B attempt to delete A through `DELETE /api/users/{id}` and expect 403. From A call `DELETE /api/users/cuser` and expect 202 with `data.status=accepted`, immediate REST denial, socket closure and removal of personal profile fields. A history reference can retain a scrubbed, inaccessible account row. Verify B becomes group owner, other users retain membership and their own messages, A's chat text and notification previews are redacted, pending invitations from A are withdrawn, and active owned outings are cancelled. Read the retained history and confirm its sender and creator placeholder.
3. Check protected job health during cleanup. Confirm Firebase disables A, then removes the UID after the 65-minute custom-token hold. Confirm private R2 objects are removed after their upload windows and the job completes with no Firebase UID or object keys retained in the queue. Repeat with a disposable object while denying its delete permission or with an isolated Firebase operation failure. Restore that fixture permission, wait for retry, and verify progress resumes across a process restart without replaying completed effects.
4. Use a fresh disposable owner for `POST /api/media/upload-url`. PUT the fixture image with the exact declared `Content-Type` and byte length, then POST `/api/media/{id}/confirm`. Verify a mismatched type/size or modified key fails. For an unlinked profile or group asset, verify anonymous and B's API requests cannot obtain a signed URL, while the owner can. Repeat with a linked group or outing asset and verify only authorized participants can resolve it. Request the direct S3 object URL without query credentials and request the same key beneath every public origin. All private reads must fail. Check the authorized signed GET, its cache-control response, and expiry, capped at five minutes. Check that the signed PUT expires within 15 minutes.
5. Upload a curator place image. Verify R2 stores it in the catalog bucket under `places/`, GET and HEAD succeed anonymously on the catalog origin, and the public bucket cannot serve any private fixture. Check a retained legacy place image through the new origin. Confirm listing, unrelated keys, and PUT without a signature fail. [R2 presigned URLs](https://developers.cloudflare.com/r2/api/s3/presigned-urls/)

### Local regression commands

```sh
cd backend
pnpm test
pnpm test:contract
pnpm audit:routes
pnpm benchmark:http
# See OBSERVABILITY.md for the disposable PostgreSQL and local k6 prerequisites.
LOAD_SCENARIO=baseline VUS=1 WRITE_FIXTURES=1 pnpm load:local
```

Android uses only device and production flavors with the existing Firebase app. Device Release uses the local HTTP LAN origin; production Release requires the final public HTTPS API origin. Device release uses the Gradle debug signing configuration. Production release uses ignored `flutter/android/key.properties` and an approved release keystore. See the [environment reference](ENVIRONMENT_CONFIGURATION.md) for signing fields, missing configuration and safe build commands. Shared production services must never be used for the destructive staging tests above; those tests are separate from offline configuration verification.

```sh
cd flutter
flutter pub get
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
cd ..
pnpm build:apk:device
pnpm build:apk:production
```

## Places API acceptance

Follow the [compatibility plan](../deployment/PLACES_API_CUTOVER.md). The catalogue publisher and manifest probe have been retired. Retain R2 for private and public media. Confirm the protected health report and test the compact API without a manifest.

## Group Card activity rollout

1. Build the backend from the repository root with `pnpm --dir backend build`. The production migration wrapper uses the compiled target validator.
2. After completing the target and rehearsal checks above, run `node scripts/project-command.mjs production prisma migrate status` from the repository root. Review the pending migration names and checksums against the release.
3. Use `node scripts/project-command.mjs production prisma migrate deploy` to apply reviewed migrations before starting the updated backend. Startup requires a completed, non-rolled-back `20261205000000_group_activity_views` record for Groups activity.
4. After starting the backend, verify `/health/ready`. Open Groups as a signed-in member of a group with an active vote. Check the outing, voting and unread-chat counters, then verify that opening an active voting round clears its indicator and that voting still works.

Release the Flutter client after the API is serving scoped counters and display receipts. The legacy empty-body chat read endpoint remains available during the client rollout. [Group activity contract](../API_CONTRACTS.md#group-activity-counters-and-receipts)
