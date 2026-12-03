> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# Yalla5roga — Geography, brands, eligibility & recommendation diversity & hybrid media

## Scope
Normalize geography and support future countries; preserve physical place IDs and all historical data; implement global brands, physical branches, independent ratings, shared assets, View Other Branches, branch-aware deduplication, configurable unwanted-place cleanup and permanent reimport prevention, and quality-protected recommendation diversity across batches; licensed external image URLs, shared brand assets, R2 for owned media, and safe image discovery/fallback (P17). Egypt only active; all Egyptian governorates representable. Initial Smart Meetup Cairo/Giza individually or together, only where coverage is ready. No unnecessary international imports, nationwide POI refresh, paid services or additional infrastructure.

Stack to verify: PostgreSQL/Neon, Prisma, Node.js/TypeScript/Express, REST/Swagger, Flutter/Provider, OSM, Valhalla, MapLibre, OpenFreeMap, SQLite, R2, Firebase, Socket.IO, Oracle VPS.

## Read order
This index records the original scope and sequence. The linked [execution rules](00_EXECUTION_RULES.md) capture the original evidence and checkpoint requirements. Each phase retains its original requirement IDs. For work on main, use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) and [cutover report](../database-v2/application-impact-report.md).

## Sequential phases
- [01 — Audit And Baseline](01_PHASE_AUDIT_AND_BASELINE.md)
- [02 — Countries And Configuration](02_PHASE_COUNTRIES_AND_CONFIGURATION.md)
- [03 — Flexible Geography Schema](03_PHASE_FLEXIBLE_GEOGRAPHY_SCHEMA.md)
- [04 — Brands And Branches Schema](04_PHASE_BRANDS_AND_BRANCHES_SCHEMA.md)
- [05 — Safe Data Migration](05_PHASE_SAFE_DATA_MIGRATION.md)
- [06 — Place Eligibility And Content Filtering](06_PHASE_PLACE_ELIGIBILITY_AND_CONTENT_FILTERING.md)
- [07 — Osm Import And Deduplication](07_PHASE_OSM_IMPORT_AND_DEDUPLICATION.md)
- [08 — Backend Apis And Search](08_PHASE_BACKEND_APIS_AND_SEARCH.md)
- [09 — Flutter Geography And Branches](09_PHASE_FLUTTER_GEOGRAPHY_AND_BRANCHES.md)
- [10 — Routing And Service Coverage](10_PHASE_ROUTING_AND_SERVICE_COVERAGE.md)
- [11 — Smart Meetup Integration](11_PHASE_SMART_MEETUP_INTEGRATION.md)
- [12 — Recommendation Diversity](12_PHASE_RECOMMENDATION_DIVERSITY.md)
- [13 — History Privacy And Compatibility](13_PHASE_HISTORY_PRIVACY_AND_COMPATIBILITY.md)
- [14 — Performance Caching And Offline](14_PHASE_PERFORMANCE_CACHING_AND_OFFLINE.md)
- [17 — Hybrid Media And Image Discovery](17_PHASE_HYBRID_MEDIA_AND_IMAGE_DISCOVERY.md) (execute here before regression; original phase IDs retained)
- [15 — Testing And Release Gates](15_PHASE_TESTING_AND_RELEASE_GATES.md)
- [16 — Final Audit And Expansion](16_PHASE_FINAL_AUDIT_AND_EXPANSION.md)

## Cross-phase invariants
- Geography is flexible, country-scoped, and verified; parents include all descendants, with no double-counting. Geography, service coverage, routing and place eligibility are independent.
- Existing physical IDs, branches, data, history and privacy preserved; no automatic destructive consolidation. Global brands are not physical destinations.
- P06 exclusion rules apply before imports, public discovery, new selections, routing and diversity; historical access remains authorized.
- Original Smart Meetup scoring preserved: Balanced default, optional category/budget/rating, 10 default / 50 maximum under existing contract, previous selectable eligible pins, no duplicate physical places. Diversity default on; no hard one-per-brand cap. Category diversity conditional.
- P17 governs image rights, verified branch identity, approved external direct URLs, R2 ownership and safe fallback; read relevant P17 contracts during P01/P04/P05/P07–P09/P13/P14.
- Production rollout, writes and destructive cleanup are separate approval gates. Verified isolated backup, migration, rollback and final evidence required.
