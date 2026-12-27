# Routing performance and release decision

**Hold deployment, 20 December 2026.** The latest ARM64 builds carry the local `production` tags and the previous pair is in the verified rollback archives. Direct mixed traffic still fails under emulation. Native Ampere performance, spending entitlement and production migration approval are pending. The sections starting at “Where time goes” describe the previous checkpoint.

## Capacity follow-up

### Calculation scope and correctness

The incremental outing search checks membership and location consent before reuse. It serializes selection on the meetup session in PostgreSQL, including across slots. Its identity incorporates the geographic input fingerprint, routing preferences, participants and constraints, category and time filters, ranking version, graph and catalogue generation/revision. Unrelated title edits need no new location records. An explicit restart and a conflicting personal search stay separate. Sharing stores a fingerprint and uses existing search records. It does not create another location store. The synchronous API retains its legacy persisted-result rules and coalesces concurrent work in process. Its older saved snapshots do not have the same graph and catalogue guarantees as a fresh incremental start.

The existing Flutter Provider can poll status and fetch verified results again after reconnect. Authorized Socket.IO updates report stages for the shared search. Subscriber bookkeeping is process-local, so another backend slot or a reconnected client can miss intermediate events. Use the search ID and REST status as the recovery path. A disconnect does not cancel the shared job. Explicit cancellation remains owner-scoped. Only a completed batch supplies recommendations. The ten-member test checks one search and one geographic execution, equal ordered results and refusal of an outsider. This only proves equivalence for the tested inputs.

The geographic search retains exact PostGIS intersections and candidate eligibility. It does not force every search through a new contour filter. The existing 180-place bound, ten default recommendations and optional network shortlist remain. Network scoring uses batched matrices on the shortlist, with detailed routes deferred. Coordinates deduplicate exactly within compatible scopes. Batch dimensions reduce calls while retaining the old layout on ties. An oversized repeated contour can still be reused within a round. The shared contour cache has a 30 s lifetime, eight entries and a 12,000-point budget. The matrix cache has a 60 s lifetime and 4,096-cell budget. Graph, profile and request differences must miss. No approximate origin reuse, simplification or routing algorithm substitution was used.

The per-process queue reserves ordinary route capacity and limits bulk work, ages waiting requests, accounts for owner pressure, bounds waiting and handles expiration and aborts. A separate parent queue prevents jobs from holding the child slots they need. Two API slots get at most two concurrent provider operations each. The normal single-slot tradeoff is unused capacity. A third slot, external caller or abandoned server-side computation can exceed that planning bound. Adaptive concurrency is deferred until native service-time and CPU data exist.

### Host tests and catalogue

The **final clean serial run** covered 583 tests in 297.99 s with 574 passes, zero failures, zero cancellations and nine conditional skips. The first run before the gauge test passed 573 of 582. An intervening rerun during heavy host contention hit four test deadlines and incorrectly enabled the load-only rate override for the IP-limit test. A new disposable clone, ordinary limits and the original test deadlines produced the final result. Eight fixture-dependent checks passed separately on disposable databases, covering catalogue import, history/retention, nationwide data, contributions, geography, RLS and Flutter smoke coverage. The ninth was the live router case described below. External delivery was disabled.

Backend ranking timings below use host Node and local PostGIS with synthetic inputs, 11 samples per cell, one request at a time. Values are median / p95 in ms. The p99 equals the maximum and p95 at this sample size. All 15 ordered recommendation hashes matched the checkpoint. This is a regression comparison, not a relevance study.

| Candidates | 2 people | 4 | 8 | 10 | 20 |
|---|---:|---:|---:|---:|---:|
| 10 | 17.43 / 65.91 | 16.26 / 19.67 | 17.80 / 22.33 | 15.49 / 17.83 | 16.69 / 22.99 |
| 50 | 23.56 / 34.63 | 27.17 / 46.10 | 20.23 / 25.49 | 20.56 / 23.25 | 26.83 / 83.66 |
| 180 | 48.78 / 62.66 | 47.99 / 56.82 | 61.64 / 76.41 | 58.39 / 91.55 | 45.70 / 55.66 |

Read-only Neon inspection found 26,335 places in yalla5roga_database_v2. All matched the published, eligible and non-permanently-closed predicate. Two observed sessions are a snapshot. Production CPU, peak connections, plans and latency remain unknown. Place indexes used 14,942,208 bytes including a 1,384 KiB spatial index. Existing GiST, trigram GIN, normalized-name, status, area/category, brand/area, update cursor and revision indexes cover the reviewed filter paths. There is no new production index or DDL.

The following are **synthetic local** warm probe medians / p95 in ms over seven runs, including the current-size row. The distribution and machine load affect planner choices. These are spatial probes with bounded results, independent of routing.

| Generated places | Viewport | Meetup |
|---:|---:|---:|
| 26,335 | 4.74 / 7.26 | 13.25 / 17.27 |
| 50,000 | 6.37 / 10.27 | 18.51 / 20.41 |
| 100,000 | 2.48 / 2.89 | 10.49 / 16.43 |
| 300,000 | 6.09 / 9.38 | 20.02 / 27.80 |
| 500,000 | 7.11 / 14.48 | 54.22 / 62.19 |

Isolated EXPLAIN ANALYZE selected pilot_gist and, with the matching predicate, pilot_partial. At full eligibility the duplicate added 1,155,072 bytes at current size and 20,684,800 at 500k. Median SQL execution changed from 0.242 to 0.254 ms and 0.716 to 0.900 ms respectively. A selective synthetic control does not describe today's data. Recheck selectivity before adding write overhead. Neon was at 20261218000000_place_translations. Prisma deployed 20261218130000_catalog_branches only on a populated disposable copy, preserving 1,000 synthetic places with 500 brand links and zero mismatches. Production remains pending.

### Connections and mobile storage

Host fixture mode LOAD_SCENARIO=connections uses mock auth, ten active clients per step, 12 rounds spaced by 500 ms, search, viewport, groups, outings and isolated messages. Each step returned 100 HTTP 200 and 20 HTTP 201 responses. No observed dropped sockets, errors, throttles or timeouts in those 600 requests. Sampled RSS reached 181,927,936 bytes and process CPU including the client was 16.7–23.5% of one core.

| Connected | Active | HTTP/s | Median ms | p95 | p99 |
|---:|---:|---:|---:|---:|---:|
| 100 | 10 | 15.07 | 66.23 | 212.69 | 259.41 |
| 250 | 10 | 16.12 | 46.76 | 115.09 | 140.02 |
| 500 | 10 | 16.26 | 38.74 | 105.57 | 127.69 |
| 1,000 | 10 | 16.65 | 32.68 | 94.05 | 115.86 |
| 2,000 | 10 | 16.88 | 31.35 | 84.80 | 98.00 |

These short steps do not establish sustained capacity or socket stability during routing pressure. For a measured safe rate R unique calculations/s, one per 1, 5 or 15 minutes would support 60R, 300R or 900R active initiators if arrivals are even. For example 0.2/s would imply 12, 60 or 180 respectively. That rate is illustrative. Do not multiply by ten unless each cohort actually shares a calculation. No sustainable Oracle rate has been established.

Flutter host checks passed 58 tests and static analysis. The 96 MiB public cache checks SQLite page and free-page counts, evicts automatic viewport rows by indexed recency in 256-row chunks toward 90%, invalidates coverage and attempts compaction. Manual downloads and private data take precedence. The limit is soft and excludes temporary files. A 310-row fixture with an intentionally tiny 1 MiB budget fell from 2,043,904 to 466,944 bytes. Paired writes took 1,318 ms on the repeat run. This measures local persistence only. Retained areas remain available offline. Evicted coverage must refresh on reconnect. Online discovery, clustering, debounce, delta refresh and search beyond local coverage remain separate from storage cleanup. No national download or routing graph is added. Device storage under 200 MB, mobile sync timing and real reconnect behavior remain unverified. No emulator or phone was used.

See [the per-case results](routing-benchmarks.csv), [the prior release rehearsal](VPS_PRODUCTION.md) and [the deployment runbook](../../VPS_DEPLOYMENT.md). The CSV records successes, errors, timeouts, reported throughput and first, median, p95 and p99 times. Failed requests count toward elapsed time and error rates. Latency percentiles cover successes only. A blank median means zero successes. Small samples characterize a lab run. With three observations the upper percentiles are the maximum.

### Router and application measurements

Warm Egypt graph 1797009142, Valhalla 3.9.3, six workers, QEMU Linux ARM64 on Docker Desktop. A Windows Python client used a temporary loopback TCP relay in the test API container. This adds overhead and differs from the native AMD64 control below. Three sequential car requests per case with no backend result cache. Durations in milliseconds. With three samples p99 equals p95. No native Oracle results exist.

| Direct operation | Prior QEMU median | Candidate median | Candidate p95 |
|---|---:|---:|---:|
| Cairo to Giza, 3.781 km | 166.00 | 124.19 | 133.33 |
| Cairo to pyramids, 16.167 km | 635.06 | 527.86 | 565.10 |
| Alexandria to Giza, 221.752 km | 790.02 | 809.56 | 1,271.20 |
| Local 1×1 | 99.71 | 106.86 | 124.21 |
| Intercity 1×1 | 556.14 | 475.25 | 498.64 |
| Default Cairo 10 min | 4,961.63 | 4,711.79 | 5,596.08 |
| Exact Cairo 10 min | 5,417.46 | 4,453.37 | 4,663.65 |

Exact geometry returned 217,717 bytes with stable hash c1bc1d07cf339327. An earlier run inside emulation during host contention took 8,234.94 ms median for the same exact contour. Do not infer a durable first-request speedup from the quieter run. Host TypeScript against the candidate router issued one contour request across five calls, first 5,476.59 ms and median 25.41 ms including graph checks. Six of seven preview and matrix calls per case avoided recomputation. The 2, 4, 8, 10 and 20 source by one target cases each needed one batch, first 205, 197, 273, 294 and 613 ms, with medians of 5.49–7.55 ms. The preview took 3,095 ms first and 7.40 ms median.

Local route / matrix medians in ms for the same endpoints were pedestrian 95 / 317, bicycle 132 / 238, motorcycle 189 / 137, taxi 201 / 108 and scooter 137 / 106. Both single cross-region pedestrian and bicycle matrices missed four seconds. The seven-way direct stress failed the first round on both of these matrices and both car routes. Local and intercity car matrices and status succeeded. The six-profile, 15-minute live regression first missed a motorcycle contour deadline under contention, then passed all 14 Valhalla tests on an unchanged rerun in 27.05 s.

Direct mixed traffic combines a three-minute exact Cairo contour, two local matrices, an urban car route and an intercity car route. Deadlines were 4 s for route and matrix and 12 s for contour. The width 1, 5, 10 and 20 runs delivered 5/5, 5/5, 8/10 and **2/20** compared with 13/20 at the previous checkpoint. Successful throughput was 1.65, 1.78, 0.95 and 0.17/s. All misses were timeouts. Route and matrix only bursts returned 3/3, 5/5, 6/10 and 6/20. Unbounded direct traffic remains unsafe.

In the first ARM64 API build, check-queue.mjs used the same five-operation cycle with one owner, a fresh application cache at each width, a warm graph, then immediate repeats. A cold status probe during startup failed before the measured sequence. The following table measures requests sharing work, with the median / p95 / p99 for successes only.

| Width | Cold successes | Cold ms | Repeat successes | Repeat ms |
|---:|---:|---:|---:|---:|
| 1 | 1 | 5,365 / 5,365 / 5,365 | 1 | 294 / 294 / 294 |
| 2 | 2 | 2,894 / 3,033 / 3,033 | 2 | 66 / 97 / 97 |
| 5 | 3 | 2,063 / 4,357 / 4,357 | 5 | 150 / 330 / 330 |
| 10 | 10 | 2,789 / 2,903 / 2,903 | 10 | 91 / 200 / 200 |
| 20 | 20 | 2,994 / 3,091 / 3,102 | 20 | 101 / 288 / 293 |
| 50 | 50 | 3,185 / 3,294 / 3,296 | 50 | 291 / 713 / 718 |

Of 88 calls per state, 86 cold and 88 repeated succeeded. Two matrix callers failed in the five-wide round and the repeat requested the matrix again. At width 50, four expensive calls plus four status checks served the first burst in 3.30 s. The repeat needed two status checks in 0.72 s. These are shared requests, not 50 unique calculations. Hits / joins / misses were 19 / 13 / 6 for contours and 33 / 31 / 6 for matrices. Mean queue wait / execution in ms were 0.65 / 2,493 for contours, 2,080 / 646 for matrices and 106 / 562 for routes. One bulk slot protects ordinary routes but matrices can still wait behind contours. The corrected build separates provider and parent queue gauges.

### Corrected image and throughput

The final API image served 157 Swagger paths in the isolated harness. Its production listener returned 404 for the documentation and 200 for readiness. A separate loopback test process inside the same image substituted Firebase token verification. Storage was stubbed and the data was synthetic. Ten simultaneous authorized POSTs for the same outing, ten distinct origins and 50 candidate places produced one search, one geographic execution, ten matching ordered top tens and a 403 for an outsider. Missing credentials returned 401. A two-token discovery burst returned 429 with Retry-After on the third request. One authenticated WebSocket joined the meetup and received seven stages from search start through one completion. REST polling observed four stages. Completion took 21.72 s including polling under QEMU. The prior image run took 25.00 s. These two observations cannot establish a latency distribution.

On the corrected image, the same mixed cache probe produced **80/88 cold and 88/88 repeat** successes. Cold width 1, 2, 5, 10, 20 and 50 returned 1, 1, 2, 6, 20 and 50 successes respectively. Four underlying deadline events affected multiple callers. At width 50 the cold median / p95 / p99 were 3,299 / 3,334 / 3,338 ms and repeat times were 78 / 357 / 362 ms. Four distinct computations served the cold burst. The repeat sent only two status checks. Of 38 contour lookups, 19 hit, 13 joined and six missed. Of 70 matrix lookups, 28 hit, 34 joined and eight missed. Mean queue wait / execution in ms were 0.8 / 3,632 for contours, 1,843 / 291 for matrices and 240 / 1,212 for routes. The sampled active and waiting gauges returned to zero. The API cgroup peaked at 761,786,368 bytes with zero OOM kills. Both API and router exited 0 on shutdown. Restarting only the router preserved the API start time, passed all five graph checks and restored deep API, infrastructure and router checks. No deadline was extended to obtain these results.

The host synchronous Swagger calculation fixture returned 11 successes and four intentional conflicts. Median / p95 / p99 were 444 / 727 / 727 ms, previously 297 / 846 / 846. The separate host geographic test below varied the exact origin set on every request for ten people, 50 synthetic Cairo places, ten recommendations, one local PostGIS transaction per search and network ranking disabled. Each step used scheduled arrivals for 30 seconds. The benchmark includes client scheduling delay. It excludes HTTP, identity verification, durable search writes, fan-out, real Neon latency and Valhalla.

| Offered/s | Successes | Completed/s | Median / p95 / p99 ms | Node CPU, one core | Peak in flight |
|---:|---:|---:|---:|---:|---:|
| 5 | 150 | 5.00 | 37.91 / 60.77 / 132.26 | 8.5% | 1 |
| 10 | 300 | 10.00 | 42.72 / 85.64 / 253.60 | 13.3% | 4 |
| 20 | 600 | 20.00 | 42.53 / 62.88 / 76.04 | 26.9% | 3 |
| 30 | 900 | 29.97 | 34.92 / 55.32 / 75.79 | 36.0% | 4 |
| 40 | 1,200 | 39.99 | 35.39 / 62.95 / 107.42 | 57.2% | 8 |

No errors in 3,150 searches. Peak sampled RSS was 222,445,568 bytes and event-loop p99 reached 25.54 ms. Five active or idle fixture sessions were observed against a local server limit of 100. No temporary file bytes or deadlocks were recorded for the fixture database. This is the highest tested component rate only. Use a dedicated loopback yalla_test database seeded with 50 eligible synthetic cafes around 30.0444, 31.2357. From backend with YALLA_TEST_DATABASE_URL set, run the following on isolated staging.

```bash
NODE_ENV=test node --import tsx --import ./tests/support/isolated-database.ts scripts/benchmark-routing.ts --sustained
# Use a separate empty seeded fixture for connections.
LOAD_SCENARIO=connections node --import tsx scripts/run-local-load.ts
```

### Image provenance and gates

Buildx loaded one linux/arm64 manifest per candidate, offline. An isolated multistage context reused the verified production ARM64 runtime, matching locked modules and existing Valhalla binary. It copied the compiled TypeScript, current environment and health scripts, migrations, licenses, graph launcher and checksum list. It did not perform a fresh registry install. The module cleanup removed 9,959 files totalling 130,976,271 bytes. Checks matched compiled queue and search file hashes inside the standby. Trivy 0.77.0 scanned both final tar files with the checksum-verified 20 December vulnerability database. It reported no HIGH or CRITICAL findings across 95 Ubuntu and 358 Node packages in the backend and 142 Ubuntu packages in the router. This does not cover every bundled binary, lower severities or a production secrets audit.

| Candidate | Local manifest digest |
|---|---|
| yalla5roga-backend:production | sha256:624942a0074e24ab34c0bf919cb68db7e43b8771916e0cc26e2abc17a1771d03 |
| yalla5roga-valhalla:production | sha256:33b530851ee73d1ef643d21bf57339dfffc25eafefc21e833f7b0e6c453a6c40 |

The first API boot failed Prisma initialization. Retry succeeded but logged pool timeouts. The corrected green slot became healthy after 126 s including Compose work. Blue temporarily lost readiness and green's deep check returned 503 during contention. Both subsequently showed healthy. Blue held the worker lock alone, exited 0 on SIGTERM with zero failed cleanup tasks and green acquired the lock. The router start time was unchanged. This exercises container overlap only. It does not establish an uninterrupted Nginx handoff or automatic rollback on this build. The staging controller rehearsal below remains mandatory. A sampled router CPU was 180.51% and API 81.18% of one logical core on the emulation host. This can oversubscribe two cores. Router cgroup peak reached at least 1,719,980,032 bytes with zero OOM kills during the stress sequence. The new 3 GiB ceiling is headroom, not measured native demand.

### Inventory, recovery and release decision

Docker image ls, image inspect and system df verified exactly two Linux ARM64 manifests after the requested local cleanup. The backend uses 635,014,401 bytes and Valhalla uses 278,307,945 bytes. The backend is 187,788,766 bytes smaller than its predecessor. The previous local images were removed after SHA-256 verification of their archives and the latest build archives.

| Archived previous release | Bytes | Archived manifest digest |
|---|---:|---|
| recovery/backend.tar | 822,803,167 | sha256:4583b986e044db2719c8d80b7f4ff6d2b1e55d05da9b39b21176a12c616d3f4b |
| recovery/router6.tar | 278,262,903 | sha256:fa967a4b69b849856581015a24bf25973f96d806f6efd1a004591c5a4a18ca3d |

| Stage | Images | Docker image storage | Containers | Volumes |
|---|---:|---:|---:|---:|
| Start | 2 | 953.5 MB | 0 | 7 |
| Before test cleanup | 5 | 2.215 GB | 4 | 7 |
| After test cleanup | 4 | 1.589 GB | 0 | 7 |
| After previous image removal | 2 | 913.3 MB | 0 | 7 |

Docker reported 626.8 MB unique to the temporary PostGIS image and 33.02 MB removed from 13 selected unshared BuildKit records, about 660 MB of test storage released. Removing the previous pair released 675.3 MB in 11 newly unshared backend build records. The remaining 22 shared records showed zero reclaimable bytes. Their reported size overlaps image accounting. These are Docker storage figures. Separately, 2,213,669,668 bytes of scanner scratch files were removed from the host. The seven original volume names matched the saved inventory, with 1.222 GB reported. Both application networks remain. The graph was mounted read-only and the active pointer, manifest, tiles, admin and timezone checksums passed again on restart.

Private evidence is in .vps-20261220/split/capacity beside the GitHub tree. The candidate archives backend-final.tar and valhalla-candidate.tar have SHA-256 checks in final.sha256. Keep these separate from the verified rollback files in split/recovery and use the runbook to recover in an isolated context. Container differences were limited to injected files and runtime state. The disposable database was on tmpfs with no client sessions at retirement. Production records, environment files and backups were preserved.

**Retain the rollback archives and hold deployment.** Direct cross-region and cold mixed checks failed. The overlap lost readiness temporarily. Retest native ARM64 mixed traffic with connected clients, progressive delivery, worker handoff and a forced automatic rollback before promotion. Verify Neon headroom and authorize the pending branch migration separately. Optional matrix reranking remains disabled by default in the example environment because uncached performance is unresolved.

The [Oracle allowance](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm) would leave just 12 OCPU-hours and 72 GB-hours after a 31-day 2 OCPU / 12 GB month, assuming no other consumption. Boot and data volumes share the 200 GB budget. Neither tenancy usage and available A1 capacity nor [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) and runner eligibility were verified. No cloud resources were provisioned, workflows triggered, registry images published, paid services ordered or live deployments performed. No incremental charge was observed. No account billing audit was available.

## Where time goes

The following baseline sections preserve the measurements, release audit and image inventory from the preceding checkpoint. The capacity follow-up above supersedes their release status and resource limits.

The historic 580.28 ms AMD64 and 6,319.90 ms QEMU isochrones differ by 10.89×. The former combined container, probe placement, graph warmth, service limits and request mix changed. To isolate the engine, I ran Valhalla 3.9.3 on the same five-file Egypt release, epoch 1797009142, with a common Python HTTP client, persistent connections per thread and two logical CPUs. The AMD64 control used the archived native binary in an isolated WSL filesystem with a loopback relay. The ARM64 control used Docker Desktop emulation, a 1.85 CPU quota and a 2 GiB memory cap. Backend and database code do not participate in those direct requests.

| Direct operation | Historic AMD64 | Current native AMD64 | QEMU before | QEMU final trial |
|---|---:|---:|---:|---:|
| Urban car, 3.781 km | 21.88 | 47.67 | 383.29 | 166.00 |
| Medium car, 16.167 km | — | 192.38 | 1,307.44 | 635.06 |
| Intercity car, 221.752 km | — | 153.11 | 1,017.51 | 790.02 |
| Local 1×1 matrix | 14.57 | 59.18 | 150.69 | 99.71 |
| Intercity 1×1 matrix | — | 96.69 | 659.84 | 556.14 |
| Default ten-minute contour | 580.28 | 806.92 | 6,337.37 | 4,961.63 |
| Exact ten-minute contour | — | 845.31 | 5,193.72 | 5,417.46 |

Times are median milliseconds over three repeat requests per current core case. Historical cells are broad references from different probes. The first urban attempt after readiness took 184.91 ms on AMD64 and timed out at 4,011.83 ms on QEMU. The final trial was already warm when its first route took 193.73 ms. No kernel page cache was flushed. The current AMD64 control also differs from the historic baseline. The direct QEMU contour took 7.85× the current AMD64 time even with Express bypassed. CPU translation, VM scheduling, page faults, quotas and health probes are confounded. Their individual contributions require native hardware. The faster final default and slower exact contour do not establish a cold-path speedup.

### Engine decisions

- Keep the [3.9.3 route selector](https://github.com/valhalla/valhalla/blob/3.9.3/src/thor/route_action.cc) for A* and bidirectional A* where applicable. Use [matrix selection](https://github.com/valhalla/valhalla/blob/3.9.3/src/thor/matrix_action.cc) for many destinations and [Dijkstra expansion](https://github.com/valhalla/valhalla/blob/3.9.3/src/thor/dijkstras.cc) for contours. These are source-level dispatch rules. No per-request C++ trace was collected. Preserve candidate edges and correlation radii. Reusing a completed result also skips correlation. Caching snapped edges independently could change legal access, direction or costing.
- The default 10-minute contour had 19,058 response bytes. The exact request had 217,717. Corresponding polygon signatures matched across architectures. Retain one requested contour, zero denoise and generalization, the 120-minute validation ceiling and exact coordinates. No smaller search boundary, point rounding, clipping or new transport exclusions. A smaller response did not consistently mean a faster search.
- Six engine workers, a 128 MiB graph-reader cache setting and automatic matrix selection remain. The cache size does not cap all workers, mapped pages, heaps or QEMU memory. The standard car path uses CostMatrix. Small walking and bicycle matrices can use TimeDistanceMatrix. In the AMD64 forced CostMatrix trial, walking fell from 2,128 to 1,374 ms but its result signature changed and cycling rose from 1,284 to 2,153 ms. Reject that override. Forcing reserved memory release reduced sampled router working set peak to 1,588.4 MiB but raised the QEMU exact contour to 8,308 ms and lost all three 20×15 matrices. Reject it too. See [3.9.3 configuration](https://github.com/valhalla/valhalla/blob/3.9.3/scripts/valhalla_build_config).
- Candidate runtime bounds glibc arenas to two and shortens the router HTTP deadline from 20 to 15 seconds. A 12-second trial lost a legitimate contour. HTTP expiry may leave computation running. Retain four client calls in flight, 16 waiting, 4 s ordinary and 12 s contour time budgets including queueing, at most two attempts within a request budget and the 15 s overall matrix deadline. Node fetch reuses connections. No SLA improvement can be attributed to the allocator alone. Recheck both parameters on A1 before accepting them.

### Application changes and accuracy

The production discovery path consent-checks participants, computes a shared geographic radius and queries spatially indexed envelope candidates with exact distance checks. Transport ranking is opt-in. Forcing participant road polygons into default eligibility would exclude valid branches and change the shared result contract. Keep geographic eligibility, 180 candidates, batches of ten and 50 total. The opt-in route ranking step preselects at most 20 destinations and 300 pairs. Keep fallback on incomplete coverage and private, on-demand detailed previews. No full catalogue matrix, new streaming protocol or transit support.

- Cache only the numeric shared radius for identical authorized inputs, up to 128 entries for 30 seconds. Keep duplicate-person weights. Recheck authorization, filters and catalogue every time. Index duration cells by place and person. Select the next ranked result without repeatedly sorting remaining candidates. Across 2, 4, 8, 10 and 20 participants × 10, 50 and 180 eligible synthetic places, **all 15 ordered top-ten hashes matched** before and after, 11 repetitions per case. The 20×180 median went from 40.42 to 38.34 ms. The median of case medians went from 18.86 to 19.63 ms. No general speedup or real-world quality improvement is established.
- The isolated Swagger calculation client measured 11 HTTP 200 responses, four expected 409 conflicts and zero other responses. Successful median was 297.14 ms and p95/p99 were 845.56 ms. This is host Node plus local PostGIS, separate from the 422.86 ms old combined AMD64 benchmark. It does not measure native ARM64, Neon latency or a full catalogue.
- For authorized contour requests, reduce per-calculation parallelism from four to two. Coalesce simultaneous loads and keep at most eight successful exact results with at most 12,000 positions each, for 30 seconds. Return independent copies. Oversized results still work without cache admission. Key routing work by scope, exact points, graph version, requested time and costing profile. Retain process-local keys and fixed expiry on LRU hits. No coordinates are persisted. The pure geographic radius has no graph dependency.
- Deduplicate exact coordinate tuples even if object field order differs. Request only missing rectangular cells and fit tall, narrow batches inside the 100-cell budget. Keep 4,096 bounded matrix entries and a 60-second template TTL. Resolve foreground profiles before serializing long walking and cycling groups spanning at least one degree on either axis. This threshold only changes order. A slow group can still exhaust the shared deadline. Test every requested mode before release.

| Host TypeScript with QEMU engine | Before | After |
|---|---:|---:|
| Five identical exact contours, engine calls | 5 | 1 |
| First exact contour, ms | 7,434.12 | 7,198.01 |
| Median including first, ms | 5,916.07 | 25.53 |
| 20×1 matrix first call, ms | 1,278.48 | 610.95 |
| 20×1 matrix calls on first load | 2 | 1 |
| 20×1 median over seven requests, ms | 7.70 | 10.85 |

The observed hit fractions were 4/5 for eligible repeated contours and 6/7 for repeated previews and matrices. Status checks continued on cache hits. All seven result hashes matched before and after on each router. The AMD64 repeated contour median went from 621.53 to 11.38 ms, with a different experimental matrix setting on the second run. These are synthetic reuse rates. A unique first contour remains expensive.

## Pressure and failure analysis

The original application failure reproduced at the 1.85 CPU limit with one member missing car availability. The separate city and Alexandria estimates passed twice after ordering and router changes (3,977 m and 221,752 m). Both users saw the same four branches. Two slow costing calls in each run still returned non-JSON server errors. The unmodified seven-way direct probe bypasses application scheduling. It returned local matrix in 681 ms, intercity matrix in 3,226 ms and status in 388 ms. Both routes, walking and cycling timed out at four seconds. Even standalone intercity walking and cycling missed the QEMU deadline. This is a pending availability failure, despite the successful Swagger assertions.

| Mixed direct load | Success | Median ms | p95 ms | p99 ms | Successful requests/s |
|---|---:|---:|---:|---:|---:|
| AMD64, 20 | 20/20 | 430.62 | 977.66 | 1,012.84 | 19.33 |
| QEMU before, 20 | 13/20 | 3,558.89 | 8,525.35 | 8,525.35 | 1.52 |
| QEMU final, 1 | 5/5 | 152.48 | 2,265.32 | 2,265.32 | 1.51 |
| QEMU final, 5 | 5/5 | 769.22 | 5,955.05 | 5,955.05 | 0.84 |
| QEMU final, 10 | 10/10 | 1,014.87 | 4,471.71 | 4,471.71 | 2.23 |
| QEMU final, 20 | 13/20 | 1,826.55 | 11,795.41 | 11,795.41 | 1.08 |

Mixed load combines a three-minute exact polygon, two local matrices and local and long routes. The final 20-way burst without contours also timed out 9/20 times. Throughput and tails deteriorated even though the median for completed mixed calls fell. No promotion on the basis of those medians.

### Independent cgroup readings

MiB, median / high sample. Each interval includes periodic health work. Both services were restricted to the same two logical CPUs. CPU is average / highest sampled percent of one core. Cgroup v2 working set is current minus inactive file pages. File is the cgroup filesystem cache including active pages. Summed process RSS counts shared mappings repeatedly and includes emulation. It can exceed the cgroup cap. Do not add these columns together.

| Interval | RSS sum | Working set | File | Anonymous | CPU % |
|---|---:|---:|---:|---:|---:|
| API before | 177.2 / 467.8 | 253.9 / 416.1 | 104.3 / 120.8 | 149.9 / 360.3 | 21.11 / 85.98 |
| Router before | 2,248.5 / 2,541.5 | 1,826.8 / 1,935.5 | 324.7 / 432.4 | 1,592.5 / 1,717.7 | 80.57 / 184.83 |
| API final | 355.0 / 568.0 | 325.9 / 481.6 | 61.5 / 61.5 | 279.9 / 433.9 | 25.88 / 86.30 |
| Router final | 3,296.9 / 3,410.9 | 1,858.1 / 1,951.2 | 325.5 / 366.8 | 1,686.6 / 1,781.3 | 99.72 / 185.43 |

Paired samples within one second gave combined working set median / peak of 2,071.1 / 2,256.2 MiB initially (187 pairs) and 2,187.2 / 2,409.7 MiB in the final core, load and cross-region interval (54 pairs). Different warm state and sampling windows prevent a causal comparison. Post-load Docker stats were 330.1 MiB API and 1.865 GiB router, at 0.93% and 5.36% CPU. These readings include retained state. The prior combined AMD64 idle / peak was 209.2 / 572.7 MiB. Earlier split QEMU post-traffic idle / peak was 1,463.58 / 1,556.06 MiB with a lighter workload. Router cgroup current reached 2,048.0 MiB before and 2,044.5 MiB in final samples. Its max events reached 4,594 and 66 respectively, with no OOM kills. The final interval recorded 9.67 seconds of API throttling and 2.90 seconds of router throttling. Evaluating working set alone would miss this pressure.

Two API slots on the existing image became ready together against disposable PostGIS with a stubbed bucket check. Standby health took 93.24 s on QEMU. Docker stats at overlap were 332.3 and 313.5 MiB for the slots plus 1.698 GiB for routing. The old owner stopped cleanly, the other acquired the worker lock and Valhalla ID, start time and restart count were unchanged at 114.54 s. This measured slot handoff, excluding image pull and Nginx traffic switching. No claim of uninterrupted client service.

## Previous release audit

- Latest checks passed TypeScript, shell syntax, Compose rendering, workflow YAML parsing, ten serial routing/ranking/Swagger regressions, 14 live router checks on QEMU, two cross-region Swagger reruns, the discovery Swagger test and a 15-test AMD64 live run. Groups overlap. The full backend suite and scans in the earlier checkpoint predate these changes. Repeat on final source and new images. The direct stress gate remains red.
- Local Docker still contains exactly `yalla5roga-backend:production` (822,803,167 bytes) and `yalla5roga-valhalla:production` (278,262,903 bytes), linux/arm64. Image IDs remain `4583b986e044` and `fa967a4b69b8`. No rebuild or prune. The names of all seven volumes matched the saved inventory. All five Egypt hashes passed again, covering 822,684,315 bytes. Recovery archives were left untouched. The temporary WSL test tree at `/tmp/yalla-perf-1220` retains about 1.6 GiB including a separate graph copy. The temporary database and lab processes are stopped.
- The backend audit found no Valhalla runtime, compiler toolchain or checked development tool packages. There is one ARM64 OpenSSL 3 Prisma native engine. Redundant assets exist, including 88.65 MB of maps and 39.26 MB of TypeScript declarations. The proposed build removes metadata in a dependency stage before final COPY. A disposable writable layer removed 9,959 files (130,976,271 bytes) and passed dependency loads, Sharp and offline Prisma startup. Vendor WASM assets remain for compatibility. This measures deleted file bytes only. Validate the final layer size, runtime and vulnerability scan after a separately approved build.
- Both pending migrations applied on an empty isolated PostGIS fixture. `20261218000000_place_translations` adds nullable fields and invalidates stale translations on identity changes. Rehearse edits where translated and fallback descriptions coincide. `20261218130000_catalog_branches` takes a SHARE ROW EXCLUSIVE lock with a five-second lock timeout, backfills brand assignments and adds uniqueness, foreign keys, sync triggers and grants. Check unmatched or duplicate assignments, runtime-role permissions, write blocking, restoration and ledger state on a populated disposable clone. Production migration state was not queried or changed.
- [OCI lists](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm) 1,500 A1 OCPU-hours, 9,000 GB-hours per month and 200 GB of shared block storage. Two OCPUs and 12 GB consume 1,488 and 8,928 hours of the respective allowances in a 31-day month. Verify home region, existing usage, eligible capacity, disk, egress and account spending restrictions first. Memory ceilings total 3,584 MiB steady and 5,120 MiB during overlap. CPU ceilings sum to 2.70 or 3.55, so both can saturate two cores. Keep the router scheduling weight reduced and the low-capacity replacement fallback. Native headroom is unverified.
- The independent workflows require public visibility and `YALLA_FREE_RUNNERS=verified`. Keep it unset. Confirm [standard runner availability](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), [Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions), [GHCR policy](https://docs.github.com/en/billing/concepts/product-billing/github-packages), graph source transfer terms and account limits. Backend fixture CI exercises bounded discovery. Router publishing requires a verified graph archive, smoke and core checks. Protected release and production approvals, restricted SSH and immutable digest promotion remain mandatory. No paid resources, publication or activation were used.

## Reproduce on an authorized native staging host

Use only a dedicated two-core ARM64 staging machine with no provider delivery, a disposable database, existing read-only graph and preloaded, independently reviewed image pair. First verify actual free headroom and obtain explicit approval. The production controller enforces the configured Neon identity. Never aim test migrations at that identity. Keep live secrets out of synthetic clients. Run from the staging checkout. The production Compose project name and installed configuration must match. Record the JSONL and version identifiers privately.

For initial process-cold routing, start just the router on an **inactive** isolated stack. This does not evict OS pages. Docker readiness and checksum reads can warm files. Compare first attempt separately from later requests.

```bash
set -euo pipefail
test "$(uname -m)" = aarch64
test "$(nproc)" = 2
dc() { sudo docker compose -f deploy/compose.production.yaml --profile '*' "$@"; }
test -z "$(dc ps -q)"
time dc up -d --no-build --no-deps --force-recreate --wait valhalla
router=$(dc ps -q valhalla)
ip=$(sudo docker inspect -f '{{(index .NetworkSettings.Networks "yalla5roga-routing-private").IPAddress}}' "$router")
python3 deploy/vps/benchmark.py --ip "$ip" --label native-arm64 --suite core --samples 10 | tee cold.jsonl
```

For the warm test, start from one healthy API slot and Valhalla on an approved staging installation as described in the [runbook](../../VPS_DEPLOYMENT.md). The sampler runs about six minutes by default. It records the host, image IDs, quotas, all five hashes, per-container cgroups, 43 workload rows and a direct cross-region stress probe. It fails on missing samples, request errors, a restart or a failed cross-region round. Repeat with more samples and increase TICKS for long runs. Require representative medians below 50 ms route, 100 ms matrix, 500 ms exact contour and 500 ms calculation, plus acceptable tails and zero unexplained errors. Evaluate these thresholds separately from the script exit status.

```bash
sudo env SAMPLES=10 TICKS=180 bash deploy/vps/benchmark-staging.sh isolated-staging
sudo env SAMPLES=100 TICKS=900 bash deploy/vps/benchmark-staging.sh isolated-staging
```

For the backend experiment use a dedicated benchmark account with a fresh, empty loopback PostGIS 16 database named `yalla_test_perf` on port 15489 and an isolated local role. Point a loopback-only SSH tunnel to the private router. Run the client on the ARM host for native application timing. A remote client adds tunnel latency. The checkout must have Node 24 and the [pnpm version pinned for the backend](../../backend/package.json). Set `HOST` to the authorized staging SSH alias. Set `ROUTER_IP` to the private bridge IP printed by `echo "$ip"` on staging. Leave the tunnel running in its own terminal. If SSH forwarding is disabled, use a local loopback relay on isolated staging only. Never change production SSH policy.

```bash
ssh -N -o ExitOnForwardFailure=yes -L "127.0.0.1:18002:$ROUTER_IP:8002" "$HOST"
```

Use an isolated shell with local PostgreSQL credentials supplied by the test account. The database must already exist. The following migration and seed commands are for that empty fixture only.

```bash
set -euo pipefail
cd backend
export YALLA_TEST_DATABASE_URL='postgresql://postgres@127.0.0.1:15489/yalla_test_perf?sslmode=disable'
export DATABASE_URL="$YALLA_TEST_DATABASE_URL" DIRECT_URL="$YALLA_TEST_DATABASE_URL"
export YALLA_TEST_VALHALLA_URL=http://127.0.0.1:18002
test "$(psql "$DATABASE_URL" -Atc 'SELECT current_database()')" = yalla_test_perf
test "$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM pg_tables WHERE schemaname='public' AND tablename<>'spatial_ref_sys'")" = 0
pnpm install --frozen-lockfile
pnpm exec prisma generate
pnpm exec prisma migrate deploy
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f ../database/03_seed_reference_data.sql
node --import tsx --import ./tests/support/isolated-database.ts scripts/benchmark-routing.ts --discovery
node --import tsx --import ./tests/support/isolated-database.ts scripts/benchmark-routing.ts --graph
node --import tsx --test --test-concurrency=1 --import ./tests/support/isolated-database.ts --import ./scripts/benchmark-calculation.mjs tests/meetup-discovery-swagger.test.ts tests/routing-swagger.test.ts tests/valhalla.test.ts tests/routing-performance.test.ts
```

Rehearse a same-image slot replacement only after staging approval, with sufficient free capacity, provider delivery disabled and isolated workers. Use the installed controller on the staging host. Run a synthetic authenticated Socket.IO client concurrently, capture disconnect and reconnect times, and check recovery and notification counts. If the selected port did not change the controller may have used controlled replacement. Do not count that as a successful blue-green exercise.

```bash
set -euo pipefail
cd /opt/yalla5roga
dc() { sudo docker compose -f compose.production.yaml --profile '*' "$@"; }
state() { sudo docker inspect -f '{{.Id}} {{.State.StartedAt}} {{.RestartCount}}' "$(dc ps -q valhalla)"; }
before=$(state)
slot=$(sudo cat /etc/nginx/yalla-upstream.inc)
sudo nginx -t
time sudo yalla5roga-restart backend
sudo yalla5roga-status
test "$(state)" = "$before"
test "$(sudo cat /etc/nginx/yalla-upstream.inc)" != "$slot"
curl -fsS http://127.0.0.1:3080/health/ready
```

Before promotion, rehearse a failed candidate and recovery on isolated staging. Confirm Nginx routes back to the old healthy slot and that the previous digest is retrievable. Repeat the cold and warm checks after any image, graph or quota change. Do not increase timeouts to make a failing workload pass.

### CSV run names

Rows beginning with capacity- belong to the follow-up. Core, profiles and load used the host relay to QEMU. Graph used the host application with the QEMU router. Queue used the corrected ARM64 backend image. For queue rows the failures are caller outcomes and timeout counts are blank because multiple callers can share one provider failure. Host rows are independent geographic rankings and width denotes peak in flight.

`amd64` and `arm64` identify the direct native AMD64 and emulated ARM64 controls. `clear` is the rejected emulated memory-release experiment, `cost` the AMD64 forced matrix trial. `core-final` and `load-final` are the emulated candidate router. `graph` and `q` use host TypeScript against the native AMD64 and emulated ARM64 routers respectively. `discovery` uses synthetic PostGIS places without transport ranking. The native ARM64 column remains unmeasured.
