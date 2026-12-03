> **Historical.** Audit evidence for the recorded revision. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# Smart Meetup Phase 5 release readiness

**1 December 2026 (Cairo). Recommendation: NO-GO for public release.**

The local backend, disposable database and Egypt graph verified discovery and routing. The Smart Meetup branch history was cleaned and the six pending Neon migrations were deployed on 1 December 2026. Hosted and physical-device acceptance remain open for public release.

## Branch and Neon remediation

- The replacement commit `d21fd80` preserves the source changes from `0622719` and removes the database backup and catalog from the Smart Meetup branch history. The force-push used a lease pinned to the prior remote tip. The remote readback matched the replacement. The working copy's local backup files and uncommitted edits were preserved. GitHub caches and existing clones were outside this branch verification.
- A fresh read-only backup from the verified Neon project, branch, database and role produced an AES-256-GCM archive outside the repository with a Windows DPAPI-protected key. It recorded the Neon timestamp and WAL position. The disposable, password-protected PostgreSQL 18 restore used a no-swap RAM mount. All 57 table checksums matched after restoring 212,225 rows, and foreign keys and indexes were restored.
- Prisma rehearsed the exact six migration files in 92.9 seconds on the restored data. All 56 application tables retained their existing row identities. Prisma reported no schema difference on the rehearsal.
- The same six files applied to Neon in 17.4 seconds. The final ledger showed 41 applied, zero pending and no checksum mismatches, unexpected entries or failed migrations. Prisma reported no schema difference. Pre- and post-deployment row identities matched across all 56 existing application tables and 212,190 existing application rows. The readback found 7,790 venues assigned to Cairo and 3,827 to Giza, with zero unassigned.

## Integrated behavior

| Phase | Implementation and scope |
| --- | --- |
| 5.1 | Cairo (`EG-C`) and Giza (`EG-GZ`) are the seeded governorates. Active region IDs and the venue's assigned region control destination eligibility. The UI supports multiple governorates, optional categories, budget, minimum rating and opening hours. |
| 5.2 | The pinned self-hosted Valhalla 3.9.3 graph covers the Egypt extract. The backend uses the private routing network. Exploration uses a separately bounded worker when enabled. |
| 5.3 | Six road profiles use normalized seconds and meters from Valhalla. Exact route previews decode polyline6 into longitude–latitude GeoJSON and use the caller's authorized origin. Unsupported modes and failures carry typed statuses with null measurements. |
| 5.4–5.5 | Requester-scoped searches reserve at most one running batch. A batch commits up to 10 eligible venues and each search commits up to 50 unique IDs. A short batch can continue. Cancellation or a worker failure preserves committed work. A routing outage can still produce a valid venue batch. |
| 5.6–5.7 | Flutter supports Quick Meetup owner and guest inputs, the current accepted roster for Group Smart Meetup, governorate filters, incremental pins, existing-pin selection, a caller-only route overlay and destination handoff. The road replay displays bounded connected segments and supports reduced motion and cancellation. |

Travel distance, duration and graph reachability have no role in catalog eligibility or rank. The server uses catalog filters and optional Bayesian rating and comparable-price priorities. Confirmed unreachable routes and router timeouts leave measurements empty. A participant can start outside all selected governorates.

Earlier committed incremental venues remain selectable within the current search after starting-location or transportation edits and after stored estimates expire. Exact calculation reads revalidate catalog eligibility. The result's outer `inputVersion` is current and the batch or calculation version identifies the original work. A route request uses the current version. A city or filter change supersedes the search.

## Database and access

- The six deployed migrations were `20261127000200_meetup_realtime`, `20261127000300_location_requests_departure_reminders`, `20261129000000_meetup_search_regions`, `20261129000100_add_road_transportation_modes`, `20261129000200_meetup_discovery_batches` and `20261129000300_meetup_incremental_search`. The integration added no new migration files.
- Venue assignments use coordinate containment and a foreign key to `search_regions`. The search, batch and ledger tables preserve request identity and atomic publication. PostgreSQL rejects duplicate venue positions and positions past 50. Reservation ownership and idempotency were exercised with concurrent requests. The existing cleanup job now expires searches and closes unfinished batches while retaining committed positions. Expired routing snapshots are cleared separately.
- REST and Socket.IO use verified Firebase identities. Current accepted membership or Quick Meetup ownership gates the session. Search IDs, exact discovery calculations, expansion and private stage events are scoped to the requester. Route geometry requires current location authorization and contextual routing consent. Group replay sees the caller's coarse starting area. Quick Meetup can also include owner-entered guest areas. Replay payloads omit participant identifiers, raw engine IDs and origin coordinates.
- Existing validation, the API's per-IP rate limit, session-level reservation, request timeouts, bounded candidate scanning, matrix batching, response limits and separate expansion concurrency bound this workload. Engine origins are backend settings, and client responses contain no engine origin or credentials. Runtime errors from these flows use safe status codes and search or batch IDs.

## Focused verification

- The backend suite passed 22 targeted checks. Served Swagger coverage included category and city constraints, budget, rating, 10-place results, partial and additional batches, 50 unique places, duplicate commands and competing cursors, cancellation, routing and replay failures, stale leases, private Socket.IO stages, unauthorized lookups, current-user routes and venue handoff.
- Express inventory registered 190 operations and Swagger documented 188. The remaining two are development media operations. TypeScript checks passed.
- The final incremental Swagger regression submitted an outing from the first batch after its estimate snapshot expired. The venue persisted and a retry returned the original outing.
- The combined Quick Meetup benchmark ran against both live Valhalla workers. A host and an Alexandria guest produced two replay networks. Cairo-only, Giza-only and mixed searches returned 10 venues each. The mixed search continued to 50 places across both regions and kept the first venue. An origin edit still allowed a route to that venue, and the resulting standalone outing persisted once across two submissions.
- Flutter analysis found no issues in `lib/features/smart_meetup`. The 18 focused tests passed. They cover moving leading points, shared-road state, reduced motion, cancellation, incremental pins, preserved selection and exact handoff, bilingual travel cards and the 50-place ceiling.
- An Android debug map probe built and the disposable Android 15 emulator booted. Flutter's APK install stalled, and a non-streaming ADB retry timed out. Native MapLibre frame timing, actual device tap handling and visual acceptance are pending.
- Real routing tests used the local Egypt graph and disposable fixture accounts. Firebase token verification was controlled in the harness. The parsed production Compose configuration publishes neither routing worker. Its device overlay binds both ports to loopback. Deployment and hosted sign-in were outside this execution environment.

## Performance measurements

The measurements came from a Windows/WSL2 workstation, disposable PostgreSQL with 120 catalog fixtures, two car origins and the real Egypt graph. One origin was in Alexandria. The final combined run polled every 200 ms and measured from the search command through terminal status and accumulated result readback. These are workstation samples from one small fixture.

| Measurement | Observed |
| --- | --- |
| Candidate selection | 10.7–21.2 ms per database-backed scan in the combined run. A first run measured 8.0–16.6 ms. |
| Backend travel matrix | 192–3,245 ms on the combined run's new pairs and 2.4–3.5 ms on cached lookups |
| Matrix batch comparison | On the same 20 pairs, the 100-pair setting used one engine request and took 324–395 ms cold. The 10-pair setting used two engine requests and took 413–440 ms cold. Both returned 20 reachable pairs in each run. |
| Matrix cache | All 20 pairs were reused in each controlled repeat with zero new engine matrix requests. In the combined run, two API repeat reads returned 10 caller estimates each in 64 ms and 58 ms, also with zero new engine pairs. These exact repeats had a 100% cell hit rate. |
| Initial search and result readback | 3,909 ms Cairo, 1,527 ms Giza, 803 ms Cairo and Giza. A warm mixed search finished in 299 ms. |
| Additional searches | 527, 1,440, 769 and 546 ms, ending at 50 unique venues |
| Accumulated result size | 61,786 bytes at 50 venues, including the HTTP JSON envelope |
| Real route | 3,781 m, 276.131 s and 164 GeoJSON points for the Cairo–Giza preview fixture |
| Egypt graph storage | 784.57 MiB for the active release, including the 660.25 MiB tile archive |
| Valhalla CPU and RAM | Short light-load sample peaked at 1.87% CPU and 362 MiB RAM for the main worker, and 0.12% CPU and 64.01 MiB for replay. Cgroup counters over the longer audit window recorded 101.97 and 36.45 CPU-seconds, and memory peaks of 454.0 and 112.65 MiB, respectively, including file cache. |
| Raw replay smoke | 35 pedestrian edges in 27 ms and 233 car edges in 163 ms from one Cairo point on the local worker |
| Replay display payload | 10,286 bytes including the API envelope for two car-origin networks and 144 edges. The six timed live expansion calls took 73–516 ms. A separate captured-response sample with car and pedestrian costing produced 6,038 bytes and 85 edges. |
| Flutter 50-pin preparation | On the host Flutter test engine, the production Dart code built and encoded 50 GeoJSON features in 0.249 ms median and 0.656 ms p95 over 200 measured iterations. The synthetic source was 10,949 bytes. Native platform-view rendering and frame pacing are pending. |

Keep the 100-pair matrix default. It avoided a second engine call in the controlled comparison. Keep four main adapter slots, one replay slot, a 60-second cache TTL, 5,000 raw replay edges and a 1 MiB raw replay limit. The measured responses fit under the approximately 96 KiB display budget and the sample provides no basis for changing those bounds. Under host contention the replay hit its 3.5-second budget and returned empty while venue discovery continued.

## Infrastructure, costs and limitations

Use the existing long-lived Node API with Neon and a persistent graph volume. Start the main router with two vCPU and a 3 GiB memory ceiling. The optional replay worker has one vCPU and 768 MiB. The initial single-host estimate for the existing API plus routing is four vCPU, 8 GiB RAM and 20 GiB free SSD. Keep the active and previous graph artifacts and recreate both enabled workers after activation or rollback.

Valhalla is MIT licensed. The Egypt extract uses OpenStreetMap data under ODbL. Phase 5 has no paid routing, AI, recommendation or optimization subscription. Compute, storage, bandwidth and existing application services remain hosting costs. This graph uses static roads. Metro matrices, a usable metro itinerary, live traffic and taxi pickup or fares are outside this graph. No traffic or transit data subscription was introduced. [Valhalla license](https://github.com/valhalla/valhalla/blob/3.9.3/LICENSE.md) · [OpenStreetMap attribution](https://www.openstreetmap.org/copyright) · [Egypt extract](https://download.geofabrik.de/africa/egypt.html)

## Release blockers

1. Confirm the hosted API starts on the migrated schema, reaches both private workers and gives external and mobile clients no direct route to either.
2. Exercise actual Firebase sign-in, current membership, consent, Socket.IO, road animation, an authorized route and destination submission on a supported physical device.

## Modified files

- Backend behavior and Swagger in `backend/src/config/meetup-openapi.ts`, `backend/src/config/route-preview-openapi.ts`, `backend/src/repositories/meetups/meetup-session.repository.ts`, `backend/src/services/meetups/meetup-result-privacy.serializer.ts`, `backend/src/services/routing/road-network-expansion.service.ts`, `backend/src/usecases/meetups/{meetup-discovery,meetup-result}.usecases.ts` and `backend/src/usecases/routing/route-preview.usecases.ts`.
- Flutter wire compatibility in `flutter/lib/features/smart_meetup/data/models/meetup_discovery_model.dart`.
- Focused regression coverage in `backend/tests/{meetup-discovery-swagger,meetup-incremental-swagger,road-network-expansion}.test.ts`.
- Documentation in [API contracts](../API_CONTRACTS.md), [backend architecture](../BACKEND_ARCHITECTURE.md), [business logic](../BUSINESS_LOGIC.md), [database architecture](../DATABASE_ARCHITECTURE.md), [Flutter architecture](../FLUTTER_ARCHITECTURE.md), [system design](../SYSTEM_DESIGN.md), [environment configuration](../development/ENVIRONMENT_CONFIGURATION.md), [production deployment](../development/PRODUCTION_DEPLOYMENT.md) and [Valhalla routing](../development/VALHALLA_ROUTING.md). The discovery and replay sequence diagram was updated.
- The repository ignore rules now cover the local observability directory.
