# Self-hosted Valhalla routing

Smart Meetup uses the main Valhalla sidecar to calculate participant isochrones and time-distance matrices. The backend intersects the contours and filters the Database V2 catalog before ranking venues. The optional private exploration sidecar can provide bounded road-graph geometry to an authorized requester through the batch expansion API.

Yalla 5roga uses Valhalla **3.9.3**, pinned to the official multi-platform image digest. The build consumes the full Geofabrik Egypt OpenStreetMap extract and generates a road graph, administrative data and time zones. The graph includes Cairo, Giza and other Egyptian governorates. Routes can cross city and governorate boundaries wherever the OSM graph connects. Coverage at international extract edges depends on the source. [Pinned release](https://github.com/valhalla/valhalla/releases/tag/3.9.3) · [Official image](https://github.com/valhalla/valhalla/pkgs/container/valhalla/versions?filters%5Bversion_type%5D=tagged) · [Egypt extract](https://download.geofabrik.de/africa/egypt.html)

## First build and startup

Run from the repository root on a Linux Docker host, or use Docker Desktop with Linux containers for device testing. Use Docker Engine 28 or newer and the Compose plugin with `up --wait` support. The private bridge uses isolated gateway mode. Allow builder egress over HTTPS to Geofabrik and the GitHub release asset used by Valhalla's pinned time zone script. Docker pulls the engine from GHCR. All three sources are public and require no subscription. [Docker network isolation](https://docs.docker.com/engine/network/port-publishing/#gateway-modes) · [Pinned time zone build script](https://github.com/valhalla/valhalla/blob/3.9.3/scripts/valhalla_build_timezones)

```sh
docker compose -f backend/routing/compose.yml config --quiet
docker compose -f backend/routing/compose.yml pull valhalla
docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph build egypt-YYYYMMDD
docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph activate egypt-YYYYMMDD
docker compose -f backend/routing/compose.yml up -d --wait --wait-timeout 100 valhalla
docker compose -f backend/routing/compose.yml exec -T valhalla python3 /opt/yalla/valhalla-graph.py smoke
```

Replace `egypt-YYYYMMDD` with an operator-chosen unique ID. The build downloads the PBF and Geofabrik's MD5 over HTTPS, checks that they match, records SHA-256 and builds into a scratch directory in the named graph volume. It starts an isolated candidate on loopback and runs the full smoke suite. After the checks pass it publishes a release directory with the tile archive, databases and manifest. The service starts with the active graph mounted read-only. It only needs local graph data on subsequent starts. Keep the named volume across container replacements.

## Connect the backend

- **Production** uses the base Compose file and publishes no routing port. Attach only the existing API container to the `yalla5roga-routing_private` Docker network in its deployment configuration. Keep the API's existing ingress and outbound networks as well. For an existing container, `docker network connect yalla5roga-routing_private <api-container>` attaches it for that container's lifetime. Set `VALHALLA_BASE_URL=http://valhalla:8002` and enable routing through the existing production service environment. On a managed platform, provide an equivalent backend-only network and persistent volume. Verify that ingress and firewall rules give external clients no path to port 8002.
- **Device testing** can attach a containerized API to the private bridge using a separate Compose project. For the existing host-run device API, append `-f backend/routing/compose.device.yml` after the base file, use `-p yalla5roga-routing-device` on every Compose invocation, and configure `VALHALLA_BASE_URL=http://127.0.0.1:8002` in `.env.device`. The overlay publishes only on the Docker host's IPv4 loopback and expects the device backend to run on that host. The phone continues to use the backend's existing LAN address on port 3000.

Restart the API after changing its profile. Use the caller-only travel estimates and route preview endpoints and the public capabilities endpoint to validate integration. The Node API remains available when the optional router is down. Road-route failures use the preview's existing routing status.

### Backend settings

Set these through `.env.device`, `.env.production`, or the existing production environment injection. Keep them out of Flutter build defines. The backend logs only the setting name on invalid configuration.

| Setting | Default | Meaning |
| --- | --- | --- |
| `VALHALLA_ENABLED` | `false` | Opt in for this backend. |
| `VALHALLA_BASE_URL` | empty | Required when enabled. Use a private bare HTTP(S) origin with no credentials, query, or path. Supports loopback, private IPs, Compose names, and `.internal` or `.local` DNS names. |
| `VALHALLA_TIMEOUT_MS` | `4000` | End-to-end request timeout, including queue wait, retries and response reads. Range 100–20,000 ms. |
| `VALHALLA_ISOCHRONE_TIMEOUT_MS` | At least `12000` | Own timeout for isochrones with the same 100–20,000 ms range. The default is the greater of 12 seconds and `VALHALLA_TIMEOUT_MS`. |
| `VALHALLA_MAX_CONCURRENT_REQUESTS` | `4` | Range 1–16 active requests per backend adapter. Up to four times this number may wait and overflow fails fast. |
| `ROUTING_MATRIX_BATCH_SIZE` | `100` | Maximum source × target pairs per engine request, 1–2,500. |
| `ROUTING_CACHE_TTL_SECONDS` | `60` | Lifetime of scoped matrix measurements, road previews and road replay data in memory, 0–600 seconds. Zero disables TTL reuse. A preview context can expire sooner. |
| `ROUTING_EXPANSION_ENABLED` | `false` | Enable the internal backend expansion adapter. |
| `ROUTING_EXPANSION_BASE_URL` | empty | Private origin of the graph exploration sidecar. If unset, the API can still return authorized contours. |
| `ROUTING_EXPANSION_MAX_EDGES` | `5000` | Reject expansions above 1–20,000 features, as configured. |
| `ROUTING_EXPANSION_MAX_PAYLOAD_BYTES` | `1048576` | Cap the decoded response body at 1,024–4,194,304 bytes, as configured. |

The Valhalla process uses a service concurrency of two, a 20-second engine request timeout, and Compose CPU and memory limits. Its matrix configuration allows up to 2,500 origin × destination pairs and a 2,000 km straight-line service guard per pair for each road profile. The pinned isochrone defaults allow four contours per request, up to 120 minutes per contour, and one origin. Smart Meetup requests one contour from each participant at a time and sets the engine's denoising and generalization tolerances to zero. These are operational limits and users can search without entering a maximum travel time. [Pinned service limits](https://github.com/valhalla/valhalla/blob/3.9.3/scripts/valhalla_build_config)

The backend caps each isochrone response at 4 MiB and the full expansion round at 200,000 geometry positions. Other routing responses have a 2 MiB cap, with a separate limit for road replay. The adapter retries transient transport and upstream failures at most once within the same deadline. The shared queue honors cancellation and the operation deadline. The matrix returns an explicit status for each pair and preserves usable cells in a partial response. Missing measurements remain null and genuine zero-valued cells remain reachable. Whole-batch coverage or correlation errors use a bounded split recovery. Graph identity changes invalidate reuse. Matrix measurements live in bounded memory, keyed by a secret digest of the inputs and their authorization scope. The personal estimate endpoint only refreshes the caller's travel rows. Identical in-flight contour requests can share a result within their scope. Completed participant contours are excluded from the routing cache.

### Run optional graph-edge diagnostics

The optional `exploration` Compose profile opens the active Egypt graph read-only with one Valhalla worker, one CPU and a 768 MiB memory ceiling. The device overlay maps this diagnostic worker to `127.0.0.1:8003`. Recreate both services when activating a graph release if both were running.

```sh
docker compose -f backend/routing/compose.yml --profile exploration up -d --wait valhalla valhalla-expansion
docker compose -f backend/routing/compose.yml exec -T valhalla-expansion python3 /opt/yalla/valhalla-graph.py smoke-exploration
```

The diagnostic probes Valhalla's `/expansion` endpoint with `action: "isochrone"`, one origin and one one-minute contour. The Smart Meetup API returns the main router's permitted contour polygons for animation. [Pinned isochrone implementation](https://github.com/valhalla/valhalla/blob/3.9.3/src/thor/isochrone.cc) · [Pinned expansion serializer](https://github.com/valhalla/valhalla/blob/3.9.3/src/tyr/expansion_serializer.cc)

## Update and recover

1. Measure free disk and leave room for the active graph, rollback graph, build workspace and new release. Keep the service running on the old files while `graph build` downloads and checks a newer snapshot under a new ID. Compare the source checksum and resolved Geofabrik snapshot in the candidate output with the active manifest. If the build fails, retry after correcting the cause. The active pointer remains unchanged.
2. During a routing maintenance window, run `graph activate <new-id>` using the same Compose project. Activation atomically selects the verified release and records the previous ID. Existing service processes continue reading their opened release until restart. Recreate just the sidecar, wait for health, and run the smoke suite again. The API checks the engine version and tileset timestamp when it handles a routing request. A changed graph identity uses new cache keys.

```sh
docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph current
docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph activate <new-id>
docker compose -f backend/routing/compose.yml up -d --force-recreate --wait --wait-timeout 100 valhalla
docker compose -f backend/routing/compose.yml exec -T valhalla python3 /opt/yalla/valhalla-graph.py smoke
```

If exploration is enabled, include both workers in the force-recreate command and verify the replay worker before resuming traffic. Use the same sequence after a rollback.

```sh
docker compose -f backend/routing/compose.yml --profile exploration up -d --force-recreate --wait --wait-timeout 100 valhalla valhalla-expansion
docker compose -f backend/routing/compose.yml exec -T valhalla python3 /opt/yalla/valhalla-graph.py smoke
docker compose -f backend/routing/compose.yml exec -T valhalla-expansion python3 /opt/yalla/valhalla-graph.py smoke-exploration
```

3. If cutover fails, run `docker compose -f backend/routing/compose.yml run --rm -T --interactive=false graph rollback` once, then recreate the sidecar and repeat the smoke suite. Use `graph activate <known-good-id>` if you need a specific retained release. A host or volume loss requires restoring the graph volume from a verified snapshot or rebuilding and activating a new release. A Valhalla version change needs a candidate rebuilt with the new image and a retention plan for the old matching graph and image.
4. Use `graph prune <retired-id>` after checking the running release and retaining any required backup. The command refuses to remove the active and previous releases. Normal failures clean up scratch data. After a host interruption, check that no build is running before removing orphaned `.build-*` directories from this graph volume. Review road-data freshness on a schedule appropriate to the deployment. Each refresh costs an extract download and graph build. Routine restarts reuse the existing graph.

`graph current` returns the selected release ID, source fingerprint, artifact sizes and smoke results. `docker compose logs valhalla` with the routing Compose file prints which release was opened. The lightweight Docker health check requires a successful `/status`, the pinned version and a positive graph timestamp. The fuller `smoke` command checks that the graph can actually answer queries. Docker's restart policy covers process exits. An unhealthy but still-running service requires an operator or host health controller to recreate it.

## Pinned HTTP contracts

| API | Contract |
| --- | --- |
| `GET /status` | Returns a version and the graph artifact's Unix modification timestamp. A one-time `POST` with `{"verbose":true}` checks `has_tiles`, `has_admins` and `has_timezones`. |
| `POST /route` | Send `locations` as `{lat,lon}` objects, `costing` and `units: "kilometers"`. Success has `trip.status: 0`, `trip.summary.time` in seconds, `trip.summary.length` in km, and a polyline6 per leg. The backend converts the two-point request's leg to a GeoJSON `[longitude, latitude]` line. |
| `POST /sources_to_targets` | Send `sources`, `targets`, `costing`, `units: "kilometers"` and `verbose: false`. `sources_to_targets.distances` and `.durations` are source-major grids in km and seconds. Unreachable cells are null. |
| `POST /expansion` | Send `action: "route"` with route inputs, `dedupe: true` and `expansion_properties: ["distance", "duration"]`. Returns a GeoJSON FeatureCollection of LineStrings with accumulated meters and seconds on each edge. The upstream endpoint is beta. |
| `POST /isochrone` | Send one `locations` entry, `costing`, `contours: [{time: minutes}]`, `polygons: true`, `denoise: 0`, `generalize: 0` and `show_locations: false`. Returns a GeoJSON FeatureCollection with Polygon or MultiPolygon geometry. Preserve interior rings and every disconnected component. |

The backend maps `CAR`, `WALKING`, `BICYCLE`, `MOTORCYCLE`, `MOTOR_SCOOTER` and `TAXI` to `auto`, `pedestrian`, `bicycle`, `motorcycle`, `motor_scooter` and `taxi` respectively. Taxi costing measures in-vehicle routing. Pickup time, fares and ride-sharing dispatch are outside the estimate. The road-only graph build has no GTFS, live traffic or elevation feed. The adapter verifies transit tiles using verbose status and requires a metro segment in `multimodal` previews. Smart Meetup reports Metro as unsupported because the pinned matrix engine rejects multimodal costing even with transit tiles installed. Departure reminder scheduling remains a separate workflow. [Pinned matrix documentation](https://github.com/valhalla/valhalla/blob/3.9.3/docs/docs/api/matrix.md) · [Pinned contour serializer](https://github.com/valhalla/valhalla/blob/3.9.3/src/tyr/isochrone_serializer.cc)

## Hosting and measurements

The Compose service is sized to start at two vCPU and a 3 GiB container memory ceiling. For an initial single-host deployment alongside the existing API, budget four vCPU, 8 GiB RAM and at least 20 GiB of free SSD space as a planning estimate. The optional exploration worker has separate limits of one vCPU and 768 MiB. Allow space for Docker layers, the input extract, intermediate files and both retained graph releases. Measure simultaneous API and routing load before choosing production capacity. The graph build is a two-thread CPU and disk workload.

Valhalla is MIT licensed. The graph uses ODbL OpenStreetMap data and the required Egypt extract is publicly available. Phase 5 has no paid routing API, AI model API, recommendation service or optimization subscription. Budget separately for compute, storage, graph builds, bandwidth and the existing application services. The Phase 5 graph uses static road data. No traffic provider, GTFS feed or optional paid data dependency was introduced. [Valhalla license](https://github.com/valhalla/valhalla/blob/3.9.3/LICENSE.md) · [OpenStreetMap license and attribution](https://www.openstreetmap.org/copyright) · [Geofabrik Egypt extract](https://download.geofabrik.de/africa/egypt.html)

The manifest records input and retained artifact sizes, scratch bytes at archive packaging, largest build child peak RSS, and elapsed candidate build and smoke time. The following measurements are from one two-thread build on Docker 29.10.1 in Ubuntu WSL2. The dated source was `egypt-261128.osm.pbf`, resolved from Geofabrik on 29 November 2026. [Egypt extract](https://download.geofabrik.de/africa/egypt.html)

| Metric | Measured |
| --- | --- |
| Verified OSM input | 171.02 MiB |
| Persisted graph release | 784.57 MiB, including a 660.25 MiB tile archive |
| Linux amd64 image size reported by Docker | 642.91 MiB |
| Maximum sampled build workspace | 2.72 GiB, sampled roughly every 15 seconds |
| Build cgroup memory peak | 3.60 GiB, including file cache |
| Largest build child peak RSS | 2.43 GiB |
| Download, graph build and candidate verification | 398.2 seconds |
| Service cgroup memory peak during startup and smoke | 395.89 MiB, including file cache |

Use host disk and container memory metrics to measure peaks against future snapshots and application traffic. These observations describe the local build and smoke workload.

## Local verification

The Docker service started from the persisted release and passed health and verbose graph checks. Its production-shaped configuration published no host routing port. A peer on the private bridge reached `/status`, using an explicit private hostname mapping because Docker DNS did not resolve the service alias in the temporary WSL daemon. That daemon also lacked outbound container NAT, so the test build used WSL host egress with the candidate bound to loopback.

Using this snapshot, the Cairo–Giza car route returned 3.781 km and 276.131 seconds. Alexandria–Giza returned 221.752 km by car. The Cairo–Giza time-distance matrix returned 3.781 km and 276 seconds for the same car pair. Motorcycle, pedestrian, bicycle and motor-scooter routes passed. The pedestrian expansion returned 686 edges, and the one-minute isochrone returned a feature.

The compiled backend preview service decoded the Cairo–Giza response into a 164-point GeoJSON line. The matrix adapter also returned 872.412 km for Aswan–Giza and preserved a zero-distance diagonal cell. The expansion adapter accepted all 686 sample edges within its configured limits.

Activation rejected a missing release while the running service remained healthy. A second release ID using the same verified snapshot exercised activation and rollback. Docker reopened each selected graph from the volume and passed readiness without rebuilding.

The device overlay published only `127.0.0.1:8002` and returned `/status` from the WSL host.

Production networking, authenticated application requests and phone rendering require verification in the deployed environment.

### Swagger checks

In a disposable backend environment, open `/api-docs` and authorize with a test account. Use a group with two consenting members using the same mode and a third using a different mode. In each account’s **my-starting-location** operation, read the current policy versions, then submit an authorized point and the separate routing consent after reviewing the disclosure. Choose a governorate, calculate recommendations, and copy the returned calculation ID and input version into **getMyMeetupTravelEstimates**. Repeat with another authorized member and compare the cache timestamp. Only the requester’s rows should appear. Run **getMyMeetupRoute** for one listed venue to inspect its GeoJSON LineString. Check Metro with **getRoutingCapabilities** and the same estimates operation.

The repeatable contract test reads served OpenAPI and sends the corresponding HTTP requests. Set `YALLA_TEST_DATABASE_URL` to a migrated disposable loopback `yalla_test*` database. Optionally set `YALLA_TEST_VALHALLA_URL=http://127.0.0.1:8002` to forward the healthy route and matrix requests to a live sidecar from the HTTP fixture. The Swagger fixture keeps reproducible contours for its API and fault tests. The live composition test uses the real sidecar and PostGIS throughout. Without the sidecar setting, the routing adapter tests still run with controlled responses.

```sh
cd backend
pnpm exec tsx --test --import ./tests/support/isolated-database.ts tests/routing-swagger.test.ts tests/valhalla.test.ts tests/meetup-network-live.test.ts
```

The adapter suite verifies request shaping, concurrency, cancellation, retries, transportation mapping and partial results. With `YALLA_TEST_VALHALLA_URL` set to a private reachable 3.9.3 origin, the live test checks real Cairo and Giza polygons and matrix measurements for all six road profiles. Without the variables, the live and database checks are reported as skipped.

[Recorded Phase 5.3 verification](../audit/ROUTING_TRAVEL_ESTIMATES_VERIFICATION.md)

## Attribution and redistribution

Road data is **© OpenStreetMap contributors**, distributed under the ODbL 1.0, and obtained from Geofabrik. The app links to the ODbL notice on computed route previews. Keep the attribution with any graph distribution and comply with ODbL share-alike and access obligations when publicly using or distributing a derivative database. Preserve source provenance and license notices in any release or backup. The pinned time zone database derives from Timezone Boundary Builder, whose boundary data also uses ODbL. [OpenStreetMap copyright](https://www.openstreetmap.org/copyright) · [OSMF routing attribution guidance](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines#Routing_engines) · [Timezone Boundary Builder](https://github.com/evansiroky/timezone-boundary-builder)
