# Smart Meetup geographic search

Accepted group members can start a search, recover its published results after reconnecting, and ask for more places. The search initiator can cancel an active batch and apply preferences scoped to their search. Every current member viewing the same search receives the committed physical branches in the same order. The compatibility calculation endpoint uses the same geographic services.

## Geographic search and ranking

1. Resolve current session access and consented starting points. Personal and group privacy policies govern default and temporary locations.
2. PostGIS computes a geography centroid and the greatest spheroidal distance from that centroid to any included origin. The shared region consists of points within the same radius of every origin.
3. Add padding of 1.5, 4, 8, 16, 32 and 64 km until the batch fills or expansion reaches its limit. The `places_location_idx` GiST index narrows candidates to the intersection of conservative bounding boxes. Exact spheroidal distance determines eligibility within each radius.
4. Rank by mean and maximum geographic distance and the spread between participant distances. Balanced, Shortest Distance and Maximum Fairness shift the weights. Optional ranking priorities consider rating and budget. Repetition penalties give comparable categories and brands room while preserving branch identity.
5. Publish up to 10 new places by default, with a maximum of 50 unique places per search. Search for More Places excludes committed branch IDs and preserves earlier batch order.

A worker rechecks inputs and destination points before publishing. Readback checks current access, version and catalog eligibility. Committed pins remain usable for current searches after their individual calculations expire. Outing handoff and the separate route-preview endpoint still require a current calculation. The sole contributing member can see their own geographic shared-area overlay. The group receives a notification with IDs and counts when a batch is committed. Clients reconcile after reconnecting.

## Personal transportation

Opening a recommended place loads `GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation` with `calculation_id` and `input_version`. The server checks the selected result, membership and private-routing consent. The response contains no origins or other participants’ options.

The Valhalla matrix adapter estimates Car, Motorcycle, Bicycle and Walking. Metro and Public Transportation use real multimodal itineraries when transit tiles are available. Metro requires metro for all transit legs. Public Transportation requires an identifiable transit leg.

Available options appear in ascending duration with `isAvailable: true`. The first receives Best, with a stable order for ties. Unavailable options include a reason and null duration and distance. Routing failures stay within place details.

The client uses an account-bound, cancellable request without a persisted snapshot. The backend batches overlapping road requests for the same authorized origin and shares Valhalla concurrency limits. Cache keys use the caller, authorization revision, origin, destination, costing and graph revision. Road measurements use the configured routing TTL. Transit estimates and confirmed no-route results expire within 30 seconds. Transient provider failures can be retried. The server rechecks authorization and the current recommendation after routing. [API contract](../API_CONTRACTS.md#personal-smart-meetup-transportation) · [Routing operations](VALHALLA_ROUTING.md)

## Real Road-Network Branching Animation

When a Smart Meetup search starts, `GET /api/smart-meetups/{sessionId}/road-network` (optional `search_id`) queries the existing `ValhallaClient` `/expansion` (`action: "isochrone"`, `contours: [{ time: 2 }]`, `edge_id`, `pred_edge_id`, `cost`) and `/route` (`auto`) endpoints strictly for already-visible authorized origins (`SELF`, `EXACT`, `APPROXIMATE`; never `HIDDEN`). The backend `MeetupRoadNetworkService` prunes disconnected orphan edges, chains primary trunks toward the convergence center (top search recommendation or centroid of ≥2 visible origins), deduplicates overlapping segments across origins while marking `shared: true`, caches results for 60 s, and degrades gracefully to `{ available: false, segments: [] }` when Valhalla is unavailable or times out. On Flutter, `RoadNetworkBranchEngine` and `ReachabilityMapLayer` progressively illuminate primary trunks, secondary intersection branches, and shared converging roads inside `AppMap` with reduced-motion support and clean timer/`CancelToken` lifecycle.

## Swagger verification

Use the served OpenAPI contract with disposable group memberships and a migrated PostgreSQL/PostGIS database. Check first and continuation batches, a sparse catalog that expands beyond the first radius, group privacy, and ranking for places near two members. Check that the transportation endpoint personalizes results across callers and destinations. Exercise missing consent, stale inputs, unsupported transit, partial provider failures and unchanged place order. The fixture in `backend/tests/meetup-geographic-openapi.test.ts` checks the served API against synthetic provider data.
