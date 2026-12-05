# Smart Meetup backend search

Group Smart Meetup and Quick Meetup use the same backend search. Each result is a physical, eligible venue branch that every included participant can reach by a measured Valhalla route. The calculation reports how many intended participants supplied a valid, consented routing input.

## Architecture

The former search picked a seeded venue sample inside selected governorates, routed only the requester in the incremental flow, and could publish a catalog recommendation despite a routing outage. The map's road replay ran independently of the candidate selection. Administrative boundaries and map animation therefore did not establish shared reachability.

The current flow resolves each participant's effective origin and transport. A consented temporary location precedes an authorized saved default. Transport comes from the temporary choice, the chosen location's preference or the account default. The backend checks the current group or outing roster, standalone ownership, context consent, V2 routing authorization, and coordinate validity. A standalone planner can include temporary guest points under the planner's active routing consent.

Valhalla returns individual isochrones using the selected travel modes. PostGIS validates polygonal inputs, repairs topology where possible, unions features per participant and intersects the groups in WGS84. A touching line or point without polygonal area counts as an empty overlap. Polygon holes and disconnected components survive. A larger contour can be attempted after an empty region or a shortage of routed venues. The search retains the same explicit filters. A search without verified shared reachability or network measurements ends with an explicit state and safe reason.

Venue eligibility uses `Country → Governorate → Area → Place`. The shared reachable area can cover portions of multiple administrative areas and governorates. It is stored by calculation in `meetup_calculations.shared_area` as a MultiPolygon. The GiST-indexed `places.location` and a bounding-box prefilter narrow the query. `ST_Covers` includes a place precisely on the geometry boundary and excludes points inside holes. Candidate discovery uses the existing discoverability view, active country category policy, operational status, and optional category, budget, rating, and opening-hours filters. PostgreSQL evaluates normalized opening intervals in each branch's time zone before applying the candidate limit. A dated override takes precedence over weekly hours, and today's override governs whether yesterday's overnight interval can carry forward. A brand's branches are distinct places and the algorithm evaluates each branch's own coordinates. Returned pins are rechecked against their stored calculation geometry and current catalog. After private geometry expires, a current search may retain a committed pin whose public coordinates still match the originally evaluated point.

For searches that require known opening hours, PostgreSQL first checks whether a branch has any weekly day or dated exception marked open. Branches with no such evidence cannot satisfy the interval checks. PostgreSQL converts the default and explicit `Africa/Cairo` clock directly, looks up recognized names for other branch time zones and excludes branches with invalid clock data.

The matrix groups compatible costing profiles and batches sources and destinations. The backend ranks only candidates with valid time and distance cells for every included participant. Balanced uses average and maximum travel time, average and maximum distance, and travel-time fairness. It also calculates total time and distance, spread and standard deviation. Shortest Total Time, Shortest Distance and Maximum Fairness change the weighting. Top Rated uses confidence-adjusted Bayesian ratings. Budget Friendly favors the known lower budget tiers. Stable route weights and a venue-ID tie-break keep ordering deterministic for the same inputs and routing data.

## Limits and reliability

| Backend setting | Default | Limit |
| --- | --- | --- |
| `SMART_MEETUP_CONTOURS_MINUTES` | 15, 25, 40, 60, 90 | Up to eight ascending contours of 1–120 minutes |
| `SMART_MEETUP_MAX_ROUTED_CANDIDATES` | 180 | 500 candidate evaluations per batch |
| `SMART_MEETUP_MATRIX_CANDIDATE_BATCH` | 40 | 100 destinations per application chunk, with further adapter splitting by pair cap |
| `SMART_MEETUP_MAX_ROUTING_PARTICIPANTS` | 30 | 30 |
| `SMART_MEETUP_MAX_CONCURRENT_SEARCHES` | 8 | 16 per API process |
| `SMART_MEETUP_SEARCH_DEADLINE_MS` | 65000 | 90000 |
| `SMART_MEETUP_BATCH_SIZE` | 10 | 10 new recommendations |
| `SMART_MEETUP_MAX_RESULTS` | 50 | 50 unique recommendations per search |

The Valhalla 3.9.3 graph tested for Egypt supports car, taxi, motorcycle, motor scooter, walking and bicycle. It has no transit tiles. The deployed V2 estimate constraints and the Valhalla adapter require supported matrix costing for recommendations, so the stored Metro preference produces an explicit unsupported result. Personal route previews use the separate route capability check. The adapter bounds request concurrency, HTTP deadlines, response bytes, matrix cells, retries and private cache entries. PostGIS work uses a statement deadline. An aggregate contour above the geometry-processing budget has its own safe error. See the [Valhalla runbook](VALHALLA_ROUTING.md).

The search transaction reserves a requester batch with an idempotency key and lease. The worker performs routing outside the write transaction. Publication verifies the current version, requester access, active lease, venue eligibility and coordinates. Continuation preserves earlier pins and excludes their IDs from the next search. If filters, consent, roster, transportation or effective origins change, the previous search is superseded. A cancelled batch retains the earlier committed results. The single-process worker uses durable reservations for recovery, while short-lived polygon animation history expires from bounded memory. Matrix caches use graph and authorization scope keys. Socket events and structured failure logs contain stage, counts and safe identifiers.

Candidate selection is bounded. Scores compare the fully routed candidates evaluated by that batch. Earlier published positions are preserved, so later batches can contain a higher-scoring venue that becomes reachable at a larger contour. A search can finish with fewer venues when it reaches its coverage, contour, candidate, or deadline limits.

## HTTP and Socket.IO

Read the [API contracts](../API_CONTRACTS.md#smart-meetup) and the served Swagger at `/api-docs` for request and response definitions. The existing group/standalone, participant, preference, and starting-location paths remain. The requester-scoped `searches` routes start, restart, recover status, read a batch or accumulated results, fetch contours, continue with a cursor, and cancel. The compatibility `calculate` route shares the new pipeline. Its older catalog-only behavior has been retired. `cityIds` and `place.city` remain compatibility aliases for governorate metadata.

The authorized meetup room sends versioned `smart_meetup:<stage>` hints only to the requester. Flutter correlates the session, search, batch and batch input version, then recovers the authoritative status through REST. REST results and events report safe states for setup, unavailable engines, unsupported modes, empty overlap, incomplete matrix, exhaustion, timeout and cancellation. Group participants can see their own estimates. Detailed aggregate route metrics and shared reachability are available to the standalone planner and to a group requester whose origin is the only routing input. A group requester can fetch their own individual contour even when shared geometry is withheld.

## Flutter handoff

Flutter resolves canonical filters and handles excluded participants. During the search it can render authorized graph edges from the optional expansion sidecar, or Polygon and MultiPolygon reachability contours. The selected venue's authorized personal route uses a separate overlay. [Client verification](../audit/FLUTTER_DATABASE_V2_VERIFICATION.md)

1. Use the canonical filter options and identifiers. Send persistent country and governorate choices with preferences. Send optional `area_ids` on start or restart. Keep the country default, optional venue filters and Balanced strategy available.
2. Present readiness and the separate contextual routing consent. Use the backend's supported-mode and safe-error results. If a participant was excluded for missing routing inputs, show the excluded participant count.
3. Start a requester search, join the authorized room and correlate hints by session, search, batch and input version. Recover the current search and accumulated results after reconnect. Use a fresh idempotency key with the last batch cursor to continue, and the active batch ID to cancel.
4. Fetch `expansion?batch_id=…` for authorized steps and render WGS84 longitude/latitude. Preserve polygon holes and disconnected components. Request `include_networks=true` once for the active batch and fall back to contours when no authorized graph edges are available. Clear superseded geometry and show the latest geometry when reduced motion is enabled.
5. Add pins only from committed results, using distinct branch IDs. Keep earlier pins during continuation or cancellation, and clear a superseded search. Use the personal route endpoint after the user selects a place when a road path is needed.
6. Keep the existing calculation ID for outing handoff. Sorting, spatial eligibility and ranking stay in the backend. Present nullable metrics, an empty result, and retryable failures as distinct states.

## Verification procedure

Prepare a disposable loopback PostgreSQL database named `yalla_test*` with PostGIS, the existing V2 migrations and reference seed data. Set `YALLA_TEST_DATABASE_URL` in the test process. The test bootstrap prevents using a hosted application database. For live routing cases also set `YALLA_TEST_VALHALLA_URL` to the private test router running the pinned Egypt graph. Run the backend suite and typecheck. The HTTP suite validates responses against the served OpenAPI specification and includes Socket.IO audience checks. The live composition fixtures exercise Valhalla and PostGIS together with public Cairo and Giza coordinates.
