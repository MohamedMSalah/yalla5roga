> **Historical.** Audit evidence for the recorded revision. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# Smart Meetup road exploration verification

The local Valhalla 3.9.3 expansion worker opened the existing Egypt graph with one service worker, one CPU and a 768 MiB memory limit. The probe requested a one-minute isochrone expansion at a public Cairo test point. The milliseconds below measure the engine HTTP request and response read on the test workstation.

| Costing | Returned edges | Edges with a returned predecessor sharing an endpoint | Time |
| --- | ---: | ---: | ---: |
| Pedestrian | 35 | 30 | 165 ms |
| Car | 233 | 231 | 600 ms |

The replay service processed additional live responses for two Cairo origins and an Alexandria origin. It produced 72, 72 and 13 road entries, respectively, with 30 shared edge occurrences and an 11,137 byte serialized payload. The Alexandria sample demonstrates that a starting point outside the destination governorate can seed exploration. Road identifiers in the response are local to the response. The stored Valhalla predecessor IDs and costs are used during preparation and omitted from that response.

The backend suite exercised served Swagger with an isolated PostgreSQL database and controlled routing dependencies. It covered requester-only access, the wrong batch fallback, committed venue order and count, cancellation, concurrent requests and preservation of earlier search results. The replay tests verified connected ordering with shuffled input, reversed road deduplication, separate origin authorization, cache scope and cancellation.

Flutter regression coverage exercises the staged road replay, two participant colors, shared-road styling state, moving leading points, cancellation, progressive pin arrival, preserved selection and the 50-place ceiling. The Android debug probe built successfully. The Pixel 6a emulator went offline during installation and remained unavailable after a cold start. Native rendering timings and Samsung A56 verification are pending.

The Neon ledger reported 35 applied migrations and six pending migrations. Restoring one trailing blank line in the locally tracked `20261127000100_meetup_results` SQL reproduced the exact recorded SHA-256. The read-only ledger check then reported zero mismatches, unexpected entries or failed migrations. The six pending SQL files ran after the 35-migration baseline on a disposable PostgreSQL 18 instance in 5.05 seconds. This rehearsal used repository migrations to build the database and measured the local workload.
