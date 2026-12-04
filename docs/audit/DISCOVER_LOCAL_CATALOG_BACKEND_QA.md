# Discover Local-First backend QA

Recorded 2026-12-04 on Windows with Node.js 24.11.0, pnpm 12.6.0, PostgreSQL 18.7 and PostGIS 3.7. All write-capable test fixtures used disposable loopback databases. The test preload discards ambient database and provider credentials. Firebase verification, notifications and transport boundaries use synthetic fixtures in the host suites.

## Baseline and gated execution

| Run | Passed | Failed | Cancelled | Skipped |
| --- | ---: | ---: | ---: | ---: |
| `pnpm test` before publisher changes and without an isolated DB | 454 | 0 | 0 | 47 |
| First full run with PostGIS and publisher tests in their red phase | 503 | 8 | 1 | 4 |
| First serial run on freshly migrated PostGIS | 511 | 2 | 0 | 4 |
| Second serial run on the reused PostGIS fixture | 512 | 1 | 0 | 4 |
| Final serial run on a new migrated and reference-seeded PostGIS fixture | 513 | 0 | 0 | 4 |
| Dedicated reviewed geography suite | 4 | 0 | 0 | 0 |
| Dedicated Flutter-to-Express V2 smoke, rerun after the Windows build lock cleared | 1 | 0 | 0 | 0 |
| Targeted rerun of the two serial run failures | 2 | 0 | 0 | 0 |

The no-DB baseline reproduced all historical skip names. The first DB-backed run enabled 43 of those tests. Three failures came from new publisher regressions intentionally run before their fix. Location privacy passed in a separate PostgreSQL test database after the shared run hit a geometry constraint. Smart Meetup discovery reproduced the existing 8-second SQL statement deadline in a separate database. Shared suite failures are recorded individually below.

The smoke starts a loopback Express server, loads Flutter's social adapters and verifies persisted ballot, RSVP, chat message and read receipt rows. The reviewed-geography fixture checks preview, atomic writes, stable IDs, curator names and database rollback. Device and hosted acceptance use their own release checks.

### Smart Meetup opening-hours query

After a repeatable HTTP 504 on a disposable database, PostgreSQL `EXPLAIN (ANALYZE, BUFFERS)` measured 179,764 ms of execution for a full `pg_timezone_names` scan on the Windows host. The default and explicit `Africa/Cairo` branches now use a direct PostgreSQL clock conversion. For an isolated probe containing both cases, the fallback scan reported `never executed` and execution took 0.415 ms, with 2,496 ms of planning time. Each measurement is one query execution on this host. The candidate tests also exercise foreign time zones, an invalid time zone and overnight closing-hour exceptions.

### Final backend verification

The first serial run completed 517 tests after applying all nine migrations and seeding an isolated loopback database. The 50-place-cap scenario returned `504 DEADLINE_EXCEEDED` on a later category-filtered request. The observability workflow worker was stopped after four minutes without progress, and the runner recorded it as a failure. That workflow passed the first DB-backed run. Incremental Smart Meetup private stages, location privacy and the PostGIS timezone and geometry cases passed the serial run.

Both failed cases passed on a focused retry using the same isolated fixture. The 50-place-cap test took 5.542 seconds and the observability workflow took 1.550 seconds in the retry. The initial serial failures remain recorded to reflect the host load sensitivity.

The second serial run passed those two cases but withheld the catalog/curator import with `unverified_geography` on the reused database. That rejection reproduced in a focused run. A new PostgreSQL cluster applied all nine migrations, loaded reference seeds and passed the full serial suite, including the catalog/curator import. The test assertion now reports import diagnostics. The clean run kept the existing deadlines, assertions and opt-in gates.

The final run skipped only the opt-in Flutter and reviewed geography suites, which passed in dedicated runs, and the two private live Valhalla cases. The pinned image was available after setup. A complete Egypt routing graph was unavailable, so the live cases remain pending. Stubbed routing and adapter tests ran in the backend suite. TypeScript checking and Prisma schema validation passed. The backend has no lint script or configured linter.

## All 47 historical skips

| # | Test | Reason skipped in the baseline | Observed status |
| ---: | --- | --- | --- |
| 1 | account deletion preserves shared history, transfers groups, and retries independent provider cleanup | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 2 | V2 catalog, reviews, curator media and import use the served API and isolated storage | Dedicated `yalla_test_v2_catalog` database | Passed on the fresh final fixture. The reused fixture withheld the import as unverified geography |
| 3 | Flutter social requests reach the V2 database through Express | `RUN_FLUTTER_V2_SMOKE=1` and dedicated loopback V2 database | Passed separately |
| 4 | HTTP invite -> signup/login -> PostgreSQL membership -> current-user groups | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 5 | Swagger enforces ownership, current membership and independent location controls | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 6 | initial candidates publish atomically and a concurrent replay returns the same outing | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 7 | served Swagger discovery enforces shared coverage, geographic filters, continuation and the 50-place cap | Disposable `YALLA_TEST_DATABASE_URL` | Passed the focused retry and final serial run after an earlier statement timeout |
| 8 | incremental Smart Meetup searches recover through served Swagger and send private stage events | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 9 | live Smart Meetup expands an empty intersection and ranks reachable Cairo and Giza branches with PostGIS | Disposable PostGIS database and private `YALLA_TEST_VALHALLA_URL` | Pending. No usable local Valhalla graph was available |
| 10 | real catalog filtering uses actual ratings, relative levels, hours and evidenced prices | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 11 | PostGIS candidate queries honor venue timezones and normalized overnight exception precedence | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial run |
| 12 | Smart Meetup results enforce scoped access, publication, privacy and stale handoff | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 13 | PostGIS intersects six independent contours, keeping holes and detached components | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 14 | spatial candidate discovery applies exact coverage and hierarchical filters across branches | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 15 | V2 notification leases fence stale workers and keep opted-out recipients out of delivery | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 16 | authenticated V2 departure reminders require consent and enqueue a private push | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 17 | `GET /health` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 18 | `GET /api/places` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 19 | `GET /api/places/{id}` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 20 | `POST /api/auth/recovery/start` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 21 | `POST /api/auth/recovery/verify` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 22 | `POST /api/auth/recovery/reset` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 23 | `GET /api/places/categories` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 24 | `GET /api/places/vibes` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 25 | `GET /api/places/geography` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 26 | `GET /api/places/version` | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 27 | authenticated HTTP workflows, Prisma attribution and Socket.IO use a local fixture | Disposable `YALLA_TEST_DATABASE_URL` | Passed the focused retry and final serial run after an earlier worker stall |
| 28 | outing lifecycle: create, vote upsert, unique winner, attendance independent | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 29 | unique winner confirms; tie-break selects server winner; member rejected | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 30 | fixed-venue special events can start with chat | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 31 | V2 outing HTTP and realtime contracts use scoped roster, independent RSVP/GPS, durable ballots and chat | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 32 | password recovery HTTP/OpenAPI integration | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 33 | strict PostGIS area selection resolves nesting and withholds ambiguous or missing coverage | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 34 | established sockets recheck revocation, disabled identity and expiry, then clean rooms | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 35 | reviewed reference writes are atomic, preserve IDs and retain curator names | `YALLA_RUN_GEOGRAPHY_DATABASE_TEST=1` and dedicated loopback V2 database | Passed separately |
| 36 | served Swagger contracts verify private, batched and graph-versioned travel estimates | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 37 | served Saved Locations operations enforce ownership and maintain a single default | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 38 | committed Meetup hints use current socket authorization and Swagger returns authoritative versions | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 39 | Swagger verifies Quick Meetup owner scope, temporary inputs and cleanup | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 40 | Swagger verifies roster, privacy, concurrent initialization, scope, expiry and invalidation | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 41 | overrides enforce context, owner, consent, input versions and cleanup through the served API | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 42 | private Valhalla sidecar serves Cairo and Giza polygons and multimode matrices | Private `YALLA_TEST_VALHALLA_URL` | Pending. No usable local Valhalla graph was available |
| 43 | concurrent votes deduplicate each option within the current round | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 44 | parallel deadline close and dual tie-break are idempotent | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 45 | replace vote options clears prior votes atomically | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 46 | participant and account revocation remove open selections and preserve selections after deadline | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |
| 47 | revoking participation finishes when the vote deletion lock spans the deadline | Disposable `YALLA_TEST_DATABASE_URL` | Passed in the final serial PostGIS run |

All original tests are retained. The remaining runtime gates depend on the private Valhalla sidecar or their dedicated fixtures. See the [reproduction commands](../development/TESTING.md) and [routing runbook](../development/VALHALLA_ROUTING.md).
