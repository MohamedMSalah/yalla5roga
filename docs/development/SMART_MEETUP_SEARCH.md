# Smart Meetup geographic search

Accepted group members can start a requester-owned search, recover it after reconnecting, cancel an active batch and ask for more places. The compatibility calculation endpoint uses the same geographic services. Published results identify physical catalog branches.

## Geographic search and ranking

1. Resolve current session access and consented starting points. Personal and group privacy policies govern default and temporary locations.
2. PostGIS computes a geography centroid and the greatest spheroidal distance from that centroid to any included origin. The shared region consists of points within the same radius of every origin.
3. Add padding of 1.5, 4, 8, 16, 32 and 64 km until the batch fills or expansion reaches its limit. The `places_location_idx` GiST index narrows candidates to the intersection of conservative bounding boxes. Exact spheroidal distance determines eligibility within each radius.
4. Rank by mean and maximum geographic distance and the spread between participant distances. Balanced, Shortest Distance and Maximum Fairness shift the weights. Optional ranking priorities consider rating and budget. Repetition penalties give comparable categories and brands room while preserving branch identity.
5. Publish up to 10 new places by default, with a maximum of 50 unique places per search. Search for More Places excludes committed branch IDs and preserves earlier batch order.

A worker rechecks inputs and destination points before publishing. Readback checks current access, version and catalog eligibility. Expired calculations can retain eligible map pins, while outing handoff and routing require a current calculation. The sole contributing member can see their own shared-area overlay. Socket events carry IDs and counts. Clients reconcile after reconnecting.

## Personal transportation

Opening a recommended place loads `GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation` with `calculation_id` and `input_version`. The server checks the selected result, membership and private-routing consent. The response contains no origins or other participants’ options.

The Valhalla matrix adapter estimates Car, Motorcycle, Bicycle and Walking. Metro and Public Transportation use real multimodal itineraries when transit tiles are available. Metro requires metro for all transit legs. Public Transportation requires an identifiable transit leg.

Available options appear in ascending duration. The first receives Best, with a stable order for ties. Unavailable options have null duration and distance. Routing failures stay within place details.

The client uses an account-bound, cancellable request without a persisted snapshot. The backend batches overlapping road requests for the same authorized origin, shares Valhalla concurrency limits and caches measurements by graph, authorization scope and coordinates. Road measurements use the configured routing TTL. Successful transit estimates expire after 30 seconds. The server rechecks authorization and the current recommendation after routing. [API contract](../API_CONTRACTS.md#personal-smart-meetup-transportation) · [Routing operations](VALHALLA_ROUTING.md)

## Swagger verification

Use the served OpenAPI contract with disposable group memberships and a migrated PostgreSQL/PostGIS database. Check first and continuation batches, a sparse catalog that expands beyond the first radius, group privacy, and ranking for places near two members. Check that the transportation endpoint personalizes results across callers and destinations. Exercise missing consent, stale inputs, unsupported transit, partial provider failures and unchanged place order. The fixture in `backend/tests/meetup-geographic-openapi.test.ts` checks the served API against synthetic provider data.
