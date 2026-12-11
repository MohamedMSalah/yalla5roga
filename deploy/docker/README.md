# Yalla 5roga portable Docker release

This release uses one backend process for Socket.IO, rate limits, catalog notifications, and job coordination. Caddy terminates HTTPS and proxies WebSocket upgrades and polling. Valhalla only joins the private routing network. PostgreSQL/PostGIS on Neon, Firebase, and Cloudflare R2 stay external.

## VPS prerequisites

- Linux x86-64 or AArch64, Docker Engine 28 or newer and current Docker Compose with raw env-file support.
- A VPS DNS record for the API hostname and inbound TCP ports 80 and 443. UDP 443 is optional for HTTP/3.
- Enough storage to keep the image archive, its loaded layers, the graph archive, the restored graph, and the previous release. Check `df -h` on the filesystem that holds the package and on Docker's data filesystem.
- A verified Neon host, database, runtime role, and separate migration role. Use a direct TLS URL for migration and the correct Prisma connection budget for the runtime role.
- The expected Firebase project and R2 account and bucket settings. Prepare a separate staging environment with disposable identities and service credentials.

## Load images and recover the routing graph

From the extracted release directory on the VPS:

```sh
sha256sum --strict -c SHA256SUMS
sh scripts/load-images.sh
sh scripts/restore-graph.sh
```

The loader selects the host architecture, verifies the image layers and runtime configuration, and refuses tag conflicts. Graph restore verifies the manifest and hashes. It accepts an already verified volume or restores into an empty one. Use `YALLA_GRAPH_VOLUME` for a different name, and set the matching `GRAPH_VOLUME` in the deployment config. Retain the previous verified graph volume for rollback. The archive is a single active Egypt release.

## Configure and start

Create the initial config files as the deployment administrator. Keep them in a private directory outside the extracted package.

```sh
sudo install -d -m 0700 /etc/yalla5roga
sudo test -e /etc/yalla5roga/config.env || sudo install -m 0600 config.env.example /etc/yalla5roga/config.env
sudo test -e /etc/yalla5roga/backend.env || sudo install -m 0600 backend.env.example /etc/yalla5roga/backend.env
sudo test -e /etc/yalla5roga/migration.env || sudo install -m 0600 migration.env.example /etc/yalla5roga/migration.env
sudoedit /etc/yalla5roga/config.env /etc/yalla5roga/backend.env /etc/yalla5roga/migration.env
```

Set `SITE_ADDRESS` to the DNS hostname and `API_BASE_URL` to its HTTPS origin. Use an available ingress subnet and the corresponding fixed proxy IP. Preserve the default private routing and metrics networks. Use the public web origin allowlist in `CORS_ORIGINS`. Configure the Firebase PEM as one line with literal backslash-n sequences. The backend decodes it on startup. Store passwords, private keys and tokens only in the runtime files.

Check the migration ledger before first startup. Apply pending migrations separately only after reviewing the exact SQL on disposable PostGIS, identifying the recovery point, and approving the target and schema change.

```sh
sudo sh scripts/migrate.sh status
# Run only for an approved schema change.
sudo env NEON_RECOVERY_POINT='approved-recovery-point' sh scripts/migrate.sh deploy --execute-approved-migrations
```

The migration guard requires a direct, TLS hostname-verified Neon URL, matches the expected database and role, and verifies the connected identity. Application startup does not execute migrations.

```sh
sudo sh scripts/deploy.sh --start
sudo sh scripts/stack.sh ps
curl --fail --silent --show-error https://api.example.com/health/live
curl --fail --silent --show-error https://api.example.com/health/ready
```

The deploy script waits for the backend before starting public ingress. Production disables Swagger. Run authenticated Swagger acceptance in staging before cutover. Verify Firebase token acceptance, private R2 read/write, catalog URL accessibility if configured, and real Socket.IO events with isolated accounts. Initial TLS issuance requires external DNS and firewall connectivity.

## Monitoring

The optional stack uses Prometheus 3.13.7 LTS and Grafana 13.4.0. [Prometheus releases](https://prometheus.io/download/) · [Grafana release](https://github.com/grafana/grafana/releases/tag/v13.4.0)

To enable monitoring, supply the same token to `MONITORING_TOKEN` in the backend runtime env and to the Prometheus secret file. Give Linux UID 65534 access to that file. Supply the Grafana password in the separate Grafana secret file, readable by its container UID 472. Keep both files private on the host.

```sh
sudo sh scripts/stack.sh --profile monitoring up -d --no-build --pull never --wait prometheus grafana
ssh -N -L 3300:127.0.0.1:3300 operator@api.example.com
```

Open Grafana at `http://127.0.0.1:3300` through the SSH tunnel. Prometheus has no published port. The proxy blocks metrics, dependency details and Swagger paths.

## Backup, update and rollback

```sh
sudo bash scripts/backup.sh graph /srv/private-backups/yalla-graph-YYYYMMDD
PGSERVICE=yalla-backup EXPECTED_BACKUP_DATABASE=yalla5roga_database_v2 AGE_RECIPIENT='age1…' \
  bash scripts/backup.sh database /srv/private-backups/yalla-db-YYYYMMDD
PGSERVICE=yalla-restore EXPECTED_RESTORE_DATABASE=yalla_test_restore AGE_IDENTITY_FILE=/secure/age-key \
  bash scripts/restore-database.sh /srv/private-backups/yalla-db-YYYYMMDD --restore-disposable
```

Keep PostgreSQL service and passfiles private, including certificate verification settings. Schedule Neon recovery points separately. Retain Caddy certificate volumes and monitoring storage. Treat any backup of the Caddy data volume as private key material.

Load and verify the new release before updating the stack. Rehearse schema compatibility with both versions and retain the previous package, config, image tags and volume. Keep using the same Compose project name so the service and persistent volume identities stay stable.

```sh
sudo env YALLA_CONFIG_FILE=/etc/yalla5roga/config.env sh scripts/update.sh --schema-compatible
sudo sh scripts/rollback.sh /srv/yalla/releases/PREVIOUS /etc/yalla5roga/previous-config.env --schema-compatible
```

Application rollback leaves database schema changes in place. For database recovery, verify a restore to an isolated branch before changing the live connection. Point rollback at the previously verified graph volume.

## Optional private GHCR workflow

Keep the registry packages private and grant access only to the deployment identity. Review the GitHub organization’s package visibility and access before publishing. Authenticate to GHCR outside the release directory and load both local architecture archives before invoking:

```sh
sh scripts/publish-ghcr.sh ORGANIZATION --publish-private
```

The script publishes the backend and migration architecture tags, then assembles a multi-architecture tag for each. On an offline VPS, use the local image archives.

## Graph provenance

The Egypt Valhalla graph was copied from the verified OSM release without rebuilding. Its original manifest is embedded in the graph archive and describes the extract, source hashes, engine version, and build checks. Graph data © OpenStreetMap contributors under ODbL 1.0. [OpenStreetMap attribution](https://www.openstreetmap.org/copyright)

## Build commands used for the release

The repository Dockerfile has a slim application target and a separate Prisma migration target. Run the following from the source checkout with Docker Buildx, substituting the version and source revision for a new release. The build context allowlist excludes local env files, tests, private backups and client sources.

```sh
release=20261211-c5b4183
revision=c5b4183c378dde48f40db6cd6e8b312ba73cc406
for arch in amd64 arm64; do
  docker buildx build --platform "linux/$arch" --target runtime --load \
    --build-arg "VERSION=$release" --build-arg "REVISION=$revision" \
    --tag "yalla5roga/backend:$release-$arch" .
  docker buildx build --platform "linux/$arch" --target migration --load \
    --build-arg "VERSION=$release" --build-arg "REVISION=$revision" \
    --tag "yalla5roga/migration:$release-$arch" .
done
```

`verification/build-inputs.sha256` records the exact Docker build inputs, including uncommitted source files used for this candidate. The source revision label identifies the checkout base. Consult `VERIFICATION.md` and the evidence under `verification/` for the tested environment and remaining acceptance steps.
