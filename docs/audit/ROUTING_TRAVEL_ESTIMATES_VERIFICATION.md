> **Historical.** Audit evidence for the recorded revision. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# Phase 5.3 routing verification

Verification ran on 29 November 2026. The backend served its actual OpenAPI document and ran its normal Express routing, authorization, validation, use cases and Prisma queries. PostgreSQL 18.6 was disposable and bound to loopback. Test identities and places were synthetic. The Firebase token verifier was stubbed with those identities.

## Swagger verification

| Scenario | Observed behavior |
| --- | --- |
| Multi-mode calculation | Six road profiles used their own Valhalla costings. A cohort with two car origins and four destinations produced one 2 × 4 car matrix. The five other road modes each used one matrix. No route geometry was requested. |
| Regional eligibility | A Giza-only shortlist accepted an Alexandria origin. Destination selection and recommendation order were unchanged by travel metrics and routing failures. |
| Consent and access | Requests without a token received 401. A nonmember received 403. A request with a caller-supplied participant ID received 400. A legacy contextual permission returned `ROUTING_CONSENT_REQUIRED` and its point never reached Valhalla. Eligible requests returned caller-only rows with `Cache-Control: private, no-store`. |
| Transit | Capabilities showed unavailable transit data. The Metro matrix returned `UNSUPPORTED_TRANSPORTATION` with `TRANSIT_MATRIX_UNSUPPORTED` and null measurements. The Metro preview gave `MODE_UNSUPPORTED` with the road-only graph. |
| Cache | Repeat calls kept the original calculation timestamp and issued no additional matrix requests. A budget change made the previous calculation stale, and compatible measurements were reused after refreshing the shortlist. Origin and mode changes recalculated affected pairs. A simulated graph replacement caused cache misses. |
| Engine errors | Injected HTTP 503 responses retried once per request and then returned `TEMPORARILY_UNAVAILABLE`. A subsequent transient fault recovered on one retry. Stalled requests returned `TEMPORARILY_UNAVAILABLE`. Invalid matrix dimensions returned `ROUTING_ERROR`. An explicit null pair returned `UNREACHABLE`. Unavailable measurements remained null. |
| Personal geometry | The existing preview route used only the caller’s authorized start and the selected venue. Repeating it reused the route geometry. An unlisted venue or unauthorized caller was rejected. |

Adapter checks covered cache expiry, overlapping request deduplication, cancellation of the final waiter, concurrency limits, bounded recovery after a batch-wide correlation failure, and the distinction between an actual Metro segment and a bus-only response.

## Live Egypt graph

The live Swagger run used the digest-pinned Valhalla 3.9.3 image and a graph rebuilt from Geofabrik’s `egypt-261128.osm.pbf`. The engine reported graph version `valhalla:3.9.3:1795963612`, the `route` and `sources_to_targets` actions, and `has_transit_tiles: false`. A direct multimodal matrix request returned HTTP 400 with Valhalla error 140. The sidecar smoke checks exercised both endpoints for every road costing. The table shows the values returned by the Smart Meetup estimates API for the same Cairo–Giza pair in the live Swagger run.

| Mode | Duration (s) | Distance (m) |
| --- | ---: | ---: |
| Car | 276 | 3,781 |
| Walking | 2,664 | 5,304 |
| Bicycle | 763 | 3,767 |
| Motorcycle | 276 | 3,781 |
| Motor scooter | 330 | 3,781 |
| Taxi | 276 | 3,781 |

The Alexandria-to-Giza car estimate exceeded 200 km and the venue stayed eligible. A deliberate same-point check returned genuine zeros for both measurements. The Cairo–Giza car preview returned 276.131 seconds, 3,781 meters and a 164-point GeoJSON LineString. Fault cases at the HTTP boundary were controlled and did not require damaging or reconfiguring the live graph.

## Release status

Prisma applied all 39 migrations to the local database and found no schema difference. Backend compilation and targeted Dart analysis passed. The current API inventory matched all 180 documented application operations, with two optional local media transports excluded. The older standalone documentation script stopped at its source-prefix inspection, so route coverage was checked with the application’s registered-route inventory and served OpenAPI tests.

The read-only Neon target check found 35 applied migrations, a checksum mismatch in `20261127000100_meetup_results`, and four pending migrations including `20261129000100_add_road_transportation_modes`. Production rollout awaits migration history reconciliation and the production recovery and rehearsal procedure.

Hosted networking, Firebase credentials, and Flutter rendering were outside the verification environment. The Egypt build uses road OSM data and has no GTFS transit feed. Taxi estimates cover time in the vehicle. Positive Metro routing, departure-time matrices, and personalized departure reminder scheduling remain outstanding.

## Documentation

The API contract, business rules and architecture describe the caller-only estimate endpoint, separate consent, normalized statuses, versioned cache and geometry. The system design adds a sequence diagram for estimation and revalidation. The database and deployment documentation describe the enum migration and rollout prerequisites. The Valhalla runbook lists the supported costings and test procedure.
