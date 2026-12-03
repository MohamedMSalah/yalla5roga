# Smart Meetup Database V2 backend audit

Audit date 2026-12-03 (Cairo). Base checkout `main` at `636e2a3`. The [Smart Meetup runbook](../development/SMART_MEETUP_SEARCH.md) documents the implemented flow, configuration, operational limits, and Flutter handoff.

## Previous behavior and disposition

| Finding | Implemented resolution |
| --- | --- |
| Incremental discovery drew a seeded governorate sample and measured journeys only for the requester. | Both discovery entry points use the same consent-aware multi-origin network search and matrix ranking. |
| Catalog suggestions could be published during a routing outage. | Every published candidate has a confirmed reachable matrix cell for every included participant. Empty, unsupported, incomplete, and unavailable outcomes have distinct safe codes. |
| Administrative boundaries and an independent road animation were used for discovery feedback. | The application intersects Valhalla isochrones. Place coverage and map contours derive from the real search. |
| Preferences required a governorate selection and used the legacy `cityIds` name for administrative codes. | The API accepts canonical country and governorate IDs, a search-scoped area list, and optional venue filters. The compatibility alias is retained. |
| Budget and rating preferences were applied before ranking against measured travel costs, and the ranking did not measure group fairness. | Deterministic ranking uses normalized road time, distance and dispersion; optional rating uses Bayesian confidence and budget uses catalog tiers. |
| The opening-hours paging prefix could cause false exhaustion for sparse eligible venues. | PostgreSQL evaluates normalized venue-local schedules before the candidate limit, including closures, dated exceptions and overnight intervals. |
| Estimate refresh could reroute group members even when the result contained only the caller's rows. | The personal estimate path makes caller-only requests. Ranking uses authorization-scoped group inputs internally. |

## Database and runtime verification

Read-only Neon verification found PostgreSQL 18.7, PostGIS 3.6.4, the existing `places_location_idx` GiST index, 8,028 rows in the discoverable catalog, and zero places missing the required area, governorate or country relationship. A representative spatial query used the place GiST index. A synthetic read-only query verified coverage of a polygon boundary, exclusion inside a hole and between detached components, and six-contour intersection. Exact predicates run in PostGIS. [PostGIS spatial query reference](https://postgis.net/docs/using_postgis_query.html)

The application uses the existing generated `places.location` point, `meetup_calculations.shared_area` MultiPolygon, relational preference tables, calculation metrics and requester-scoped discovery ledger. Published destination coordinates and search-scoped area IDs use existing JSON fields. The task required no schema changes or migration deployment. Application Neon was used read-only. Accounts and application records were preserved.

The private test sidecar ran Valhalla 3.9.3 using the available Egypt road graph. Live checks covered isochrones, matrices for all six supported road profiles, and a selected real route preview. The graph reported no transit tiles. V2 and this engine's matrix capability gate Metro out of recommendations. The backend retains the stored mode and reports it explicitly. [Valhalla runbook](../development/VALHALLA_ROUTING.md)

## Contract changes

| Operations | Change |
| --- | --- |
| Session creation, readiness, participant CRUD and starting-location override | Existing group, outing-scoped and standalone lifecycle. Group participants and standalone owners are authorized through Database V2, with contextual permission required before exact origins go to Valhalla. |
| `GET /api/smart-meetups/filter-options` and session preferences | Canonical country, governorate and area metadata, optional filters, and Balanced, Shortest Total Time, Shortest Distance and Maximum Fairness. |
| `POST searches`, `POST searches/restart` | Requester-scoped work with an idempotency key and optional `area_ids`. Restart can replace the shared preferences with manager authorization. |
| `GET searches/current`, `GET searches/{searchId}`, and search result reads | Versioned status, batch stage and counts, safe failure codes, changed-input supersession, durable accumulated branches, and permitted geometry and travel metrics. |
| `GET searches/{searchId}/expansion` | Ordered contour steps with privacy-filtered WGS84 GeoJSON. The legacy `networks` field is an empty compatibility array. |
| `POST searches/{searchId}/more` and `POST searches/{searchId}/cancel` | Continuation uses the previous batch cursor and preserves committed pins. Cancellation targets the active batch. |
| Legacy `POST calculate`, `GET results` and `GET calculations/{calculationId}` | The existing endpoints use the new network calculation. Older clients may receive a setup, routing, or empty-result state where they formerly received catalog-only venues. |
| Caller travel estimates, selected route and outing handoff | Caller-only route measurement and visibility. The outing transaction revalidates the selected current calculation and venue eligibility. |
| `smart_meetup:search_progress` | Versioned requester-only status and counts. Clients use REST for geometry and reconnect recovery. |

Search paths are relative to `/api/smart-meetups/{sessionId}/`. See the [HTTP and Socket.IO contracts](../API_CONTRACTS.md#smart-meetup) for the full paths and payloads. The [architecture diagram](../SYSTEM_ARCHITECTURE.md#group-smart-meetup) and [sequence diagram](../SYSTEM_DESIGN.md#calculate-and-publish-smart-meetup-results) show the revised backend flow.

## Verification coverage

| Run | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| Full backend suite with isolated V2 PostGIS and live Valhalla | 465 | 0 | 1 |
| Dedicated V2 catalog regression in its required disposable database | 1 | 0 | 0 |
| Final authorization, ranking and session checks after review | 7 | 0 | 0 |

The full runner skipped the opt-in catalog test because it requires the database name `yalla_test_v2_catalog`. Its separate run passed, so all 466 tests were exercised across the full and dedicated runs. The final seven checks repeat affected tests after tightening superseded-search result redaction. TypeScript typechecking and the scoped Git diff whitespace check passed. The updated Valhalla graph smoke script passed against the live sidecar. HTTP test responses were checked against the served OpenAPI document, with fixture Firebase identities and a real Socket.IO transport.

| Requested scenarios | Evidence |
| --- | --- |
| 1–4. Same-area, two-area and larger multi-area participant sets | Standalone HTTP owner/guest fixture, live Cairo–Giza composition, six-participant search and six-profile routing fixtures. |
| 5–9. Cross-governorate, partial area coverage, point exclusion, boundary, MultiPolygon and holes | Live Cairo–Giza composition and disposable PostGIS spatial fixtures. |
| 10–14. Initially empty overlap, insufficient places, mixed modes, unreachable cells, service outage and partial responses | Search orchestration tests, live expansion, and HTTP/adapter routing tests. |
| 15–19. Default Balanced, multiple governorates, optional filters, deterministic fairness and same-brand branches | Default ranking and explicit preference tests, served Swagger, and spatial/routing composition. |
| 20–23. Unique continuation, group and standalone, privacy and unauthorized access, cancellation and concurrency | Real HTTP and Socket.IO against disposable PostGIS. Covers 50 results with sparse hours, motion payload privacy, concurrent sessions, lease recovery, and committed pin retention. |
| 24–26. Ineligible venues, V2 compatibility and application regressions | Spatial status/category/geometry fixtures, Neon read-only verification, and the backend regression suite. |

## Release and Flutter handoff

Hosted deployment and client device acceptance remain separate release steps. Valhalla availability, graph coverage and the configured computational bounds govern the reach and size of each search. A group may receive recommendations for the consented subset, with explicit included and excluded counts. Group readers receive only permitted contours and their own travel estimate. Contour history is short-lived and final shared geometry is available only while its authorized calculation is current.

Flutter should adopt the canonical filter IDs and capability/status models, handle explicit contextual consent and excluded-participant counts, consume ordered GeoJSON overlays through the existing versioned search flow, retain committed pins across continuation, and use the selected-venue route endpoint for an actual road line. Keep calculation IDs for outing handoff and recover status through REST after reconnect. [Flutter integration checklist](../development/SMART_MEETUP_SEARCH.md#flutter-handoff)

## File inventory

The inventory covers this backend and documentation task. The concurrent brand-asset paragraph in `PROJECT_STRUCTURE.md` belongs to separate workspace work.

### New files

- [`backend/src/middleware/meetup-search-rate-limit.middleware.ts`](../../backend/src/middleware/meetup-search-rate-limit.middleware.ts)
- [`backend/src/repositories/meetups/meetup-spatial.repository.ts`](../../backend/src/repositories/meetups/meetup-spatial.repository.ts)
- [`backend/src/services/meetups/meetup-network-search.service.ts`](../../backend/src/services/meetups/meetup-network-search.service.ts)
- [`backend/src/services/routing/reachable-region.service.ts`](../../backend/src/services/routing/reachable-region.service.ts)
- [`backend/tests/meetup-network-contract.test.ts`](../../backend/tests/meetup-network-contract.test.ts)
- [`backend/tests/meetup-network-live.test.ts`](../../backend/tests/meetup-network-live.test.ts)
- [`backend/tests/meetup-network-ranking.test.ts`](../../backend/tests/meetup-network-ranking.test.ts)
- [`backend/tests/meetup-network-search.test.ts`](../../backend/tests/meetup-network-search.test.ts)
- [`backend/tests/meetup-spatial.test.ts`](../../backend/tests/meetup-spatial.test.ts)
- [`backend/tests/support/meetup-routing-fixture.ts`](../../backend/tests/support/meetup-routing-fixture.ts)
- [`docs/audit/SMART_MEETUP_DATABASE_V2_BACKEND.md`](../../docs/audit/SMART_MEETUP_DATABASE_V2_BACKEND.md)
- [`docs/development/SMART_MEETUP_SEARCH.md`](../../docs/development/SMART_MEETUP_SEARCH.md)

### Modified files

- [`.env.example`](../../.env.example)
- [`backend/scripts/valhalla-graph.py`](../../backend/scripts/valhalla-graph.py)
- [`backend/src/config/meetup-discovery.ts`](../../backend/src/config/meetup-discovery.ts)
- [`backend/src/config/meetup-openapi.ts`](../../backend/src/config/meetup-openapi.ts)
- [`backend/src/config/valhalla.ts`](../../backend/src/config/valhalla.ts)
- [`backend/src/controllers/meetups/meetup-session.controller.ts`](../../backend/src/controllers/meetups/meetup-session.controller.ts)
- [`backend/src/repositories/meetups/meetup-calculation.repository.ts`](../../backend/src/repositories/meetups/meetup-calculation.repository.ts)
- [`backend/src/repositories/meetups/meetup-discovery.repository.ts`](../../backend/src/repositories/meetups/meetup-discovery.repository.ts)
- [`backend/src/repositories/meetups/meetup-preferences.repository.ts`](../../backend/src/repositories/meetups/meetup-preferences.repository.ts)
- [`backend/src/repositories/meetups/meetup-recommendation.repository.ts`](../../backend/src/repositories/meetups/meetup-recommendation.repository.ts)
- [`backend/src/repositories/meetups/meetup-session.repository.ts`](../../backend/src/repositories/meetups/meetup-session.repository.ts)
- [`backend/src/routes/meetups/meetup.routes.ts`](../../backend/src/routes/meetups/meetup.routes.ts)
- [`backend/src/server.ts`](../../backend/src/server.ts)
- [`backend/src/services/meetups/meetup-candidate-filter.service.ts`](../../backend/src/services/meetups/meetup-candidate-filter.service.ts)
- [`backend/src/services/meetups/meetup-candidate-ranking.service.ts`](../../backend/src/services/meetups/meetup-candidate-ranking.service.ts)
- [`backend/src/services/meetups/meetup-discovery-fingerprint.ts`](../../backend/src/services/meetups/meetup-discovery-fingerprint.ts)
- [`backend/src/services/meetups/meetup-invalidation.service.ts`](../../backend/src/services/meetups/meetup-invalidation.service.ts)
- [`backend/src/services/meetups/meetup-opening-hours.ts`](../../backend/src/services/meetups/meetup-opening-hours.ts)
- [`backend/src/services/meetups/meetup-result-privacy.serializer.ts`](../../backend/src/services/meetups/meetup-result-privacy.serializer.ts)
- [`backend/src/services/meetups/smart-meetup-realtime.service.ts`](../../backend/src/services/meetups/smart-meetup-realtime.service.ts)
- [`backend/src/services/routing/route.service.ts`](../../backend/src/services/routing/route.service.ts)
- [`backend/src/services/routing/routing-cache.service.ts`](../../backend/src/services/routing/routing-cache.service.ts)
- [`backend/src/services/routing/travel-matrix.service.ts`](../../backend/src/services/routing/travel-matrix.service.ts)
- [`backend/src/services/routing/valhalla-client.ts`](../../backend/src/services/routing/valhalla-client.ts)
- [`backend/src/services/routing/valhalla-route-preview.service.ts`](../../backend/src/services/routing/valhalla-route-preview.service.ts)
- [`backend/src/services/routing/valhalla-routing.provider.ts`](../../backend/src/services/routing/valhalla-routing.provider.ts)
- [`backend/src/types/meetups/meetup-discovery.ts`](../../backend/src/types/meetups/meetup-discovery.ts)
- [`backend/src/types/meetups/meetup-preferences.ts`](../../backend/src/types/meetups/meetup-preferences.ts)
- [`backend/src/types/meetups/meetup-result.ts`](../../backend/src/types/meetups/meetup-result.ts)
- [`backend/src/types/meetups/meetup-session.ts`](../../backend/src/types/meetups/meetup-session.ts)
- [`backend/src/types/routing/routing-provider.ts`](../../backend/src/types/routing/routing-provider.ts)
- [`backend/src/usecases/meetups/meetup-discovery.usecases.ts`](../../backend/src/usecases/meetups/meetup-discovery.usecases.ts)
- [`backend/src/usecases/meetups/meetup-preferences.usecases.ts`](../../backend/src/usecases/meetups/meetup-preferences.usecases.ts)
- [`backend/src/usecases/meetups/meetup-result.usecases.ts`](../../backend/src/usecases/meetups/meetup-result.usecases.ts)
- [`backend/src/usecases/meetups/meetup-session.usecases.ts`](../../backend/src/usecases/meetups/meetup-session.usecases.ts)
- [`backend/src/usecases/routing/meetup-travel-estimates.usecases.ts`](../../backend/src/usecases/routing/meetup-travel-estimates.usecases.ts)
- [`backend/src/validators/meetups/meetup-preferences.validator.ts`](../../backend/src/validators/meetups/meetup-preferences.validator.ts)
- [`backend/tests/meetup-discovery-swagger.test.ts`](../../backend/tests/meetup-discovery-swagger.test.ts)
- [`backend/tests/meetup-incremental-swagger.test.ts`](../../backend/tests/meetup-incremental-swagger.test.ts)
- [`backend/tests/meetup-preferences.test.ts`](../../backend/tests/meetup-preferences.test.ts)
- [`backend/tests/meetup-results.test.ts`](../../backend/tests/meetup-results.test.ts)
- [`backend/tests/routing-swagger.test.ts`](../../backend/tests/routing-swagger.test.ts)
- [`backend/tests/smart-meetup.test.ts`](../../backend/tests/smart-meetup.test.ts)
- [`backend/tests/valhalla.test.ts`](../../backend/tests/valhalla.test.ts)
- [`docs/API_CONTRACTS.md`](../../docs/API_CONTRACTS.md)
- [`docs/ARCHITECTURE_DECISIONS.md`](../../docs/ARCHITECTURE_DECISIONS.md)
- [`docs/BACKEND_ARCHITECTURE.md`](../../docs/BACKEND_ARCHITECTURE.md)
- [`docs/BUSINESS_LOGIC.md`](../../docs/BUSINESS_LOGIC.md)
- [`docs/DATABASE_ARCHITECTURE.md`](../../docs/DATABASE_ARCHITECTURE.md)
- [`docs/FLUTTER_ARCHITECTURE.md`](../../docs/FLUTTER_ARCHITECTURE.md)
- [`docs/PRODUCT_SCENARIOS.md`](../../docs/PRODUCT_SCENARIOS.md)
- [`docs/PROJECT_STRUCTURE.md`](../../docs/PROJECT_STRUCTURE.md)
- [`docs/SYSTEM_ARCHITECTURE.md`](../../docs/SYSTEM_ARCHITECTURE.md)
- [`docs/SYSTEM_DESIGN.md`](../../docs/SYSTEM_DESIGN.md)
- [`docs/USER_SCENARIOS.md`](../../docs/USER_SCENARIOS.md)
- [`docs/development/VALHALLA_ROUTING.md`](../../docs/development/VALHALLA_ROUTING.md)
