# Yalla 5roga VPS Deployment (Multi-Arch `amd64` / `arm64`, Self-Hosted PostgreSQL)

> **Current Production Topology (25 December 2026):** Oracle Cloud Frankfurt `VM.Standard.E5.Flex` (**`linux/amd64`**, 4 vCPUs, ~11 GiB RAM, Ubuntu 24.04) running **self-hosted PostgreSQL `18.7` + PostGIS `3.6.4`** (internal-only Docker network), **Valhalla `3.9.3`**, Blue-Green Node API slots (`backend-blue` `:3000` / `backend-green` `:3001`), and host Nginx TLS. Both `linux/amd64` and `linux/arm64` (future Oracle Always Free migration target) are supported by `scripts/build-production.mjs`, `deploy/vps/control`, `deploy/db/manage`, and `.github/workflows/production-*.yml`. **Legacy Neon production assumptions are retired** — do not reconnect production to Neon.
>
> **Authoritative Runbooks & Reports:**
> - [Deployment Modernization Report](docs/audit/DEPLOYMENT_MODERNIZATION_REPORT.md)
> - [Blue-Green Rehearsal Report](docs/audit/BLUE_GREEN_REHEARSAL_REPORT.md)
> - [Database Migration Runbook](docs/audit/DATABASE_MIGRATION_RUNBOOK.md)
> - [Backup & Restore Verification](docs/audit/BACKUP_RESTORE_VERIFICATION.md)
> - [Full Regression Report](docs/audit/FULL_REGRESSION_REPORT.md)
> - [Cross-Version Compatibility](docs/audit/CROSS_VERSION_COMPATIBILITY.md)
> - [Release Delta Report](docs/audit/RELEASE_DELTA_REPORT.md)
> - [Release Readiness Report](docs/audit/RELEASE_READINESS_REPORT.md)

```text
Internet → TLS Nginx on Ubuntu → 127.0.0.1:3000 (blue) or :3001 (green)
                                  ├─ internal database → postgres:5432 (PG 18.7 / PostGIS 3.6.4, TLS)
                                  ├─ private bridge → http://valhalla:8002 → /graphs (ro)
                                  └─ API egress → Firebase, R2, Meta
```

The steady state is one API slot, one router, and one self-hosted PostgreSQL container. Production supports both `linux/amd64` and `linux/arm64`. The API never mounts the graph. Valhalla and PostgreSQL have no published ports or egress interfaces. `deploy/vps/control` always merges `deploy/compose.production.yaml` + `deploy/compose.postgres.yaml`, sources allowlisted values from `/etc/yalla5roga/database.conf`, validates `backend.env` without executing shell code, rejects legacy `.neon.tech` hosts, and never auto-falls back to in-place replacement (pass `replace --allow-downtime` explicitly if ever required).

### WhatsApp verification monitoring

Install `backend/monitoring/whatsapp_guard.py` as root-owned `/usr/local/sbin/yalla-whatsapp-guard` (0700). Install `backend/monitoring/yalla-whatsapp.{service,timer}` under `/etc/systemd/system/` (0644). The guard needs the canonical and separately approved app-scoped IDs. Initialize host encryption before accepting a pending credential. Configure the [private identity file and replacement procedure](docs/development/WHATSAPP.md#oracle-token-checks-and-replacement), then run `sudo systemctl daemon-reload` and `sudo systemctl enable --now yalla-whatsapp.timer`. Run `sudo systemctl start yalla-whatsapp.service` for an immediate check. A missing credential or disabled reply path raises a local error even when the API is ready. To stop only these probes, run `sudo systemctl disable --now yalla-whatsapp.timer`.

### Multi-Arch Builds & Official Prisma Migrations

```bash
# Build native or explicit target architecture (emits OCI + io.yalla5roga.* labels & optional manifest)
node scripts/build-production.mjs backend --platform linux/amd64 --manifest /tmp/backend-release.json
node scripts/build-production.mjs migration --platform linux/amd64 --manifest /tmp/migration-release.json
node scripts/build-production.mjs valhalla --platform linux/amd64
node scripts/build-production.mjs postgres --platform linux/amd64

# Official Prisma migrations via ephemeral yalla_migrator role (IN ROLE yalla_owner, 15-min UTC expiry, HBA trap cleanup)
sudo -E bash /opt/yalla5roga/deploy/db/manage migrate-status
sudo -E bash /opt/yalla5roga/deploy/db/manage migrate-deploy
```

### Legacy Configuration Retirement Note

Historical sections below reference the earlier Oracle Ampere ARM64 / Neon setup for archival context. Live VPS file `/etc/yalla5roga/production.env` is NOT mounted by the running self-hosted stack and should be retired per the [safe retirement plan](docs/audit/DEPLOYMENT_MODERNIZATION_REPORT.md#5-safe-retirement-plan-for-obsolete-vps-configuration) only after authorized cutover.

---

## Historical Reference (Initial Oracle Ampere / Neon Setup)

**Performance gate note.** The legacy text below reflects the initial ARM64/Neon design prior to the self-hosted PostgreSQL `18.7` + multi-arch modernization above.

The steady state is one API slot and one router. Both production images are Linux ARM64. The API never mounts the graph. Valhalla has no published ports, egress interface or API secrets. The default Dockerfile target is the backend. The existing supervised target is limited to local device development.

### Admission and load checks

Compose sets YALLA_ROUTING_SLOT_CAP=2 on each API. Leave this in place during overlap. The smaller of that cap and VALHALLA_MAX_CONCURRENT_REQUESTS wins. At most one bulk operation per slot can run at that setting. The waiting limit is four times the slot count. Do not add another public listener, a third API replica or a second router pool. For a transition from a release without this cap, drain the old slot first. Preserve the existing worker lock. Five default Prisma connections per API can become ten during overlap plus dedicated sessions and other clients. Check Neon headroom separately.

Use RATE_&lt;KIND&gt;_PER_MINUTE and RATE_&lt;KIND&gt;_BURST in the private environment file. Positive integers override the following token refill and burst defaults per backend process. The earlier IP and per-socket protections remain in force. Configure TRUST_PROXY only for the actual proxy and have it replace forwarded client headers. Authenticated budgets use the user ID, with a separate meetup session bucket. Shared and cached reads still consume abuse limits. Internal matrix and contour work uses queue permits. There are no new public endpoints for either.

| Kind | Per minute | Burst |
|---|---:|---:|
| REST | 300 | 80 |
| DISCOVERY | 120 | 30 |
| ROUTE | 60 | 12 |
| MATRIX | 30 | 8 |
| ISOCHRONE | 12 | 4 |
| MEETUP | 18 | 5 |
| SESSION | 60 | 24 |
| SOCKET | 720 | 120 |

Respect Retry-After on HTTP 429. Reconnect to the known search and poll status before restarting. Defer optional work after a temporary routing failure or HTTP 503. Watch yalla_meetup_queue_active, yalla_meetup_queue_waiting, yalla_valhalla_queue_active, yalla_valhalla_queue_waiting, wait and execution histograms, cache hits, misses and joins. Check for cancellations and overload.

On isolated native staging with no live users or delivery credentials, run the following from the repository root. Choose the active API service. This probe opens its own process and must not run beside serving traffic.

```bash
set -euo pipefail
dc() { sudo docker compose -f deploy/compose.production.yaml --profile '*' "$@"; }
dc exec -T backend-blue node --input-type=module - < deploy/vps/check-queue.mjs
dc exec -T backend-blue node --input-type=module - < deploy/vps/check-concurrency.mjs
dc exec -T valhalla sha256sum -c /opt/yalla/egypt.sha256
sudo docker stats --no-stream
sudo docker system df
```

Follow the native benchmark section in the performance report for direct tests. Then run connected traffic and independent, unique Smart Meetup arrivals together against a disposable database. Increase arrivals in steps, hold each step through several cache lifetimes, and record the last repeatable rate meeting p50 below 500 ms, p95 below 2 s, no unexpected errors or disconnects, no queue growth and CPU headroom. Stop at saturation. Keep separate results for identical inputs. The highest short burst is unsuitable for sizing.

## Free capacity and release prerequisites

- In [Oracle Always Free](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm), confirm the home region, current A1 allocation, monthly usage and all block volumes. The published aggregate allowance at review was 1,500 OCPU-hours and 9,000 GB-hours per month, equivalent to 2 OCPUs and 12 GB for one continuous VM. A 31-day month consumes 1,488 OCPU-hours and 8,928 GB-hours at that size. The 200 GB block allowance includes boot volumes. Confirm available capacity and zero estimated cost in this tenancy before proceeding. Do not upgrade the account or buy capacity. Check provider quotas for Neon, R2, GitHub, network traffic and messaging separately.
- Use an existing dedicated Ubuntu 24.04 ARM64 host. The API limits are 0.85 CPU and 1,536 MiB per slot. Six routing workers share a 1.85 CPU ceiling, reduced scheduling weight and 3,072 MiB. The combined memory ceiling is 4,608 MiB, rising to 6,144 MiB in overlap. CPU ceilings total 2.70 and 3.55 respectively. They allow contention on two cores. Check available RAM, CPU load, disk, event-loop delay, database connections and queue times before overlap. Leave headroom for Ubuntu, Nginx, Docker and page cache. Use controlled replacement under load. Verify native latency and memory before opening ingress.
- Confirm that the current API, catalog, translations and branches migrations and permissions belong together in a reviewed revision. Back up the database separately. Compare the migration ledger with the release before starting either slot. The application performs no schema deployment. Retain the previous tested image, host configuration and compatible schema. No command in this guide resets a database.
- Never use bare `docker compose --profile '*' up` to activate both API slots. Use the controller for state changes. Do not replace the lock file inode while a backend is running.

## Prepare the Ubuntu host

Use a pinned SSH host key, key-only administrator login, console recovery and a second verified terminal. In the OCI security list or NSG, allow TCP 22 from your administrator CIDR and 80/443 for HTTPS and ACME. Block public 3000, 3001, 3080, 8002, 5432 and Docker management ports on IPv4 and IPv6. Preserve OCI metadata, storage and required outbound DNS, time, TLS and Neon traffic. Check the bridge subnet 172.29.53.0/28 for conflicts. The proxy trust setting must match the gateway.

From a Linux workstation or WSL in the reviewed checkout, transfer the existing verified graph and operator files. Start with an empty staging directory.

```bash
read -rp 'Ubuntu host ' VPS
HOST="ubuntu@$VPS"
GRAPH='/mnt/d/Work space/My projects/Yalla5roga/.vps-20261220/graphs'
SUM="$PWD/deploy/vps/egypt.sha256"
(cd "$GRAPH" && sha256sum --strict -c "$SUM") || exit 1
ssh "$HOST" 'uname -m; nproc; free -h; df -h /; ip route; sudo iptables -S; sudo ufw status verbose'
ssh "$HOST" 'mkdir -p -m 700 ~/yalla-install ~/yalla-input'
scp -r deploy/vps deploy/compose.production.yaml "$HOST:yalla-install/"
scp -r "$GRAPH/active.json" "$GRAPH/releases" "$HOST:yalla-input/"
ssh "$HOST"
```

On Ubuntu run the following. The [installer](deploy/vps/init.sh) uses [Docker's Ubuntu packages](https://docs.docker.com/engine/install/ubuntu/), Docker Engine 28 or later and the Compose plugin with gateway priority support. It preserves the current environment, active upstream and lock file. If changing host files, install a version compatible with both releases.

```bash
cd ~/yalla-install
sudo bash vps/init.sh
sudo docker info --format '{{.Architecture}} {{.NCPU}} {{.MemTotal}}'
sudo docker compose version
sudo docker network ls
sudo docker system df
sudo yalla5roga-import "$HOME/yalla-input"
sudo yalla5roga-backup
sudoedit /etc/yalla5roga/production.env
sudo chown root:1000 /etc/yalla5roga/production.env
sudo chmod 0440 /etc/yalla5roga/production.env
sudo stat -c '%U %g %a' /etc/yalla5roga/production.env
```

Use [the template](deploy/vps/production.env.example) and [configuration reference](docs/development/ENVIRONMENT_CONFIGURATION.md). Keep /etc/yalla5roga root-only. Restore secrets from a protected secret manager. Configure the HTTPS API origin, exact CORS origins, direct Neon runtime role and expected host and V2 name. The Prisma defaults are five connections per process and ten-second connection and pool timeouts. Budget two pools and separate direct listener and lock sessions during overlap. Never give the app migration credentials. Configure the matching Firebase project and service key, R2 account, bucket and expected values, plus a random monitoring token of at least 24 characters. Keep WhatsApp and imports disabled until separately approved. See [WhatsApp prerequisites](docs/development/WHATSAPP.md). Raw catalog acquisition requires the separate operator environment.

Keep `TRUST_PROXY=172.29.53.1`, `VALHALLA_BASE_URL=http://valhalla:8002` and port 3000 inside each API container. The internal readiness URL is not publicly accessible. The API applies the existing private-host checks and timeouts. A protected deployment probe checks the migration ledger, route and matrix up to three times. No mutation is replayed by the proxy.

## TLS and SSH

Confirm public DNS, webroot availability on port 80, port 22, the source CIDR and a working second key session. Review broad existing SSH rules and OCI guest firewall rules first. The next step enables UFW and disables root and password SSH. Do not apply it over the only working session.

```bash
cd ~/yalla-install
read -rp 'API DNS name ' DOMAIN
read -rp 'Allowed administrator CIDR ' CIDR
sudo bash vps/secure.sh "$DOMAIN" "$CIDR" KEY_LOGIN_VERIFIED "${SSH_CONNECTION%% *}"
sudo ufw status numbered
sudo sshd -T | grep -E 'permitrootlogin|passwordauthentication|pubkeyauthentication'
sudo nginx -t
sudo certbot renew --dry-run
```

## Build locally without hosted CI or a registry

Use a trusted ARM64 workstation or local Docker Desktop with ARM64 emulation, Node 24, Docker Buildx and the frozen PNPM lock. Each command builds exactly one architecture. Build only the changed service for an update. The clean backend path regenerates Prisma and compiles TypeScript. The routing build copies pinned Valhalla binaries. Neither downloads routing data.

```bash
node scripts/build-production.mjs backend
node scripts/build-production.mjs valhalla
docker compose -f deploy/compose.production.yaml --profile '*' config --quiet
docker image inspect --format '{{.Os}}/{{.Architecture}} {{.Id}}' yalla5roga-backend:production yalla5roga-valhalla:production
for PART in backend valhalla; do
  docker save -o "/tmp/$PART.tar" "yalla5roga-$PART:production"
  (cd /tmp && sha256sum "$PART.tar" > "$PART.tar.sha256")
  scp "/tmp/$PART.tar" "/tmp/$PART.tar.sha256" "$HOST:yalla-install/"
done
```

Use equivalent reviewed, scanned exports from the recovery directory when available. For those exports run checksum verification from the parent of the `recovery` directory because their sidecars include that prefix. Verify sender identity and compare the recorded image ID independently. Never place exports or backups in Git. To upgrade from an offline archive, first retain the running release outside Docker. The following loop is for an initial installation. On an existing VPS run only the applicable iteration with the other service left running.

```bash
cd ~/yalla-install
for PART in valhalla backend; do
  sha256sum --strict -c "$PART.tar.sha256" || exit 1
  sudo docker load -i "$PART.tar" || exit 1
  sudo docker image inspect -f '{{.Architecture}} {{.Id}}' "yalla5roga-$PART:production"
  sudo yalla5roga-update "$PART" local || exit 1
done
sudo yalla5roga-status
```

## Optional hosted release

Two independent workflows handle [API changes](.github/workflows/production-backend.yml) and [routing changes](.github/workflows/production-valhalla.yml). Mobile-only paths are excluded. The backend suite uses a disposable PostGIS service on standard Ubuntu. Production builds use only native `ubuntu-24.04-arm`. See [runner specifications](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) and [registry policy](https://docs.github.com/en/billing/concepts/product-billing/github-packages).

Leave `YALLA_PRIVATE_GHCR` unset until an operator has checked that both GHCR packages are private or new, rechecked the free registry policy and restricted access to the release environment. Set it to `verified` in that environment only. The check is an operator attestation. It does not inspect GitHub package permissions. Private graph transfer also needs independently verified free bandwidth. A deployment from a hosted runner requires an approved SSH route. Keep SSH restricted to the operator address when using manual promotion.

The repository was public at review. Public standard runners are free independently of private compute quotas. GitHub currently lists Container registry bandwidth and storage as free. Check the owner billing page, Actions allowlist, runner availability, storage, spending blocks, provider transfer and remaining allowances before enabling. Keep the repository variable `YALLA_FREE_RUNNERS` unset unless an authorized owner verifies zero cost and sets it to `verified`. No larger runners. If any check is uncertain, keep CI off and use the offline process.

Restrict the GitHub environments `release` and `production` to main and require independent reviewers. Keep validation free of secrets. Only a manual dispatch on main with publish selected can push. Publishing the router requires an approved, temporary HTTPS URL in the release environment secret `GRAPH_ARCHIVE_URL` for a private uncompressed tar of the five files rooted at active.json and releases/. No credentials in URLs printed to logs. The release job verifies hashes, status and live routes in a network-disabled container. If a free, private transfer cannot be guaranteed, use the offline workflow.

The default deployment mechanism is a manual digest pull. Optional remote deployment additionally needs an approved restricted SSH account, a pinned host key, a secure network route from the runner and the production secrets `DEPLOY_HOST`, `DEPLOY_KNOWN_HOSTS` and `DEPLOY_KEY`. Never broaden public SSH access for CI. Use a dedicated account named `yalla-release`, no Docker group membership, a forced key command with `restrict,command="/opt/yalla5roga/promote"`, and sudo rights limited to the two exact digest command patterns below. Keep the account disabled unless this access is specifically approved. Use a root Docker credential helper with read-only package access for private registry pulls.

```text
yalla-release ALL=(root) NOPASSWD: /usr/local/bin/yalla5roga-update ^backend sha256\:[0-9a-f]{64}$
yalla-release ALL=(root) NOPASSWD: /usr/local/bin/yalla5roga-update ^valhalla sha256\:[0-9a-f]{64}$
```

Validate with `sudo visudo -c` and test denials on staging. The release account must not be able to edit the scripts, environment, sudoers file or forced-command key. Do not enable remote deployment where these controls are unavailable.

```bash
# Only after approval. Use backend or valhalla.
PART=backend
gh workflow run "production-$PART.yml" --ref main -f publish=false -f deploy=false
gh run list --workflow "production-$PART.yml" --limit 3
# Only after a separate approval to publish
gh workflow run "production-$PART.yml" --ref main -f publish=true -f deploy=false
read -rp 'Release run ID ' RUN
gh run watch "$RUN" --exit-status
SHA=$(gh run view "$RUN" --json headSha --jq .headSha)
docker buildx imagetools inspect "ghcr.io/mohamedmsalah/yalla5roga-$PART:$SHA"
```

A requested deploy must be explicitly selected in the same publishing run. The workflows and host lock serialize deployments. Reusing a published SHA is rejected. Record both image digests, the reviewed host files and the secret revision before deployment.

## Initial deployment from the registry and independent updates

Authenticate on the VPS only if required. Use a read-only token and avoid credentials in command arguments. Use the approved SHA-256 manifest digest including the prefix, never a mutable tag. An initial installation runs Valhalla first, then the backend. Later run only the changed service's command.

```bash
read -rp 'Registry user ' REGISTRY_USER
read -rsp 'Read-only GHCR token ' TOKEN; echo
printf '%s' "$TOKEN" | sudo docker login ghcr.io -u "$REGISTRY_USER" --password-stdin
unset TOKEN
read -rp 'Approved Valhalla digest ' ROUTER
sudo yalla5roga-update valhalla "$ROUTER"
read -rp 'Approved backend digest ' API
sudo yalla5roga-update backend "$API"
sudo yalla5roga-status
sudo docker logout ghcr.io
```

The backend update starts the unused slot, validates readiness and a live route and matrix, changes Nginx upstream atomically, reloads and probes the selected upstream. The controller waits five seconds and checks again before stopping the old slot. One Linux file lock is held through shutdown so only one API starts notification and maintenance workers. Storage checks and cache invalidation listeners are per process. Long-lived connections may reconnect. A failed candidate triggers restoration of the previous slot or image. The gate runs during deployment. Monitor the release afterward.

A single router replacement interrupts routing for the drain, checksum verification and warmup. The API remains up. The low-capacity backend fallback has a short service interruption. Force it explicitly when necessary.

```bash
sudo yalla5roga-update backend "$API" replace
sudo yalla5roga-rollback backend recover
sudo yalla5roga-rollback valhalla recover
# Or authenticate and provide a known compatible prior digest
read -rp 'Previous backend digest ' PREVIOUS
sudo yalla5roga-rollback backend "$PREVIOUS"
sudo yalla5roga-status
```

A first install has no prior release. A rollback does not restore a database, configuration or incompatible schema. If an operator interrupt leaves both slots running, check the upstream include, worker owner, traffic and health before retiring either slot. Keep the lock inode and restore compatible host files before recovery.

## Operations and validation

```bash
sudo yalla5roga-start
sudo yalla5roga-status
sudo yalla5roga-logs backend
sudo yalla5roga-logs valhalla
# End each log follow with Ctrl-C
sudo yalla5roga-restart backend
sudo yalla5roga-restart valhalla
sudo yalla5roga-stop
sudo yalla5roga-start
sudo tail -n 10 /srv/yalla5roga/releases
```

Run these checks on staging before promoting. Inspect startup, cold routes, session reconnect, CORS, request size enforcement, notifications with approved fixtures, failed jobs, both rollback paths and resource headroom under expected load. Verify that changing only the API keeps the same router ID and start timestamp. The native measurements belong in the release evidence.

```bash
cd /opt/yalla5roga
dc() { sudo docker compose -f compose.production.yaml --profile '*' "$@"; }
dc ps -a
dc stats --no-stream
free -h
df -h / /srv/yalla5roga /var/lib/docker
sudo docker system df -v
sudo ss -lntp
sudo docker network inspect yalla5roga-routing-private
sudo docker inspect -f '{{.Id}} {{.State.StartedAt}} {{.State.Health.Status}} {{json .NetworkSettings.Ports}}' "$(dc ps -q valhalla)"
dc exec -T valhalla python3 /opt/yalla/valhalla-graph.py health
dc exec -T valhalla python3 /opt/yalla/valhalla-graph.py smoke
dc exec -T valhalla sha256sum --strict -c /opt/yalla/egypt.sha256
curl -fsSi http://127.0.0.1:3080/health/ready
API=backend-blue
if sudo grep -q ':3001;' /etc/nginx/yalla-upstream.inc; then API=backend-green; fi
dc exec -T "$API" node /opt/yalla/health.mjs status
dc exec -T "$API" node /opt/yalla/health.mjs deep
dc exec -T "$API" test -s /tmp/worker-owner
dc exec -T "$API" node --input-type=module -e '
import {readEnvironment} from "/app/scripts/environment.mjs"
const token=readEnvironment("production").MONITORING_TOKEN
const r=await fetch("http://127.0.0.1:3000/health/dependencies",{headers:{authorization:"Bearer "+token}})
if(!r.ok) process.exit(1)
const {dependencies,jobs}=await r.json()
console.log(dependencies,jobs)'
curl -fsS "https://$DOMAIN/"
curl -fsS "https://$DOMAIN/socket.io/?EIO=4&transport=polling" -o /dev/null
```

On **isolated native staging only**, run the following with the `dc` function and active slot above. This direct graph stress check sends more parallel work than the API normally permits. It makes no application writes. Require three successful rounds with no deadline or response failures. The local QEMU run failed the concurrent Swagger scenario at the proposed CPU limit. Also repeat the full authenticated fixture suite against disposable services before granting production approval. Do not increase the Oracle allocation to compensate for emulation.

```bash
test "$(uname -m)" = aarch64 || exit 1
dc exec -T "$API" node --input-type=module < "$HOME/yalla-install/vps/check-concurrency.mjs"
dc stats --no-stream
```

Monitor CPU, memory, free disk space, restart counts, certificate expiration, database latency, listener state and stale or failed jobs. Docker logs rotate at three 10 MB files per container. The liveness probe is independent of database state. Backend readiness includes database and service dependencies. Valhalla has its own version and graph check. Routing failure must leave unrelated APIs available. Health failures do not restart hung containers automatically.

## Backup, recovery and cleanup

### Local recovery bundle from the split rehearsal

The external rehearsal directory is `.vps-20261220/split` beside the GitHub checkout tree. Keep it private and encrypted. Run these commands there from a trusted Linux shell on a recovery machine. Authenticate the recorded digests independently before loading anything. Use a separate Docker context for recovery testing so you do not replace a serving tag.

```bash
sha256sum --strict -c recovery/backend.tar.sha256
sha256sum --strict -c recovery/router6.tar.sha256
docker load -i recovery/backend.tar
docker load -i recovery/router6.tar
docker image inspect -f '{{.Os}}/{{.Architecture}} {{.Id}}' yalla5roga-backend:production yalla5roga-valhalla:production
```

The final router archive is `router6.tar`. The earlier `valhalla.tar` is a two-worker test build. `combined.tar`, `previous.tar` and `tools.tar` are historical recovery bundles. Verify each with `sha256sum --strict -c recovery/combined.tar.sha256` or the corresponding sidecar. Recover old releases only with their matching configuration. To verify the four local PostgreSQL data archives run `(cd recovery && sha256sum --strict -c [0-9a-f]*[0-9a-f][0-9a-f][0-9a-f][0-9a-f].tar.sha256)`. Use a fresh volume and matching PostGIS version for a restore. Do not extract an archive into a populated volume. These are local data directories and cannot restore Neon.

### VPS operations

```bash
sudo yalla5roga-backup
sudo ls -lt /var/backups/yalla5roga
sudo yalla5roga-cleanup
# After initialization on a recovery VM
read -rp 'Absolute path to recovered graphs directory ' SOURCE
sudo yalla5roga-restore "$SOURCE"
sudo yalla5roga-start
sudo yalla5roga-status
```

The graph backup includes the active pointer, manifest, tar and two SQLite files. Copy verified backups off-host. Restore to an empty destination. Existing graphs are verified and never overwritten. If damaged, stop services, preserve a copy for investigation and move the bad directory aside before restoring. Restore application images, environment and host settings separately before starting. Use the approved Neon and R2 recovery processes. Do not reset the database or download new graph tiles to address a startup failure.

Cleanup without arguments verifies the deployment and creates a graph backup. To release an old recovery tag only after checking registry access, use `sudo yalla5roga-cleanup backend "$PREVIOUS"` or the matching router digest with `valhalla`. It rejects a different or active image. Never prune volumes.

## Troubleshooting and development

- A missing graph or mismatched checksum stops the router. Inspect the active release and the mounted path. An unavailable router can cause a failed deep check even if API readiness passes.
- If API readiness fails, inspect the migration ledger, environment file ownership, Firebase settings, R2 permissions and direct Neon hostname. Check clock synchronization. Avoid printing the full environment or secrets.
- For a 502 or failed upgrade, compare the Nginx include, local health header and Compose slot. Check TLS, forwarded headers, CORS and the App Check configuration. For 429 responses check proxy trust and actual request rate before changing limits.
- If both slots exist after a failure, avoid further deployments until the selected slot and worker owner are understood. An old shell process may still hold the deployment lock. Do not remove the worker lock to unblock deployment.
- Use `pnpm dev:device` with isolated settings for backend-only development. The existing local `pnpm docker:yalla5roga:*` device commands remain available. They can create additional local development images. Production uses only the two split images.

## Private PostgreSQL rehearsal

**HOLD.** Neon remains authoritative. Use the split images and the existing host Nginx, SSH allowlist, TLS, worker lock and graph checks above. The opt-in overlay retains blue/green service names and adds a separate internal database network. Use one API slot on a small host. Its 1.5 GiB limit plus 3 GiB each for routing and PostgreSQL leaves 4.5 GiB of 12 GiB outside these limits. CPU limits allow bursts and can contend on two cores. Do not overlap bulk integrity scans with startup. Do not mix the standard release controller with this overlay. The container hostname is postgres. The app uses TLS, a five-connection Prisma pool and separate direct listener connections. Preserve the original Neon runtime file under /etc/yalla5roga/production.env.

### Build and isolate

From the Git root, use Docker Compose supporting !override and gw_priority. Verify the exact architecture and digest with docker image inspect. Build the database image from the pinned Linux ARM64 official PostgreSQL base. Its signed package repository supplies PostGIS. Retain a checksummed docker save archive because package updates can change a rebuild. Reject unreviewed version drift. Never put state, dumps or secrets in the build context. Check each image against current vulnerability policy before promotion.

```sh
docker build --platform linux/arm64 --secret id=ca,src=/etc/ssl/certs/ca-certificates.crt -t yalla5roga-postgis:18.7-3.6.4-arm64 deploy/db
docker image inspect --format '{{.Id}} {{.Os}} {{.Architecture}} {{.Size}}' yalla5roga-postgis:18.7-3.6.4-arm64 yalla5roga-backend:production-arm64 yalla5roga-valhalla:production-arm64
docker compose -f deploy/compose.production.yaml -f deploy/compose.postgres.yaml --profile blue config --quiet
```

Set YALLA_GRAPH to the verified graph directory and YALLA_STATE to a **new** absolute directory outside Git under a private parent before Compose validation. For local rehearsal use Node 24, Python 3 and OpenSSL. Run node deploy/db/prepare.mjs --fixture, then include -p yalla-rehearsal24 and -f deploy/db/fixture.yaml after the two Compose files above. The fixture uses synthetic provider settings and internal networks. It intercepts only the staging bucket HEAD probe and rejects storage operations. Its longer probe timeout accounts for emulation. Do not include fixture.yaml in a native release. Use docker compose exec inside this network to test health. Never mount production provider credentials in a test API. Start postgres and valhalla first. Run python deploy/db/rehearse.py import SNAPSHOT then verify, drill and grant with the same path before starting backend-blue. Verify before and after restarts with writers stopped. Keep every volume. Rehearse only on a secured host. Local workers may mutate the restored copy once the API starts.

### Export and restore

On the approved export workstation restrict ../../database-backups to the owner before use. Set PG_BIN to the PostgreSQL 18 tools directory. Run node backend/scripts/neon-snapshot.cjs from the Git root. The fixed production endpoint guard, verify-full TLS, read-only exported snapshot, schema archive, permissions, counts, row hashes and migration ledger protect the handoff. Review the SHA-256 manifest independently. A partial directory without a successful full decode and manifest cannot be imported. Sequence state is nontransactional. Freeze writers for the final export.

For a newly authorized native host, install under /opt/yalla5roga, copy deploy/db/database.conf.example to /etc/yalla5roga/database.conf with mode 0600 and export its values. Keep external ingress closed. Transfer only approved files over authenticated encrypted transport and verify the manifest against the original. Run as root with a separate, complete provider environment. The init command creates a fresh application password, a private key and a one-year server certificate. Renew before expiry. Protect the directory and escrow credentials separately. The database volume mounts at /var/lib/postgresql with PGDATA under 18/docker.

```sh
bash deploy/db/manage init /etc/yalla5roga/production.env
bash deploy/db/manage import "$SNAPSHOT"
bash deploy/db/manage verify "$SNAPSHOT"
# Only after authorization to run application workers
bash deploy/db/manage start
bash deploy/db/manage health
```

Import creates a new database and fails on collision. Never reuse an existing database for an import. The extension owner installs PostGIS and pg_trgm. The extension supplies spatial_ref_sys, whose full contents must match. Restore application objects under a NOLOGIN owner. Suppress Neon ACLs and ownership, review permissions.json and deploy/db/grants.sql. The application role cannot own the schema or write the migration ledger. Review future grants as part of each separately approved migration. No automatic schema synchronization runs here.

### Recovery and approval

Install age and a configured mail transport. Supply a public age recipient, approved separate encrypted backup mount and alert mailbox. Keep decryption keys off-host. After confirming authorization, install the three deploy/db/yalla-backup.* units in /etc/systemd/system, daemon-reload and enable --now yalla-backup.timer with systemctl. Run DRILL=1 bash deploy/db/manage backup first. Confirm delivery, decrypted recovery, retention and the Sunday scratch restore. The script retains local dumps until encrypted export succeeds. Alert on a missing daily success and disk pressure independently. Keep at least 10 GiB free, budget extra for WAL, transient dumps and a second cluster. Reassess with df, docker system df, pg_database_size and du before deployment. Do not expand paid storage.

To recover, authenticate the archived ciphertext checksum, decrypt with age -d -i KEY -o NAME.dump NAME.age in a protected directory, verify the original plaintext SHA-256 and run bash deploy/db/manage drill /private/NAME.dump. For a replacement cluster take a fresh volume, create the owner and app roles, restore to a new database, compare inventory and apply grants before opening access. Never remove the old volume.

Before cutover stop all API and background writers including device clients and imports. Repeat the full snapshot. Compare every table hash and sequence against the previous snapshot, review ledger and extension changes, import into a new isolated project and verify again. Keep one writable system. Require explicit approval before changing the upstream or enabling workers. If still frozen and the old environment remains current, run bash deploy/db/manage rollback --writers-frozen-and-reconciled and verify Nginx, readiness, Socket.IO and worker ownership before reopening ingress. After any local writes freeze both sides, export and reconcile changes with separate approval before rollback. Never blindly switch to a stale Neon copy.


## Multi-Arch (`amd64` / `arm64`) & Automated R2 Encrypted Backups (25 December 2026)

See [the 25 December 2026 production readiness report](docs/audit/PRODUCTION_READINESS_20261225.md) for measured latencies, benchmarks, load-test telemetry, and security audit results.

### Running on `linux/amd64` (e.g., OCI `VM.Standard.E5.Flex`)
- `Dockerfile`, `Dockerfile.valhalla`, `scripts/container/slim-runtime.cjs`, `deploy/vps/init.sh`, `deploy/vps/control`, and `deploy/db/manage` now support both `amd64`/`x86_64` and `arm64`/`aarch64`.
- `deploy/db/Dockerfile` is pinned to the multi-arch `postgres:18.7-bookworm` index digest (`sha256:d010eedf02d9fddccef1645e12d6ea4154b2b412606e130bc2149740613fcbc0`).
- Override defaults in `/etc/yalla5roga/database.conf`:
  ```bash
  YALLA_PLATFORM=linux/amd64
  YALLA_PG_PLATFORM=linux/amd64
  YALLA_PG_IMAGE=yalla5roga-postgis:18.7-3.6.4-amd64
  YALLA_BACKEND_IMAGE=yalla5roga-backend:production-amd64
  YALLA_VALHALLA_IMAGE=yalla5roga-valhalla:production-amd64
  ```
- When Node 24 is not installed on the host, run `deploy/db/prepare.mjs` inside the built `yalla5roga-backend` image with `YALLA_STATE=/etc/yalla5roga/selfhosted`.

### Automated Encrypted Off-Host Backups (`age` + Cloudflare R2)
- Set `AGE_RECIPIENT` (public `age1...` key only), `R2_BACKUP_PREFIX=backups/postgres`, and `R2_RETENTION_DAYS=14` in `/etc/yalla5roga/database.conf`.
- Keep the `age` private key **strictly off-host** (never store it on the VPS or in Git).
- `deploy/db/manage backup` performs `pg_dump -Fc -Z 6`, verifies `pg_restore --list` and decode, computes SHA-256, encrypts with `age -r "$AGE_RECIPIENT"`, uploads `.dump.age` and `.age.sha256` to private R2 via `deploy/db/r2-backup.mjs`, verifies remote object size via `HeadObject`, enforces 7-day local and 14-day R2 retention, and removes local ciphertext copies.
- Enable the daily timer (`02:30 UTC`):
  ```bash
  sudo systemctl enable --now yalla-backup.timer
  sudo systemctl start yalla-backup.service
  sudo journalctl -u yalla-backup.service -n 30 --no-pager
  ```
- **Restoration drill:** Download `.dump.age` + `.age.sha256` from R2, verify ciphertext SHA-256, pipe the off-host private key into `age -d -i /dev/stdin -o /tmp/restore.dump <file.dump.age>`, verify plaintext SHA-256, restore into a fresh scratch DB, verify table/migration/row counts, drop the scratch DB, and `shred -u` temporary dumps.
