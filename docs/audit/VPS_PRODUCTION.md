# ARM64 split release verification, 20 December 2026

The [follow-up performance report](ROUTING_PERFORMANCE.md) covers the new source changes, emulation controls, separate memory readings, failed stress gates and native staging procedure. The measurements below describe the preserved image checkpoint.

**Production hold.** See [VPS instructions](../../VPS_DEPLOYMENT.md). This is a local Docker Desktop rehearsal with QEMU on an x86 Windows host. No Oracle deployment, GHCR publication, Actions dispatch, billing change, live provider delivery or production data change was made. Native A1 concurrency, actual tenancy headroom, account billing restrictions and a controlled hosted run remain release gates.

## What changed

- The default Dockerfile now produces the backend. Dockerfile.valhalla produces a private router. The old supervisor stays only in the local device target. Docker init, read-only filesystems, non-root UIDs, capability removal, tmpfs, rotating logs and restart policies apply independently. The graph is read-only and outside both images.
- Host Nginx selects one API slot. Only the API has egress and its environment file. The dedicated internal bridge resolves `valhalla:8002`. Only loopback ports 3000 and 3001 can be published by this Compose project. A mount shared by both slots holds a Linux file lock for the lifetime of the worker owner. Per-process cache listeners continue during overlap. No additional polling service was added.
- Two disabled-by-default workflows filter changes by path. Publishing and promotion require manual inputs. Keep the runner variable unset until provider checks are complete. Protect main and the release and production environments. The workflows validate a digest and send only a component and digest to the restricted promotion script. The server serializes operations and does no build or automatic migration.
- These local builds reused the existing ARM64 Node runtime, production modules, Prisma engine/client and Valhalla 3.9.3 artifacts. The local backend used newly compiled JavaScript. The clean workflow path rebuilds the backend from the frozen lock and uses the pinned Valhalla source image. This local run did not execute the hosted path. No additional AMD64 production images were built.
- The dirty checkout includes concurrent catalog and schema work. The packaged migration directories include `20261218000000_place_translations` and `20261218130000_catalog_branches`. Review the corresponding code and compare the ledger before any release. This task neither committed those changes nor applied them to production.

## Runtime evidence

- The first split pair waited 42.60 s for router readiness including checksums and 80.64 s for API readiness. On the final replacement, Valhalla became healthy 19.47 s after starting. The complete router-only command took 76.47 s including drain and smoke. API ID `434aef5d95cd` and start time were unchanged. Four liveness and four places requests all returned HTTP 200 while routing was starting.
- The isolated rollout harness invoked the controller release logic with real Compose and an Nginx fixture, local image tags and substituted host paths, capacity checks and reload command. It exercised same-release API replacement, worker ownership, post-switch probe failure, rollback and retirement. Successful API replacement took 145.43 s and injected failure with rollback took 152.95 s. Router ID `24a9a0702112`, start time and zero restart count were identical through both. The router was subsequently replaced independently. These timings exclude registry transfer.
- Nginx validated the staging configuration, self-signed HTTPS, polling and a 101 WebSocket upgrade. Test traffic used a separate relay on loopback for graph diagnostics only. Host UFW, Oracle network rules, SSH restrictions, trusted public certificates, authenticated Socket.IO reconnection, production traffic drain and short-downtime fallback still need native staging. No zero-downtime claim.
- The router loaded the original graph. All five hashes passed. Six road profiles, matrix, 686 expansion edges and one isochrone feature passed smoke. Cairo to Giza by car returned 3.781 km and 276 seconds. No transit graph was added. Both API deep checks and container health passed.
- The uninterrupted serial backend run took 336.31 s with 565 passes, 0 failures, 0 cancellations and 9 conditional skips out of 574 tests. The migration readiness and group activity cases completed in 8.70 s and 3.05 s with their original 120 s and 60 s limits. Serial isolated execution removed the previous timeouts. The original cause was not proven. All nine conditional cases passed separately using disposable fixtures, including RLS, geography, catalog, contributions, nationwide staging, two retention cases, the social API smoke client and live routing. No Flutter device or emulator was launched.
- The unmodified live routing and Swagger suite passed **15/15** in 63.49 s under QEMU with a temporary six-CPU router ceiling. Both members saw the same four results with distinct 3.977 km and 221.752 km car estimates. **At the 1.85 CPU deployment ceiling, 14/15 passed.** Concurrent cross-region preview failed at line 307 and a warm repeat returned no available options at line 296. The 1.85 CPU setting was restored and verified. A passing native run at the deployment limits is required before promotion.

## Performance and capacity

The historical latency column was measured on AMD64. The split column used emulated ARM64 servers from a Windows client, a local disposable database and an additional loopback relay for routing. The Smart Meetup rows use Windows TypeScript Swagger fixtures separately. The samples do not support an inference about native ARM speed. Values in milliseconds use medians and nearest-rank p95.

| Operation | Combined median | Split median | Split p95 | Split n |
|---|---:|---:|---:|---:|
| API live | 2.94 | 8.18 | 29.14 | 20 |
| Places | 5.32 | 21.29 | 57.15 | 20 |
| Cairo–Giza route | 21.88 | 171.78 | 236.55 | 20 |
| Matrix | 14.57 | 142.12 | 173.04 | 20 |
| Ten-minute polygon | 580.28 | 6,319.90 | 7,460.80 | 5 |
| Smart Meetup calculation | 422.86 | 508.36 | 1,489.90 | 11 |

- Four expected HTTP 409 responses were excluded from Smart Meetup. Median rose 20.2% in this small local fixture. Its test client and database do not isolate the effect of the Docker network. Repeat against identical seeded fixtures on native staging.
- First/second requests after starting the initial two-worker split router took 7,985/212 ms for a route, 209/197 for a local matrix, 5,117/5,587 for a contour and 1,133/812 for Alexandria–Giza matrix. The OS cache was not evicted. On that build emulated in-container client medians were 104.95 ms live and 252.98 route. Moving the load generator to Windows yielded 6.52 and 152.43. Client emulation contributes materially. The server also remained slower than the AMD64 baseline.
- With two workers, long matrix calls queued status checks. Four improved the first comparisons but requests still queued. Six let status through during long requests. The concurrent cross-region route still took about 5.7 s against a 4 s deadline with CPU throttling. Extra CPU under emulation resolved the test. Some slow costing requests returned 504. No product deadlines, results or test assertions were weakened. Verify native tail latency, memory and failure rates under mixed traffic.
- Baseline idle/peak was 209.2/572.7 MiB. The first pair idled at 480.14 MiB and 2.58% CPU. The final pair after live traffic idled at 1,463.58 MiB and 1.21%. The sampled peak was 1,556.06 MiB. Across 306 paired Docker stats samples including startup and tests, CPU averaged 151.19% and peaked at 271.42% (100% represents one core). Memory includes emulation, separate processes and retained routing state. The peak is a sampled lower bound. Blue-green overlap on the earlier pair sampled 1,319.1 MiB. Allow an extra 1,536 MiB plus disk for the incoming image and 2 GiB host reserve before overlap. The controller checks available memory, CPU load and 3 GiB free Docker storage.
- Router network counters reached 88 kB in and 2.21 MB out, API 271 kB in and 469 kB out over a longer lifetime. These include local probes. There was no WAN load test. Allow TLS ingress, restricted SSH and outbound provider access. The graph requires 822,684,315 bytes plus a copy for backup and space for staging. Image archives add approximately 232 MB per pair before extraction.

## Final artifacts and cleanup

Both images report linux/arm64 and UID/GID 1000. The values below are Docker Desktop manifest digests. Use a separately verified registry digest for any future hosted release.

| Local reference | Bytes | Local digest | Trivy high / critical |
|---|---:|---|---|
| `yalla5roga-backend:production` | 822,803,167 | `sha256:4583b986e044db2719c8d80b7f4ff6d2b1e55d05da9b39b21176a12c616d3f4b` | 0 / 0 |
| `yalla5roga-valhalla:production` | 278,262,903 | `sha256:fa967a4b69b849856581015a24bf25973f96d806f6efd1a004591c5a4a18ca3d` | 0 / 0 |

- Raw sum 1,101,066,070 bytes. Docker reports 147.5 MB shared between them and 953.5 MB unique in total, close to the previous combined ARM64 image at 952,636,583 bytes. Independent replacement is the benefit. There is no measured size saving over one combined ARM64 image.
- Buildx timings with reused artifacts were 257.56 s on the initial backend and 130.82 s on the corrected build including JSON assets, excluding host TypeScript compilation. Router build took 683.78 s initially, then 74.02 and 26.06 s on cached revisions. No graph or Valhalla compilation occurred.
- Trivy 0.77.0 scanned saved ARM64 archives offline using the 20 December database. This covers detected packages and the specified severities. It cannot rule out flaws in standalone C++ binaries, runtime logic or future advisories.
- The backend confirmed socket cleanup, database disconnect and zero failed cleanup tasks. Both services exited 0. All temporary fixtures and the three previously stopped PostGIS containers were removed without volume deletion. The two required networks and the default Docker networks remain. No unrelated live service was interrupted.

| Docker Desktop | Before split | Immediately before cleanup | After |
|---|---:|---:|---:|
| Unique image IDs | 17 | 21 | 2 |
| Image disk usage | 12.85 GB | 13.66 GB | 953.5 MB |
| Image reclaimable | 11.68 GB | 11.45 GB | 806 MB |
| Containers | 3 stopped | 5 running, 4 stopped | 0 |
| Volumes | 7 / 1.222 GB | 7 / 1.222 GB | 7 / 1.222 GB |
| Build cache total | 5.139 GB | 5.968 GB | 953.9 MB |
| Build cache private | 0 B | 14.09 MB | 0 B |

Docker image usage fell by approximately 11.90 GB from the initial inventory and 12.71 GB from the pre-cleanup measurement. The scoped BuildKit cleanup reported 5.014 GB after obsolete image removal made layers private. Do not add that figure to the image reduction. All remaining cache records are shared. Docker Desktop virtual disk compaction and physical host free space were not measured. The external backup archives consume 3,765,654,016 bytes in addition to the preserved graph backup.

The private evidence directory is `.vps-20261220/split` outside Git. It contains the original inventory, verification logs, per-image vulnerability reports, time series, final inventory and recovery bundles. Image exports were checked against embedded blob hashes and manifest entries. The four original PostgreSQL data directory exports were checked against their source files and checksummed. A full PostgreSQL application restore was not run. Restore the physical copies only on a compatible isolated server. All archive hashes and the external graph's five pinned hashes were rechecked before removal. The [runbook](../../VPS_DEPLOYMENT.md) identifies the final router archive and the native concurrency check.

## Changed deployment surface

- After the live rehearsal, the controller was adjusted to retain the incoming recovery image while rotating tags. A simulated two-image tag swap passed. The native concurrency checker passed simulated success and failure cases. Neither follow-up check used Oracle. Shell syntax, Compose configuration, both workflow YAML files and scoped whitespace checks passed locally.
- Packaging and runtime include `Dockerfile`, `Dockerfile.valhalla`, `.dockerignore`, `.gitattributes`, `scripts/build-production.mjs`, `scripts/container/`, `backend/src/server.ts` and `backend/scripts/valhalla-graph.py`.
- Deployment includes `deploy/compose.production.yaml`, the explicit device target, `deploy/vps/` and the two `.github/workflows/production-*.yml` files. The previous combined workflow is superseded.
- The operator guide, deployment and local-run notes, architecture decisions and this audit describe the split release. The earlier checkpoint below is retained solely for its measurements and prior recovery evidence.

---

# Historical combined checkpoint, superseded

Do not use the following historical deployment or cleanup instructions for the split release.


**Hold production promotion.** [Operator commands](../../VPS_DEPLOYMENT.md). The evidence is from Windows Docker Desktop with Linux containers. No release has been authorized on Oracle or GHCR. The checkout started at `003596f681b70c3b2eb6a4d040d613611e509df6` with concurrent uncommitted catalog, schema, Flutter and test work. A SHA alone cannot reproduce this local candidate. In particular the translations and branches migrations must accompany the corresponding API changes in the reviewed release.

## Architecture and security review

| Area | Observation and control |
| --- | --- |
| Packaging | The earlier default image already included both processes but unconditionally loaded device settings. Production now uses a read-only file and the existing production validators. The device override explicitly selects development. A staged context avoids traversing private import workspaces on Windows. |
| Native code | The target Linux builder generates the Prisma library, compiles TypeScript and installs production dependencies using the frozen lockfile and the [pnpm version pinned for the backend](../../backend/package.json). The generated client and production install are separate. The optional Prisma CLI and TypeScript peer edges are removed before copying the dependency tree. The maintained Ubuntu runtime uses binaries from the pinned Valhalla image and distro libraries. |
| Process ownership | Docker init, supervisor, one API and one routing engine. No clustering or duplicate worker pools. Startup requires Valhalla status with the expected version and a loaded graph. Startup failures close the application. An exited router is retried independently. SIGTERM drains realtime, HTTP, jobs and Prisma before stopping Valhalla. |
| API boundary | Existing Firebase session and revocation checks, resource authorization, App Check, account rooms, webhook signature checks and consent policies remain in place. Production Swagger and mock storage routes stay disabled. The development OpenAPI endpoint is used for fixtures. Only host Nginx faces the network. The bridge gateway is the sole trusted proxy. |
| Database | No automatic migrations. Runtime compares the required V2 migration list and tombstone prerequisites. Host deployment additionally compares the packaged directory list with the ledger, including unexpected and failed migrations. A long-lived Prisma pool and direct listener preserve transaction, lock and LISTEN semantics. |
| State and privacy | API and router share the container trust boundary. Use a restricted runtime role, no migration secret, no Docker socket, no added capabilities, no writable graph mount, and no credential injection into build layers. Pino filters fields and the supervisor suppresses raw routing request logs. Docker rotates JSON logs. Back up provider credentials separately. |
| Health | Process liveness stays independent of database readiness. Docker combines API readiness with graph status. A deployment additionally probes a live route and matrix, then all graph profiles. Check job failure flags and listener state through protected monitoring. A persistent hang needs operational intervention. |
| Capacity | No synthetic CPU or memory caps were imposed. PostgreSQL, Firebase, storage and delivery remain external in production. Staging on actual Ampere hardware must measure page faults, concurrency, route latency and working set before sizing. |
| Other deployment files | Device Compose and separate routing Compose remain necessary for local backend development and graph maintenance. The logging overlay is redundant for this deployment. The legacy migration and API-only targets remain for separate security and operator workflows. Old private Caddy and monitoring bundles are outside the application deployment. |
| Catalog operations | The online image excludes OSM and Overture acquisition tools, raw datasets and virtual environments. An operator must use the existing catalog workflow for acquisitions. A curator sync requiring local Python acquisition is not a verified production capability of this image. |

## Routing preservation

The only active graph was in external volume `yalla5roga-routing-device_routing_graph`, release `egypt-phase53-verification`. Valhalla reports **3.9.3**. Active pointer, manifest, tile archive and both SQLite files total **822,684,315 bytes**. The tile archive alone is **692,326,400 bytes**. The manifest records a source PBF digest, not a digest of the tile archive. All five files matched the December 13 artifact checksums and the independent copy under `.vps-20261220/graphs` outside Git. [Pinned checksums](../../deploy/vps/egypt.sha256).

Before packaging, the supplied graph returned 3.781 km for Cairo–Giza by car and 221.752 km for Alexandria–Giza. Routes and matrices worked for auto, motorcycle, pedestrian, bicycle, motor scooter and taxi. Expansion and isochrone returned data. No transit tiles were present. No routing dataset was built, downloaded or activated.

## Measurement baseline

Docker Desktop reported x86-64, eight logical CPUs, 6,135,906,304 bytes of VM memory and ARM64 emulation. Host D had 542.03 GiB free and C had 9.37 GiB free at inventory. The clean-room database used PostGIS 16-3.4, a tmpfs data directory and loopback-only published port. Only synthetic fixture accounts and provider responses were used. No Flutter device or emulator was started.

| Docker system df category | Before | Reclaimable before |
| --- | ---: | ---: |
| Images | 10.96 GB | 6.745 GB |
| Containers | 118.8 kB | 90.11 kB |
| Volumes | 1.222 GB | 48.1 MB |
| Build cache | 5.151 GB | 2.394 GB |

Seven pre-existing volumes were inspected. Four were anonymous, two were proxy state and one held routing data. All were protected. Older application release tags identified `20261211-c5b4183`. Docker Hub denied access to the old backend tag and anonymous GHCR retrieval was unavailable. A local tag or offline export cannot prove registry recoverability. Preserve rollback assets until exact registry retrieval succeeds. Shared PostgreSQL, monitoring, proxy, demo and other unowned resources are outside cleanup scope.

## Local validation on 20 December 2026

- PNPM type checking, the stricter TypeScript control-flow checks, frozen production builds, native bcrypt and sharp probes, Prisma generation and actual PostGIS access passed. This project has no configured ESLint suite. The clean fixture applied 28 migrations. The host Docker client encountered an inaccessible subdirectory in ignored `backend/.places-data`. An allowlisted context avoided walking the import workspace. Use [the local builder](../../scripts/build-production.mjs) here.
- The last serial full run reported 557 passes, zero failed assertions, two cancellations and nine opt-in skips in 1,676 seconds. V2 startup migration checks and group activity timed out during heavy concurrent host work. Both files then passed together on a fresh fixture, eight checks in 69.9 seconds. This is not a single green full run. An earlier run exposed stale brand-planning expectations and a missing branch delegate in the ingestion fixture. The test now checks verified identities and review of ambiguous evidence. Application brand policy was unchanged by that correction.
- Ran the opt-in cases separately with local fixtures. Catalog, curator media and imports, catalog and participation history, national staging, place evidence, reviewed geography and row security passed. The host Flutter social smoke passed on retry after a timeout. It exercised loopback HTTP, voting, attendance, messages and read state. No connected device was used.
- The warmed routing and Swagger run passed 15 checks. The Cairo–Giza car preview returned 164 points and 276.131 seconds. Two members saw the same four branches with distinct travel estimates of 3,977 m and 221,752 m. The full graph smoke returned all six matrix profiles, 686 expansion edges and one contour. No transit support was added.
- Direct requests to the compiled staging container returned 200 on liveness, readiness, public places and the Socket.IO polling handshake. Anonymous current user, groups, outings, notifications and metrics returned 401. Production OpenAPI returned 404. The authorized dependency probe reported the listener and jobs ready with no failed jobs. Authenticated flows, permissions, search, WhatsApp verification, delivery behavior and realtime were exercised in the isolated suites. Firebase identities, object storage and delivery used fixtures. No production records, credentials or real messages were needed.
- A missing graph caused startup to exit 1. During a forced router exit in the initial test build, API liveness stayed 200 while port 8002 refused connections. The supervisor recovered routing and the deep probe passed. The socket bound to IPv4 loopback only. The replacement read all five unchanged SHA-256 values. The first restart exposed a 15-second forced stop during Valhalla's 28-second drain. The revised supervisor allows 35 seconds for routing after the API's 27 seconds, with 70 seconds in Compose.
- ARM64 startup under emulation exceeded the backend timeout twice during heavy disk activity. With contention removed it passed graph smoke and deep readiness. A cold Alexandria matrix request took 8,892 ms against a 4,000 ms timeout. Subsequent direct requests took 266, 79 and 50 ms. The operator check now warms the graph and requires a successful deep probe within three attempts. No client deadlines were relaxed. Measure cold and concurrent native traffic before promotion.

## Timings and working set

The following measurements use the security-patched AMD64 image before the final shutdown allowance adjustment. The test ran inside the container with read-only graph, loopback PostGIS and a simulated R2 bucket check. These are 20 sequential requests per path with median and nearest-rank p95. CPU is cgroup CPU time divided by elapsed time, with 100% representing one fully used core. Memory is the largest sampled cgroup usage less inactive file cache after a request. Both include the probe client. Warm endpoints and a synthetic catalog do not predict live Neon latency.

| Operation | Median ms | p95 ms | Sampled MiB | CPU % |
| --- | ---: | ---: | ---: | ---: |
| API liveness | 2.94 | 5.11 | 474.2 | 133.9 |
| Infrastructure with routing | 37.16 | 53.24 | 476.1 | 256.4 |
| Places | 5.32 | 25.87 | 477.3 | 47.9 |
| Car route | 21.88 | 46.11 | 483.5 | 123.0 |
| Matrix | 14.57 | 18.26 | 484.3 | 130.5 |
| Ten-minute isochrone | 580.28 | 730.66 | 572.7 | 104.5 |

Docker stats sampled 444.3 MiB and 0.42% CPU after graph smoke, then 209.2 MiB and 0.49% after a warm restart. Initial router and backend startup took 2,675 and 12,546 ms respectively. Warm restart took 589 and 2,553 ms. One successful emulated ARM64 start took 5,790 and 39,391 ms. These are sequential process timings.

Separately, the Windows TypeScript Swagger discovery test measured eleven successful Smart Meetup calculation responses through the final byte with a 422.86 ms median and 717.35 ms p95. Four expected 409s were excluded. This measures fixture behavior separately from the live graph checks. No comparable previous release load benchmark was available.

## Final image and release gates

Local index `yalla5roga:production` has digest `sha256:63cb979816a27a18916873f60e0a14f3e4cb3369b0441aa459f366c7fb428ecb`. A future GHCR build will have its own digest. Docker Desktop reports 1.89 GB on disk for both architectures together, including 405 MB content. A native host pulls its own platform.

| Final verification | Linux AMD64 | Linux ARM64 under emulation |
| --- | ---: | ---: |
| Platform bytes reported by Docker | 936,045,792 | 952,636,583 |
| Compressed content | 203 MB | 202 MB |
| Valhalla startup | 584 ms | 4,687 ms |
| API startup after routing | 2,019 ms | 27,484 ms |
| Graceful stop including Docker CLI | 29.77 s | 29.39 s |
| Failed API cleanup tasks | 0 | 0 |
| Trivy high or critical findings | 0 | 0 |

Both final builds passed readiness, six road profiles, matrices, expansion, isochrones and a second deep check. Both exited 0 without SIGKILL. The previous separate AMD64 backend and Valhalla reported 1,545,762,448 and 961,164,906 bytes respectively. Their arithmetic total is 2,506,927,354 bytes before shared-layer accounting. This compares packaging footprints and does not estimate reclaimed disk space.

The initial vulnerability scan flagged CVE-2026-150246 in inherited Ubuntu login and passwd packages. Both are now at `1:4.13+dfsg1-4ubuntu3.4`. Trivy 0.77.0 checked Ubuntu and Node packages on each rebuilt variant, using a single-platform archive to disambiguate ARM64. This result covers high and critical package findings in the local snapshot. Repeat scans on the release revision. It provides no assurance about unreported defects, lower-severity findings or code outside the scanner's coverage.

Shell syntax, production Compose rendering, workflow YAML parsing and an Nginx syntax check with temporary TLS material passed. These checks did not install anything on a VPS. The local application runs used the production image, read-only mounts, dropped capabilities, init and a disposable PostgreSQL network namespace with staging settings. Production host networking, SSH, UFW, real certificate issuance, authenticated provider calls, native Ampere resource use, GitHub-hosted jobs, GHCR pull and rollback remain unverified. Validate those on an approved staging host with the reviewed release and require a clean full CI run before promotion.

## Recovery and cleanup results

The Ubuntu runtime rehearsed import twice, backup and restoration to a fresh directory in temporary memory filesystems. The source volume was mounted read-only with networking disabled. All five restored checksums passed. The restored graph directory was mode 0755 with root-owned files at 0444. Keep the verified external backup. Do not prune the original volume even when Docker marks it unused.

| Docker system df category | After | Reclaimable after |
| --- | ---: | ---: |
| Images | 12.85 GB | 11.68 GB |
| Containers | 61.44 kB | 61.44 kB |
| Volumes | 1.222 GB | 870.8 MB |
| Build cache | 5.139 GB shared | 0 B private |

BuildKit reclaimed **6.716 GB** from the post-build inventory using an exact ID filter. The remaining 64 records share image layers. Docker reports zero private cache bytes. Image storage increased by 1.89 GB from the original inventory because the new multi-platform release coexists with retained rollback images. Counting images, volumes, container writes and only private cache gives approximately 14.58 GB before and 14.07 GB after. These estimates use rounded Docker counters and do not measure physical space returned by the Windows virtual disk.

Removed the four obsolete package-smoke and routing containers, seven empty project networks, temporary validation containers, the intermediate ARM tag, the retrievable upstream index reference and temporary scanner and build artifacts. No dangling images remained. All seven original volumes survived. The three remaining stopped PostGIS containers belong to separate audits and tests. No application or fixture is running locally after verification. The prior release remains protected until its registry retrieval can be demonstrated.
