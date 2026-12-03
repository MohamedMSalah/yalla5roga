> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 14 — PERFORMANCE, NEON COST, CACHE & MAP/OFFLINE COMPATIBILITY

Prerequisite: phases 03–13.

## Requirements

- [ ] **P14-R01** — Review indexes for country/parent/geo association, localized names/aliases, source identity, brand FK/search, nearby queries, coordinate/boundary lookup, status, combined geography/category/budget/rating filters and deduplication. Use representative EXPLAIN (ANALYZE, BUFFERS) safely in isolation; avoid redundant indexes and expensive scans. Choose hierarchy strategy based on measured results; evaluate PostGIS if useful/compatible, only introduce if justified. Avoid returning full polygons in normal place requests; separate detailed classification geometry from lightweight display. Measure storage overhead (tables/indexes/boundaries) and query performance before/after. Consider Neon compute and storage limits without sacrificing integrity. Avoid excessive polling, jobs, full imports and routing calls; preserve free-tier budget assumptions but verify actual quotas separately if needed.

- [ ] **P14-R02** — Cache stable country config, types, hierarchy, localized names, service coverage, brand info and counts where useful. Use country/region/filter/version keys and correct invalidation; session/user keys for private or personalized data. Maintain existing TTLs and cache coverage behavior, SQLite compatibility/migration and cancellation. Preserve MapLibre/OpenFreeMap, category pins, clustering, viewport loading, idle debounce, buffers, tiny-move handling and offline map downloads. Do not invalidate downloaded tiles just because reference data changes. Keep private pins separate and obey existing map-provider terms and attribution. Avoid new cache servers and duplicate R2 brand assets.

- [ ] **P14-R03** — Benchmark recommendation diversity using phase 12 metrics; reuse routes, reduce N+1 and unnecessary DB queries. Report actual storage/latency and any estimated compute effects labeled as such. No extra Oracle VPS, paid APIs or international data. Test cache invalidation, country isolation, offline behavior, memory/response size where possible.

- [ ] **P14-R04** — Include P06 policy/version in appropriate public cache invalidation; test stale cached results, branch lists, and offline-to-online synchronization. Offline clients must not claim stale eligibility is current; enforce server-side checks at selection/submission.

- [ ] **P14-R05** — Coordinate P17 permitted thumbnail/cache behavior, shared brand assets, low-frequency URL checks, fallback and rights withdrawal invalidation. Avoid needless Oracle image traffic and Neon polling.

## Exit gate
comparable measurements recorded, no unexplained major regression, cache/viewport/offline tests pass; cost or performance limitations explicitly documented.
