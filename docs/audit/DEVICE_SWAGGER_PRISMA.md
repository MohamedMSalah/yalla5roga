# Swagger, Flutter and Prisma observations

16 December 2026. Generated from request templates and operation timings. [Interpretation, limitations and reproduction](STARTUP_AND_PERFORMANCE_2026_12.md).

The isolated series observed a 2xx response on **213 of 214** documented operations. The normal server readiness check is reported separately. Every route has an anonymous sample in the [contract matrix](STARTUP_API_MATRIX.md).

Isolated HTTP observations total 1347 including negative cases and helpers. A targeted rerun replaces the earlier observations of the same test file. The final table retains slow operations from those earlier runs for comparison.

Milliseconds are backend wall time. DB totals sum Prisma client operations, which may overlap. No values here represent pure PostgreSQL execution. A dash means no sample. The two A56 observation windows may include foreground returns and automatic retries. They do not count unique button taps.

## Physical Flutter traffic on the guarded server

|Operation|Samples|Status × count|Median|Max|Auth median|DB sum median|Calls per request|Slow calls|
|---|---|---|---|---|---|---|---|---|
|GET /api/groups/cuser|5|200×5|686.35|1770.32|135.34|681.73|3|15|
|GET /api/notifications/preferences|3|200×3|703.05|796.81|137.33|695.32|2|6|
|GET /api/notifications/sync|3|200×3|1637.20|1669.15|1365.20|1458.24|2|6|
|GET /api/outings/cuser|5|200×5|413.79|474.79|135.25|411.80|2|10|
|GET /api/outings/drafts|3|200×3|1472.58|1721.96|1205.01|1469.74|2|6|
|GET /api/outings/saved|2|200×2|340.12|404.15|136.21|335.92|2|4|
|GET /api/places/saved|2|200×2|398.64|398.77|132.80|395.27|2|4|
|GET /api/places/version|2|200×2|346.17|419.94|—|333.24|1|2|
|GET /api/users/cuser|4|200×4|402.83|544.76|134.69|398.48|2|8|
|GET /api/users/cuser/locations|6|500×6|816.64|1457.90|149.44|547.01|2|12|

## Read-only guard refusals

|Template|Requests|Result|
|---|---|---|
|GET /health/ready|2|BLOCKED|
|GET unmatched|30|BLOCKED|
|POST /api/users/cuser/fcm-token|13|BLOCKED|
|POST /api/users/sync|3|BLOCKED|

The guard rejected non-allowlisted operations before Express. The unmatched GET target was not recorded. The readiness guard rejection was an intentional preflight check. No inference about the original endpoint follows from these refusals.

## Shared read-only comparisons

|Workload|N before / after|Median before|Median after|Calls before / after|Before status|After status|
|---|---|---|---|---|---|---|
|GET /api/places/version|6 / 6|134.43|139.19|1 / 1|200×6|200×6|
|GET /api/places/categories|6 / 6|207.03|214.08|1 / 1|200×6|200×6|
|GET /api/places/vibes|6 / 6|201.98|204.76|1 / 1|200×6|200×6|
|GET /api/places/geography|6 / 6|268.39|276.03|3 / 3|200×6|200×6|
|GET /api/places|6 / 6|386.06|398.92|1 / 1|200×6|200×6|
|GET /api/places/changes · bootstrap|6 / 6|1379.44|1072.07|5 / 3|200×6|200×6|
|GET /api/routing/capabilities|6 / 6|1.37|1.96|0 / 0|200×6|200×6|
|Completed legacy cursor|8 / 8|1193.85|537.37|6 / 1|200×8|200×8|
|Completed compact cursor|8 / 8|662.28|536.65|3,2 / 2,1|200×8|200×8|

Six OpenAPI repetitions per public route. Eight repetitions per completed-cursor format using the version returned by the server, including the first request. No p95 or p99 claim from these small series. In this run swagger identifies scripted OpenAPI requests, internal_reported labels the legacy delta and external labels the compact delta. These labels describe request metadata only.

## Initial shared Prisma observations

|Source and route|Prisma operation|N|Median|Max|≥100 ms|≥500 ms|Errors|
|---|---|---|---|---|---|---|---|
|external · GET /api/places/changes|catalog_changes.findMany|8|133.00|134.95|8|0|0|
|external · GET /api/places/changes|catalog_state.findUniqueOrThrow|8|132.92|157.53|8|0|0|
|external · GET /api/places/changes|raw.$queryRaw|1|321.75|321.75|1|0|0|
|external · GET /api/places/version|catalog_state.findUniqueOrThrow|2|266.04|266.54|2|0|0|
|flutter · GET /api/groups/cuser|groups.findMany|3|265.73|336.57|3|0|0|
|flutter · GET /api/groups/cuser|raw.$queryRaw|6|135.08|274.35|6|0|0|
|flutter · GET /api/notifications/preferences|raw.$queryRaw|2|197.89|264.55|2|0|0|
|flutter · GET /api/notifications/preferences|users.findUniqueOrThrow|2|396.40|529.15|2|1|0|
|flutter · GET /api/notifications/sync|raw.$queryRaw|4|263.16|1192.77|4|1|0|
|flutter · GET /api/outings/cuser|outings.findMany|3|268.32|332.95|3|0|0|
|flutter · GET /api/outings/cuser|raw.$queryRaw|3|133.95|138.63|3|0|0|
|flutter · GET /api/outings/drafts|outing_drafts.findMany|2|264.87|265.69|2|0|0|
|flutter · GET /api/outings/drafts|raw.$queryRaw|2|667.31|1204.04|2|1|0|
|flutter · GET /api/outings/saved|raw.$queryRaw|2|134.47|137.12|2|0|0|
|flutter · GET /api/outings/saved|saved_outings.findMany|2|201.44|267.82|2|0|0|
|flutter · GET /api/places/saved|raw.$queryRaw|2|131.56|131.95|2|0|0|
|flutter · GET /api/places/saved|saved_places.findMany|2|263.71|263.96|2|0|0|
|flutter · GET /api/places/version|catalog_state.findUniqueOrThrow|2|333.24|401.03|2|0|0|
|flutter · GET /api/users/cuser/locations|raw.$queryRaw|6|143.14|602.81|6|1|3|
|flutter · GET /api/users/cuser|raw.$queryRaw|3|131.50|135.24|3|0|0|
|flutter · GET /api/users/cuser|users.findUnique|3|265.17|265.25|3|0|0|
|internal_reported · GET /api/places/changes|brands.findMany|8|396.67|527.92|8|1|0|
|internal_reported · GET /api/places/changes|catalog_changes.findMany|8|132.87|272.76|8|0|0|
|internal_reported · GET /api/places/changes|catalog_state.findUniqueOrThrow|8|132.33|135.27|8|0|0|
|internal_reported · GET /api/places/changes|place_categories.findMany|8|396.50|527.81|8|1|0|
|internal_reported · GET /api/places/changes|place_images.findMany|8|132.31|263.44|8|0|0|
|internal_reported · GET /api/places/changes|vibes.findMany|8|396.43|527.75|8|1|0|
|read-only connection check|raw.$queryRaw|1|1252.23|1252.23|1|1|0|
|schema_and_deleted_accounts|raw.$queryRaw|1|267.89|267.89|1|0|0|
|swagger · GET /api/places/categories|place_categories.findMany|6|203.11|287.20|6|0|0|
|swagger · GET /api/places/changes|brands.findMany|6|592.83|796.22|6|3|0|
|swagger · GET /api/places/changes|catalog_state.findUniqueOrThrow|6|133.24|263.32|6|0|0|
|swagger · GET /api/places/changes|place_categories.findMany|6|592.61|796.08|6|3|0|
|swagger · GET /api/places/changes|raw.$queryRaw|6|254.20|323.85|6|0|0|
|swagger · GET /api/places/changes|vibes.findMany|6|592.46|796.00|6|3|0|
|swagger · GET /api/places/geography|areas.findMany|6|266.13|309.82|6|0|0|
|swagger · GET /api/places/geography|countries.findMany|6|263.44|395.33|6|0|0|
|swagger · GET /api/places/geography|governorates.findMany|6|199.11|399.03|6|0|0|
|swagger · GET /api/places/version|catalog_state.findUniqueOrThrow|6|132.56|396.50|6|0|0|
|swagger · GET /api/places/vibes|vibes.findMany|6|199.55|267.43|6|0|0|
|swagger · GET /api/places|raw.$queryRaw|6|383.04|2419.04|6|3|0|

## Repeat shared Prisma observations

|Source and route|Prisma operation|N|Median|Max|≥100 ms|≥500 ms|Errors|
|---|---|---|---|---|---|---|---|
|external · GET /api/places/changes|catalog_state.findUniqueOrThrow|8|134.00|138.68|8|0|0|
|external · GET /api/places/changes|raw.$queryRaw|1|328.83|328.83|1|0|0|
|external · GET /api/places/version|catalog_state.findUniqueOrThrow|2|139.18|143.40|2|0|0|
|flutter · GET /api/groups/cuser|groups.findMany|2|273.62|275.84|2|0|0|
|flutter · GET /api/groups/cuser|raw.$queryRaw|4|276.19|1208.25|4|1|0|
|flutter · GET /api/notifications/preferences|raw.$queryRaw|1|135.79|135.79|1|0|0|
|flutter · GET /api/notifications/preferences|users.findUniqueOrThrow|1|559.52|559.52|1|1|0|
|flutter · GET /api/notifications/sync|raw.$queryRaw|2|751.78|1232.02|2|1|0|
|flutter · GET /api/outings/cuser|outings.findMany|2|277.49|277.81|2|0|0|
|flutter · GET /api/outings/cuser|raw.$queryRaw|2|135.30|135.96|2|0|0|
|flutter · GET /api/outings/drafts|outing_drafts.findMany|1|273.99|273.99|1|0|0|
|flutter · GET /api/outings/drafts|raw.$queryRaw|1|1250.52|1250.52|1|1|0|
|flutter · GET /api/users/cuser/locations|raw.$queryRaw|6|278.77|604.76|6|2|3|
|flutter · GET /api/users/cuser|raw.$queryRaw|1|266.67|266.67|1|0|0|
|flutter · GET /api/users/cuser|users.findUnique|1|269.92|269.92|1|0|0|
|internal_reported · GET /api/places/changes|catalog_state.findUniqueOrThrow|8|134.02|137.32|8|0|0|
|read-only connection check|raw.$queryRaw|1|1449.01|1449.01|1|1|0|
|schema_and_deleted_accounts|raw.$queryRaw|1|270.45|270.45|1|0|0|
|swagger · GET /api/places/categories|place_categories.findMany|6|210.59|273.97|6|0|0|
|swagger · GET /api/places/changes|brands.findMany|6|217.28|282.97|6|0|0|
|swagger · GET /api/places/changes|catalog_state.findUniqueOrThrow|6|147.46|269.11|6|0|0|
|swagger · GET /api/places/changes|raw.$queryRaw|6|256.03|324.20|6|0|0|
|swagger · GET /api/places/geography|areas.findMany|6|204.80|276.10|6|0|0|
|swagger · GET /api/places/geography|countries.findMany|6|202.73|412.69|6|0|0|
|swagger · GET /api/places/geography|governorates.findMany|6|202.36|406.32|6|0|0|
|swagger · GET /api/places/version|catalog_state.findUniqueOrThrow|6|136.63|407.65|6|0|0|
|swagger · GET /api/places/vibes|vibes.findMany|6|201.76|270.72|6|0|0|
|swagger · GET /api/places|raw.$queryRaw|6|395.46|686.22|6|3|0|

The per-operation table below separates phone observations from the isolated suite. A 2xx means the fixture received a successful HTTP response. It does not verify every response field or actor. HTTP 4xx and 5xx observations include deliberate negative tests. Latencies and call counts in this table cover only the isolated 2xx samples. The anonymous column is a separate run.

## Per-operation evidence

|Operation|Anonymous|A56|Isolated status × count|2xx median|2xx max|2xx max calls|2xx max DB sum|2xx fixture|
|---|---|---|---|---|---|---|---|---|
|GET /|200×1|—|200×1|0.78|0.78|0|0.00|observability-contract|
|GET /health|200×1|—|200×1|40.68|40.68|1|37.86|observability-contract|
|GET /health/infrastructure|404×1|—|200×1, 404×1, 503×2|35.59|35.59|0|0.00|infrastructure-health|
|POST /api/users/sync|401×1|—|200×1, 401×1|3.78|3.78|2|1.54|observability-workflows|
|GET /api/users/cuser|401×1|200×4|200×2, 401×3|4.89|7.44|2|5.18|account-deletion, observability-workflows|
|PATCH /api/users/cuser|401×1|—|200×1, 401×1|11.58|11.58|3|3.27|observability-workflows|
|DELETE /api/users/cuser|401×1|—|202×5, 401×1, 403×3|152.71|440.70|81|178.88|saved-locations, account-deletion|
|GET /api/users|401×1|—|200×1, 401×1|5.01|5.01|2|2.88|observability-workflows|
|GET /api/users/{id}|401×1|—|200×1, 401×1|51.40|51.40|2|48.87|observability-workflows|
|DELETE /api/users/{id}|401×1|—|202×1, 401×1, 403×1|1.45|1.45|0|0.00|account-deletion|
|POST /api/users/cuser/fcm-token|401×1|—|201×5, 401×1|6.20|16.74|3|4.71|observability-workflows, notification-sync-swagger|
|DELETE /api/users/cuser/fcm-token|401×1|—|200×3, 401×1|3.78|11.61|2|10.60|observability-workflows, notification-sync-swagger|
|DELETE /api/users/cuser/fcm-token/{token}|401×1|—|200×1, 401×1|2.16|2.16|2|1.19|observability-workflows|
|GET /api/places/saved|401×1|200×2|200×3, 401×1|26.83|30.13|3|27.64|outings-v2-http, catalog-v2.database|
|POST /api/places/{id}/save|401×1|—|201×3, 401×1|42.91|54.79|3|52.71|saved-locations, outings-v2-http, catalog-v2.database|
|DELETE /api/places/{id}/save|401×1|—|200×3, 401×1|10.52|12.02|2|9.14|saved-locations, outings-v2-http, catalog-v2.database|
|PATCH /api/places/{id}/save|401×1|—|200×3, 400×1, 401×2, 404×2|8.34|11.40|2|10.09|saved-locations, catalog-v2.database|
|POST /api/places/geocoding|401×1|—|200×1, 401×1|2.99|2.99|1|0.90|observability-workflows|
|GET /api/places/nearby|400×1|—|200×1, 400×1|27.90|27.90|1|24.76|catalog-v2.database|
|GET /api/places|200×1|—|200×6, 400×1|42.98|69.71|1|66.50|observability-contract, observability-workflows, catalog-v2.database|
|POST /api/places|401×1|—|201×1, 401×2, 403×1|136.77|136.77|23|115.76|catalog-v2.database|
|GET /api/places/{id}|404×1|—|200×4, 404×3|23.89|82.16|1|76.60|saved-locations, catalog-v2.database|
|PATCH /api/places/{id}|401×1|—|200×1, 401×1|47.88|47.88|13|38.06|catalog-v2.database|
|DELETE /api/places/{id}|401×1|—|200×1, 401×1|85.51|85.51|15|76.08|catalog-v2.database|
|GET /api/places/{id}/hours|404×1|—|200×1, 400×1|11.43|11.43|3|6.45|catalog-v2.database|
|PUT /api/places/{id}/hours|401×1|—|200×1, 401×1|22.71|22.71|9|15.44|catalog-v2.database|
|DELETE /api/places/{id}/hours/{hourId}|401×1|—|200×1, 401×1|18.37|18.37|7|10.26|catalog-v2.database|
|GET /api/places/{id}/images|404×1|—|200×2, 400×1|11.95|12.61|3|9.49|catalog-v2.database|
|POST /api/places/{id}/images|401×1|—|201×2, 401×1|22.42|23.72|9|16.67|catalog-v2.database|
|DELETE /api/places/{id}/images/{imageId}|401×1|—|200×1, 401×1|7.91|7.91|4|4.60|catalog-v2.database|
|GET /api/places/{id}/prices|404×1|—|200×1, 400×1|7.70|7.70|3|4.72|catalog-v2.database|
|POST /api/places/{id}/prices|401×1|—|201×1, 401×1|15.85|15.85|6|10.51|catalog-v2.database|
|DELETE /api/places/{id}/prices/{priceId}|401×1|—|200×1, 401×1|11.02|11.02|4|4.90|catalog-v2.database|
|GET /api/outings/{id}/vote-options|401×1|—|200×8, 401×1|13.50|26.34|7|20.74|meetup-results, observability-workflows, outings-v2-http|
|POST /api/outings/{id}/vote-options|401×1|—|201×3, 401×1, 403×1|36.87|66.27|15|57.83|observability-workflows, outings-v2-http|
|PUT /api/outings/{id}/vote-options|401×1|—|200×1, 401×1|22.02|22.02|16|16.64|observability-workflows|
|DELETE /api/outings/{id}/vote-options/{optionId}|401×1|—|200×2, 401×1|21.52|23.84|12|17.47|observability-workflows, outings-v2-http|
|PUT /api/outings/{id}/votes|401×1|—|200×6, 401×1, 403×1, 409×1|19.77|62.56|12|47.87|observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|GET /api/outings/{id}/votes|401×1|—|200×1, 401×1, 403×1|10.72|10.72|6|8.60|observability-workflows|
|POST /api/outings/{id}/votes|401×1|—|201×1, 401×1, 403×1|23.10|23.10|13|16.46|outings-v2-http|
|DELETE /api/outings/{id}/votes|401×1|—|200×1, 401×1|14.01|14.01|12|10.20|observability-workflows|
|DELETE /api/outings/{id}/votes/{optionId}|401×1|—|200×1, 401×1|14.95|14.95|12|10.63|observability-workflows|
|GET /api/outings/{id}/voting-state|401×1|—|200×5, 401×1|19.64|74.04|8|64.17|observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|POST /api/outings/{id}/tie-break|401×1|—|200×1, 401×1, 403×1|30.23|30.23|18|22.74|observability-workflows|
|PUT /api/outings/{id}/confirmed-venue|401×1|—|200×1, 401×1|34.42|34.42|22|26.95|observability-workflows|
|POST /api/outings/{id}/voting/revote|401×1|—|200×1, 401×1|34.27|34.27|16|24.80|outings-v2-http|
|GET /api/outings/saved|401×1|200×2|200×1, 401×1|5.80|5.80|2|4.18|outings-v2-http|
|POST /api/outings/{id}/save|401×1|—|201×1, 401×1|11.13|11.13|4|8.82|outings-v2-http|
|DELETE /api/outings/{id}/save|401×1|—|200×1, 401×1|4.26|4.26|2|2.77|outings-v2-http|
|GET /api/outings/{id}/attendance|401×1|—|200×3, 401×1|89.11|162.00|6|161.65|observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|PUT /api/outings/{id}/attendance|401×1|—|200×3, 401×1, 403×2|57.15|65.68|16|58.18|observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|GET /api/outings/{id}/guests|401×1|—|200×1, 401×1|13.45|13.45|5|10.61|outings-v2-http|
|POST /api/outings/{id}/guests|401×1|—|201×1, 401×1|25.16|25.16|9|18.21|outings-v2-http|
|DELETE /api/outings/{id}/guests/{userId}|401×1|—|200×1, 401×1|19.55|19.55|6|11.30|outings-v2-http|
|POST /api/outings/{id}/invitations/accept|401×1|—|200×2, 401×1|27.50|36.26|12|24.38|outings-v2-http|
|POST /api/outings/{id}/invitations/decline|401×1|—|200×1, 401×1|31.41|31.41|10|23.34|outings-v2-http|
|GET /api/outings/{id}/arrivals|401×1|—|200×2, 401×1|11.22|11.86|5|12.16|observability-workflows, outings-v2-http|
|PUT /api/outings/{id}/arrivals/self|401×1|—|200×3, 401×1, 403×2|19.32|19.73|8|14.85|observability-workflows, outings-v2-http|
|GET /api/outings/drafts|401×1|200×3|200×1, 401×1|4.75|4.75|2|3.30|outings-v2-http|
|POST /api/outings/drafts|401×1|—|201×1, 401×1|29.95|29.95|13|22.06|outings-v2-http|
|PATCH /api/outings/drafts/{id}|401×1|—|200×1, 401×1, 409×1|18.56|18.56|7|11.80|outings-v2-http|
|DELETE /api/outings/drafts/{id}|401×1|—|200×1, 401×1|11.51|11.51|5|7.84|outings-v2-http|
|GET /api/outings/cuser|401×1|200×5|200×2, 401×2|8.52|10.85|2|7.26|observability-workflows, outings-v2-http|
|GET /api/outings|401×1|—|200×1, 401×1|9.39|9.39|3|6.91|observability-workflows|
|POST /api/outings|401×1|—|201×15, 400×6, 401×1, 403×2, 404×1, 409×2|100.70|521.36|63|454.01|group-activity, meetup-results, observability-workflows, outings-v2-http, meetup-incremental-swagger, flutter-social-v2-smoke|
|POST /api/outings/{id}/cancel|401×1|—|200×2, 401×1|21.20|22.80|13|17.30|group-activity, outings-v2-http|
|GET /api/outings/{id}|401×1|—|200×5, 401×1, 403×3|9.96|12.20|3|7.86|meetup-results, account-deletion, observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|PATCH /api/outings/{id}|401×1|—|200×1, 401×1|39.21|39.21|10|31.92|observability-workflows|
|DELETE /api/outings/{id}|401×1|—|200×2, 401×1|28.10|33.21|6|28.65|group-activity, outings-v2-http|
|PATCH /api/outings/{id}/activity-view|401×1|—|200×4, 401×1, 403×1|11.29|16.20|6|6.18|group-activity|
|GET /api/outings/{outingId}/messages|401×1|—|200×4, 401×1, 403×2|6.10|11.27|3|9.74|observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|POST /api/outings/{outingId}/messages|401×1|—|201×10, 401×1, 409×1|24.09|80.40|14|71.76|group-activity, observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|PATCH /api/outings/{outingId}/read|401×1|—|200×5, 401×1, 403×1|14.10|39.64|8|33.40|group-activity, observability-workflows, outings-v2-http, flutter-social-v2-smoke|
|PATCH /api/outings/{outingId}/messages/{messageId}|401×1|—|200×2, 401×1, 403×1|24.33|28.29|16|20.40|observability-workflows, outings-v2-http|
|DELETE /api/outings/{outingId}/messages/{messageId}|401×1|—|200×3, 401×1, 403×1|24.40|28.12|16|18.30|group-activity, observability-workflows, outings-v2-http|
|GET /api/notifications|401×1|—|200×1, 400×1, 401×1|8.86|8.86|3|10.69|observability-workflows|
|GET /api/notifications/sync|401×1|200×3|200×10, 400×2, 401×2|3.91|15.56|2|11.40|notification-sync-swagger, flutter-social-v2-smoke|
|PATCH /api/notifications/read|401×1|—|200×2, 401×2|20.32|26.58|3|5.35|observability-workflows, notification-sync-swagger|
|PATCH /api/notifications/{id}/read|401×1|—|200×1, 401×2, 403×2|9.66|9.66|5|6.92|observability-workflows|
|GET /api/notifications/preferences|401×1|200×3|200×4, 401×2|5.49|19.11|2|11.65|observability-workflows, notification-preferences|
|PATCH /api/notifications/preferences|401×1|—|200×3, 400×2, 401×1|8.37|9.33|2|6.71|observability-workflows, notification-preferences|
|GET /api/notifications/{id}/system-payload|401×1|—|200×1, 401×2, 403×1|10.02|10.02|5|6.79|observability-workflows|
|POST /api/media/upload-url|401×1|—|201×3, 401×1, 403×1|13.50|69.65|2|28.32|observability-workflows, catalog-v2.database|
|POST /api/media/signed-urls|400×1|—|200×1, 400×1|15.75|15.75|3|12.05|catalog-v2.database|
|POST /api/media/{id}/confirm|401×1|—|200×2, 400×1, 401×1, 404×2|17.97|19.34|3|11.10|observability-workflows, catalog-v2.database|
|GET /api/media/{id}/url|404×1|—|200×2, 400×1, 403×3, 404×3|9.36|13.66|3|11.74|observability-workflows, catalog-v2.database|
|DELETE /api/media/{id}|401×1|—|200×2, 401×1|34.01|36.94|11|29.12|observability-workflows, catalog-v2.database|
|GET /api/invitations|401×1|—|200×2, 401×1|4.32|4.97|2|3.24|observability-workflows|
|POST /api/invitations/{invitationId}/accept|401×1|—|200×2, 401×1, 403×1|13.18|23.64|20|18.04|observability-workflows|
|POST /api/invitations/{invitationId}/decline|401×1|—|200×1, 401×1|26.61|26.61|12|17.13|observability-workflows|
|GET /api/groups/{id}/members|401×1|—|200×2, 401×1|59.29|110.41|4|102.45|observability-workflows, flutter-social-v2-smoke|
|POST /api/groups/{id}/members|401×1|—|201×1, 401×1|28.31|28.31|16|20.19|observability-workflows|
|DELETE /api/groups/{id}/members/{userId}|401×1|—|200×3, 401×1|26.23|26.97|15|20.17|location-privacy, observability-workflows|
|POST /api/groups/{id}/invitations|401×1|—|201×3, 401×1, 403×1, 409×1|33.79|49.87|22|36.01|observability-workflows|
|DELETE /api/groups/{id}/pending-memberships/{invitationId}|401×1|—|200×1, 401×1|9.10|9.10|5|5.47|observability-workflows|
|GET /api/groups/cuser|401×1|200×5|200×13, 401×1|7.12|486.28|3|469.60|group-activity, observability-workflows, flutter-social-v2-smoke|
|GET /api/groups|401×1|—|200×1, 401×1|30.19|30.19|3|28.28|observability-workflows|
|POST /api/groups|401×1|—|201×2, 401×1|18.44|28.10|5|17.75|observability-workflows|
|GET /api/groups/{id}|401×1|—|200×3, 401×1, 403×2|18.73|20.00|5|16.85|group-activity, observability-workflows, flutter-social-v2-smoke|
|PATCH /api/groups/{id}|401×1|—|200×1, 401×1, 403×1|19.28|19.28|10|14.53|observability-workflows|
|DELETE /api/groups/{id}|401×1|—|200×1, 401×1, 409×1|19.51|19.51|8|12.07|observability-workflows|
|POST /api/auth/login|400×1|—|200×2, 400×22, 401×1, 413×1, 415×1, 429×1|237.82|238.48|6|4.91|auth-swagger-flow|
|POST /api/auth/signup|400×1|—|201×1, 400×1, 409×1|512.99|512.99|13|41.18|auth-swagger-flow|
|POST /api/auth/change-password|401×1|—|200×1, 401×1|492.93|492.93|5|17.74|auth-swagger-flow|
|POST /api/auth/verify-password|401×1|—|200×1, 401×1|229.19|229.19|2|1.86|auth-swagger-flow|
|POST /api/auth/recovery/start|400×1|—|200×1, 400×1|15.88|15.88|7|10.87|auth-swagger-flow|
|POST /api/auth/recovery/verify|400×1|—|200×1, 400×1|14.96|14.96|7|10.22|auth-swagger-flow|
|POST /api/auth/recovery/reset|400×1|—|200×1, 400×1, 401×1|255.15|255.15|9|14.19|auth-swagger-flow|
|GET /api/places/changes|200×1|—|200×11, 400×1|13.06|66.63|11|255.27|catalog-v2.database|
|GET /api/places/recommendations|200×1|—|200×1, 400×1|15.46|15.46|2|12.93|catalog-v2.database|
|GET /api/places/geojson|400×1|—|200×1, 400×1|28.21|28.21|1|26.12|catalog-v2.database|
|GET /api/places/categories|200×1|—|200×2|6.59|6.84|1|3.96|observability-contract, catalog-v2.database|
|GET /api/places/vibes|200×1|—|200×2|3.55|4.15|1|1.90|observability-contract, catalog-v2.database|
|GET /api/places/geography|200×1|—|200×2|28.33|48.52|3|95.15|observability-contract, catalog-v2.database|
|GET /api/places/licenses|200×1|—|200×3|7.20|58.22|0|0.00|observability-contract, catalog-v2.database|
|GET /api/places/version|200×1|200×2|200×3, 304×1|4.27|7.85|1|2.72|observability-contract, catalog-v2.database|
|GET /api/places/sync/status|401×1|—|200×1, 401×1|53.09|53.09|4|97.71|catalog-v2.database|
|GET /api/places/sync/history|401×1|—|200×2, 401×1|11.68|12.43|2|9.81|catalog-v2.database|
|POST /api/places/sync|401×1|—|200×2, 401×1, 403×1|177.00|230.15|44|195.60|catalog-v2.database|
|GET /api/place-brands/{id}|404×1|—|200×1, 400×1|6.64|6.64|1|5.23|catalog-v2.database|
|GET /api/place-brands/{id}/branches|404×1|—|200×1, 400×1|46.85|46.85|2|44.64|catalog-v2.database|
|GET /api/places/{placeId}/ratings|404×1|—|200×1, 400×1|4.51|4.51|1|1.80|catalog-v2.database|
|GET /api/places/{placeId}/reviews|404×1|—|200×2, 400×1|10.34|14.24|5|9.55|catalog-v2.database|
|GET /api/places/{placeId}/my-rating|401×1|—|200×1, 401×1|7.10|7.10|2|5.24|catalog-v2.database|
|PUT /api/places/{placeId}/my-rating|401×1|—|200×1, 401×1|27.42|27.42|6|19.68|catalog-v2.database|
|PATCH /api/places/{placeId}/my-rating|401×1|—|200×1, 401×1|21.71|21.71|6|16.75|catalog-v2.database|
|DELETE /api/places/{placeId}/my-rating|401×1|—|200×1, 401×1|6.35|6.35|4|3.78|catalog-v2.database|
|POST /api/places/{placeId}/reviews/{reviewId}/report|401×1|—|200×1, 401×1|13.32|13.32|5|8.53|catalog-v2.database|
|PUT /api/places/{placeId}/reviews/{reviewId}/block|401×1|—|200×1, 401×1|12.49|12.49|4|4.65|catalog-v2.database|
|GET /api/places/review-blocks|401×1|—|200×1, 401×1|3.68|3.68|2|1.98|catalog-v2.database|
|DELETE /api/places/review-blocks/{id}|401×1|—|200×1, 401×1|4.83|4.83|2|2.33|catalog-v2.database|
|GET /api/places/review-reports|401×1|—|200×1, 401×1|5.92|5.92|3|3.53|catalog-v2.database|
|PATCH /api/places/review-reports/{id}/dismiss|401×1|—|200×1, 401×1|4.77|4.77|2|2.90|catalog-v2.database|
|PATCH /api/places/{placeId}/reviews/{reviewId}/moderation|401×1|—|200×2, 401×1|15.20|17.90|6|8.64|catalog-v2.database|
|GET /api/users/me/transportation-preferences|401×1|—|200×4, 401×2|3.74|5.24|2|3.06|saved-locations|
|PATCH /api/users/me/transportation-preferences|401×1|—|200×2, 400×3, 401×2|7.06|10.36|2|7.73|saved-locations|
|GET /api/routing/capabilities|200×1|—|200×3|3.89|39.54|0|0.00|saved-locations, routing-swagger, observability-contract|
|GET /api/users/cuser/locations|401×1|500×6|200×2, 401×2|16.31|19.39|4|13.21|cuser-location-settings|
|POST /api/users/cuser/locations|401×1|—|201×3, 400×1, 401×2|12.06|16.30|5|11.24|cuser-location-settings|
|PUT /api/users/cuser/locations/default|401×1|—|200×4, 401×2, 404×1|87.87|206.55|5|200.89|cuser-location-settings|
|GET /api/users/cuser/locations/{locationId}|401×1|—|200×1, 401×2, 404×1|11.32|11.32|3|5.10|cuser-location-settings|
|PATCH /api/users/cuser/locations/{locationId}|401×1|—|200×1, 401×2, 404×1|11.86|11.86|3|6.35|cuser-location-settings|
|DELETE /api/users/cuser/locations/{locationId}|401×1|—|200×2, 401×2, 404×1|14.04|16.76|9|11.81|cuser-location-settings|
|GET /api/users/me/saved-locations|401×1|—|200×8, 401×2|8.08|12.17|3|8.58|saved-locations|
|POST /api/users/me/saved-locations|401×1|—|201×9, 400×5, 401×1, 404×2|19.83|154.71|9|151.01|saved-locations, location-privacy|
|GET /api/users/me/saved-locations/{id}|401×1|—|200×3, 401×1, 404×2|6.15|10.56|3|6.59|saved-locations|
|PATCH /api/users/me/saved-locations/{id}|401×1|—|200×8, 400×4, 401×1, 404×2, 409×1|8.55|13.50|6|7.73|saved-locations, location-privacy|
|DELETE /api/users/me/saved-locations/{id}|401×1|—|200×4, 401×1, 404×1|8.92|12.73|7|9.38|saved-locations|
|GET /api/users/me/default-starting-location|401×1|—|200×12, 401×1|4.11|12.59|3|7.80|saved-locations, location-privacy|
|PUT /api/users/me/default-starting-location|401×1|—|200×25, 401×1, 404×1, 409×5|22.63|175.27|5|170.62|smart-meetup-realtime, saved-locations, location-privacy|
|DELETE /api/users/me/default-starting-location|401×1|—|200×1, 401×1, 409×1|8.48|8.48|5|3.11|saved-locations|
|GET /api/users/cuser/location-preferences|401×1|—|200×4, 401×2|15.09|26.86|4|7.11|saved-locations, cuser-location-settings|
|PATCH /api/users/cuser/location-preferences|401×1|—|200×1, 401×2|34.99|34.99|4|28.73|cuser-location-settings|
|PUT /api/users/cuser/location-preferences/privacy|401×1|—|200×1, 401×2, 409×1|14.68|14.68|6|6.16|cuser-location-settings|
|PUT /api/users/cuser/location-preferences/transportation|401×1|—|200×1, 401×2, 409×1|7.86|7.86|4|3.77|cuser-location-settings|
|PUT /api/users/cuser/location-preferences/private-routing|401×1|—|200×2, 401×2, 409×1|11.03|11.68|7|6.35|cuser-location-settings|
|GET /api/users/cuser/group-location-privacy|401×1|—|200×2, 401×2|7.43|8.50|4|4.94|cuser-location-settings|
|GET /api/groups/{groupId}/cuser/location-privacy|401×1|—|200×2, 401×2, 403×1|22.38|35.83|6|22.91|cuser-location-settings|
|PUT /api/groups/{groupId}/cuser/location-privacy|401×1|—|200×3, 400×1, 401×2, 403×1, 409×1|9.46|21.06|7|6.16|cuser-location-settings|
|DELETE /api/groups/{groupId}/cuser/location-privacy|401×1|—|200×2, 401×2, 403×1|9.74|10.07|8|6.63|cuser-location-settings|
|GET /api/users/cuser/location-preferences/private-routing/excluded-groups|401×1|—|200×1, 401×2|3.02|3.02|2|1.73|cuser-location-settings|
|PUT /api/users/cuser/location-preferences/private-routing/excluded-groups/{groupId}|401×1|—|200×1, 401×2|14.26|14.26|8|10.44|cuser-location-settings|
|DELETE /api/users/cuser/location-preferences/private-routing/excluded-groups/{groupId}|401×1|—|200×1, 401×2|17.26|17.26|8|6.89|cuser-location-settings|
|GET /api/users/me/location-privacy|401×1|—|200×1, 401×2|35.07|35.07|3|8.69|location-privacy|
|PATCH /api/users/me/location-privacy|401×1|—|200×1, 400×1, 401×2|7.35|7.35|5|3.98|location-privacy|
|PUT /api/users/me/location-consent|401×1|—|200×8, 400×1, 401×2, 409×1|15.51|36.60|6|14.13|smart-meetup-realtime, starting-location-overrides, location-privacy|
|DELETE /api/users/me/location-consent|401×1|—|200×4, 401×2|16.17|26.91|6|11.96|smart-meetup-realtime, starting-location-overrides, location-privacy|
|GET /api/users/me/location-consent/excluded-groups|401×1|—|200×3, 401×2|2.39|2.94|2|1.76|location-privacy|
|PUT /api/users/me/location-consent/excluded-groups/{groupId}|401×1|—|200×4, 401×2, 403×2|15.96|22.16|8|11.47|starting-location-overrides, location-privacy|
|DELETE /api/users/me/location-consent/excluded-groups/{groupId}|401×1|—|200×3, 401×2, 403×1|9.30|10.30|8|6.88|starting-location-overrides, location-privacy|
|GET /api/groups/{groupId}/members/{userId}/starting-location-area|401×1|—|200×6, 401×2, 403×3, 404×1|11.23|53.36|8|15.39|location-privacy|
|GET /api/smart-meetups/{sessionId}/results|401×1|—|200×7, 401×2, 403×1|22.47|31.89|18|24.36|smart-meetup-realtime, meetup-results|
|POST /api/smart-meetups/{sessionId}/calculate|401×1|—|200×25, 400×1, 401×2, 403×1, 409×5|257.21|734.44|92|706.66|meetup-discovery-swagger, routing-swagger, meetup-results|
|GET /api/smart-meetups/{sessionId}/calculations/{calculationId}|401×1|—|200×7, 401×2, 403×1, 404×1|27.57|61.97|19|51.72|meetup-discovery-swagger, meetup-results, meetup-incremental-swagger|
|POST /api/smart-meetups/{sessionId}/searches|401×1|—|202×3, 401×2|62.96|170.35|23|116.15|meetup-incremental-swagger|
|GET /api/smart-meetups/{sessionId}/searches/current|401×1|—|200×2, 401×2|31.68|34.66|17|25.56|meetup-incremental-swagger|
|POST /api/smart-meetups/{sessionId}/searches/restart|401×1|—|202×8, 401×2, 409×1|85.32|166.34|53|136.90|meetup-discovery-swagger, meetup-incremental-swagger|
|GET /api/smart-meetups/{sessionId}/searches/{searchId}|401×1|—|200×52, 401×2, 403×1|31.45|146.52|18|65.16|meetup-discovery-swagger, meetup-incremental-swagger|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|401×1|—|200×6, 400×1, 401×3, 403×1, 409×1|167.69|231.96|53|108.89|routing-swagger|
|GET /api/smart-meetups/{sessionId}/searches/{searchId}/results|401×1|—|200×18, 401×2, 403×1|61.59|181.75|22|171.20|meetup-discovery-swagger, meetup-incremental-swagger|
|POST /api/smart-meetups/{sessionId}/searches/{searchId}/more|401×1|—|202×16, 401×2, 409×3|34.26|43.46|19|37.10|meetup-incremental-swagger|
|POST /api/smart-meetups/{sessionId}/searches/{searchId}/cancel|401×1|—|200×2, 401×2, 403×1, 404×1|37.31|40.59|20|33.24|meetup-incremental-swagger|
|GET /api/smart-meetups/{sessionId}/my-starting-location|401×1|—|200×18, 401×2, 403×1, 409×2|15.39|31.01|12|20.38|meetup-discovery-swagger, starting-location-overrides, routing-swagger, meetup-incremental-swagger|
|PUT /api/smart-meetups/{sessionId}/my-starting-location|401×1|—|200×34, 400×4, 401×2, 403×1, 404×2, 409×1|18.69|236.50|15|214.73|meetup-discovery-swagger, starting-location-overrides, routing-swagger, meetup-results, meetup-incremental-swagger|
|DELETE /api/smart-meetups/{sessionId}/my-starting-location|401×1|—|200×2, 401×2|15.91|19.45|12|8.91|starting-location-overrides|
|GET /api/outings/{outingId}/my-starting-location|401×1|—|200×8, 401×2, 403×1, 409×2|10.51|25.78|8|15.55|starting-location-overrides, notification-v2.database|
|PUT /api/outings/{outingId}/my-starting-location|401×1|—|200×13, 400×1, 401×2, 403×2, 409×1|20.89|32.63|14|28.03|starting-location-overrides, notification-v2.database|
|DELETE /api/outings/{outingId}/my-starting-location|401×1|—|200×2, 401×2, 403×1|12.36|14.17|10|7.84|starting-location-overrides|
|POST /api/groups/{groupId}/smart-meetup|401×1|—|200×24, 400×1, 401×2, 403×3, 404×3|95.88|2023.44|24|2011.58|smart-meetup-realtime, meetup-discovery-swagger, smart-meetup, starting-location-overrides, routing-swagger, meetup-results, meetup-incremental-swagger, cuser-location-settings|
|GET /api/smart-meetups/{sessionId}|401×1|—|200×20, 401×2, 403×3|22.48|31.70|16|23.57|smart-meetup-realtime, smart-meetup, starting-location-overrides, cuser-location-settings|
|DELETE /api/smart-meetups/{sessionId}|401×1|—|200×3, 401×2, 403×1|19.55|45.33|12|27.45|smart-meetup, starting-location-overrides, meetup-results|
|GET /api/smart-meetups/{sessionId}/readiness|401×1|—|200×3, 401×2|17.54|28.42|16|22.92|smart-meetup-realtime, smart-meetup|
|POST /api/smart-meetups/{sessionId}/refresh|401×1|—|200×1, 400×1, 401×2|28.57|28.57|14|18.38|smart-meetup|
|GET /api/smart-meetups/filter-options|401×1|—|200×1, 401×2|86.13|86.13|6|295.12|meetup-discovery-swagger|
|GET /api/smart-meetups/{sessionId}/preferences|401×1|—|200×2, 401×2|7.57|8.68|4|5.42|smart-meetup|
|PUT /api/smart-meetups/{sessionId}/preferences|401×1|—|200×13, 400×3, 401×2, 403×1|60.94|191.45|33|168.50|smart-meetup-realtime, meetup-discovery-swagger, routing-swagger, meetup-results, meetup-incremental-swagger|
|PATCH /api/smart-meetups/{sessionId}/preferences|401×1|—|200×1, 401×2, 403×1|36.96|36.96|20|29.39|smart-meetup|
|POST /api/smart-meetups/{sessionId}/preferences/reset|401×1|—|200×1, 401×2, 403×2|24.86|24.86|15|18.64|meetup-results|
|GET /api/outings/{outingId}/my-route|401×1|—|200×1, 401×1|21.05|21.05|9|13.98|observability-workflows|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|401×1|—|200×3, 401×1, 403×1, 404×1|89.29|91.44|51|74.27|routing-swagger|
|POST /api/smart-meetups/{sessionId}/location-requests|401×1|—|200×3, 401×1, 403×2|36.52|56.48|16|54.35|smart-meetup|
|GET /api/users/me/departure-reminder-preferences|401×1|—|200×2, 401×1|5.23|5.92|2|2.40|notification-v2.database|
|PATCH /api/users/me/departure-reminder-preferences|401×1|—|200×1, 401×1|41.87|41.87|4|9.63|notification-v2.database|
|GET /api/outings/{outingId}/my-departure-reminder|401×1|—|200×1, 401×1, 403×1|53.32|53.32|18|20.06|notification-v2.database|
|PUT /api/outings/{outingId}/my-departure-reminder|401×1|—|200×5, 401×1|46.57|57.28|36|42.28|notification-v2.database|
|DELETE /api/outings/{outingId}/my-departure-reminder|401×1|—|200×1, 401×1|15.16|15.16|8|6.36|notification-v2.database|
|GET /monitoring/whatsapp|404×1|—|200×7, 401×1|2.06|5.34|2|4.25|whatsapp-reverse|
|POST /api/auth/whatsapp|400×1|—|201×7, 400×1, 401×2, 429×1|8.66|250.60|4|218.88|auth-swagger-flow, whatsapp-reverse|
|POST /api/auth/whatsapp/status|400×1|—|200×10, 400×1, 401×1|2.75|8.44|2|7.05|whatsapp-reverse|
|POST /api/auth/whatsapp/cancel|400×1|—|200×1, 400×1|4.51|4.51|2|3.08|whatsapp-reverse|
|GET /webhooks/whatsapp|403×1|—|200×1, 403×1|1.46|1.46|0|0.00|whatsapp-reverse|
|POST /webhooks/whatsapp|503×1|—|200×27, 403×2, 503×1|4.23|44.24|6|33.63|auth-swagger-flow, whatsapp-reverse|
|GET /health/live|200×1|—|200×1|0.53|0.53|0|0.00|observability-contract|
|GET /health/ready|503×1|—|503×1|—|—|—|—|NOT TESTED|

## Repeated Prisma labels within successful fixture requests

|Route|Label|Requests|Max calls per request|Max sum ms|
|---|---|---|---|---|
|POST /api/smart-meetups/{sessionId}/calculate|raw.$queryRaw|25|29|644.92|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|raw.$queryRaw|6|17|40.25|
|DELETE /api/users/cuser|raw.$queryRaw|3|15|120.54|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|raw.$queryRaw|3|15|12.58|
|PUT /api/outings/{outingId}/my-departure-reminder|raw.$queryRaw|5|15|13.26|
|POST /api/outings|raw.$queryRaw|12|14|46.08|
|POST /api/places/sync|raw.$queryRaw|2|12|53.64|
|POST /api/smart-meetups/{sessionId}/calculate|meetup_calculations.findFirst|23|9|25.64|
|POST /api/outings/{outingId}/messages|raw.$queryRaw|9|8|35.19|
|POST /api/smart-meetups/{sessionId}/calculate|meetup_sessions.findUnique|23|8|40.93|
|POST /api/smart-meetups/{sessionId}/calculate|places.findMany|19|8|58.13|
|GET /api/outings/{outingId}/my-departure-reminder|raw.$queryRaw|1|8|6.77|
|POST /api/outings/{id}/tie-break|raw.$queryRaw|1|8|7.65|
|DELETE /api/outings/{outingId}/messages/{messageId}|raw.$queryRaw|3|7|5.02|
|POST /api/smart-meetups/{sessionId}/calculate|meetup_recommendations.findMany|23|7|59.99|
|POST /api/smart-meetups/{sessionId}/searches/restart|meetup_sessions.findUnique|8|7|10.94|
|POST /api/smart-meetups/{sessionId}/location-requests|raw.$queryRaw|3|7|45.59|
|PUT /api/outings/{id}/attendance|raw.$queryRaw|3|7|8.70|
|PUT /api/outings/{id}/confirmed-venue|raw.$queryRaw|1|7|3.86|
|PATCH /api/outings/{outingId}/messages/{messageId}|raw.$queryRaw|2|7|5.75|
|PATCH /api/outings/{outingId}/read|raw.$queryRaw|5|6|26.85|
|POST /api/auth/signup|raw.$queryRaw|1|6|12.46|
|POST /api/smart-meetups/{sessionId}/calculate|meetup_preferences.findUnique|23|6|29.51|
|POST /api/smart-meetups/{sessionId}/calculate|governorates.findMany|21|6|17.61|
|GET /api/smart-meetups/{sessionId}/calculations/{calculationId}|raw.$queryRaw|4|6|22.75|
|POST /api/smart-meetups/{sessionId}/searches/restart|raw.$queryRaw|8|6|31.68|
|GET /api/smart-meetups/{sessionId}/searches/{searchId}/results|raw.$queryRaw|18|6|132.43|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|meetup_sessions.findUnique|6|6|8.19|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|meetup_sessions.findUnique|3|6|5.98|
|DELETE /api/outings/{outingId}/my-departure-reminder|raw.$queryRaw|1|6|3.99|
|DELETE /api/outings/{id}/votes/{optionId}|raw.$queryRaw|1|6|3.56|
|DELETE /api/outings/{id}/votes|raw.$queryRaw|1|6|3.44|
|POST /api/outings/{id}/voting/revote|raw.$queryRaw|1|6|7.54|
|POST /api/outings/{id}/cancel|raw.$queryRaw|2|5|3.42|
|GET /api/smart-meetups/{sessionId}/my-starting-location|raw.$queryRaw|18|5|9.95|
|PUT /api/smart-meetups/{sessionId}/my-starting-location|raw.$queryRaw|34|5|178.95|
|POST /api/smart-meetups/{sessionId}/searches/restart|meetup_preferences.findUnique|7|5|9.26|
|POST /api/smart-meetups/{sessionId}/searches/restart|governorates.findMany|7|5|8.28|
|POST /api/groups/{groupId}/smart-meetup|raw.$queryRaw|5|5|27.03|
|PUT /api/outings/{outingId}/my-starting-location|raw.$queryRaw|13|5|12.00|
|POST /api/outings|places.findUnique|1|5|43.26|
|POST /api/outings|outing_vote_options.create|1|5|12.36|
|POST /api/outings|outing_voting_round_options.create|1|5|5.56|
|GET /api/groups/{groupId}/members/{userId}/starting-location-area|raw.$queryRaw|6|5|11.98|
|POST /api/groups/{id}/invitations|raw.$queryRaw|3|5|6.74|
|POST /api/outings/{id}/vote-options|raw.$queryRaw|3|5|25.18|
|PUT /api/outings/{id}/votes|raw.$queryRaw|6|5|6.00|
|POST /api/outings/{id}/votes|raw.$queryRaw|1|5|2.96|
|POST /api/smart-meetups/{sessionId}/searches|raw.$queryRaw|3|5|51.85|
|POST /api/smart-meetups/{sessionId}/searches|meetup_sessions.findUnique|3|5|12.75|
|POST /api/outings|notifications.createMany|10|4|123.09|
|POST /api/outings|notification_events.createMany|10|4|61.37|
|PATCH /api/outings/{id}/activity-view|raw.$queryRaw|4|4|4.17|
|GET /api/smart-meetups/{sessionId}|raw.$queryRaw|18|4|3.94|
|PUT /api/smart-meetups/{sessionId}/preferences|raw.$queryRaw|13|4|24.68|
|POST /api/auth/login|raw.$queryRaw|2|4|2.75|
|GET /api/smart-meetups/{sessionId}/searches/{searchId}|meetup_sessions.findUnique|52|4|6.96|
|GET /api/smart-meetups/{sessionId}/searches/{searchId}/results|meetup_sessions.findUnique|18|4|6.12|
|PATCH /api/smart-meetups/{sessionId}/preferences|raw.$queryRaw|1|4|5.42|
|GET /api/smart-meetups/{sessionId}/readiness|raw.$queryRaw|1|4|5.23|
|DELETE /api/smart-meetups/{sessionId}/my-starting-location|raw.$queryRaw|2|4|3.03|
|PUT /api/users/me/location-consent/excluded-groups/{groupId}|raw.$queryRaw|4|4|2.96|
|DELETE /api/users/me/location-consent/excluded-groups/{groupId}|raw.$queryRaw|3|4|2.81|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|starting_location_overrides.findMany|5|4|9.21|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|meetup_sessions.findUniqueOrThrow|5|4|3.98|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|meetup_preferences.findUnique|5|4|7.52|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|meetup_calculations.findFirst|5|4|7.43|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/transportation|meetup_recommendations.findMany|5|4|16.75|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|starting_location_overrides.findMany|2|4|7.69|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|meetup_sessions.findUniqueOrThrow|2|4|3.47|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|meetup_preferences.findUnique|2|4|7.31|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|meetup_calculations.findFirst|2|4|8.08|
|GET /api/smart-meetups/{sessionId}/recommendations/{placeId}/my-route|meetup_recommendations.findMany|2|4|14.34|
|DELETE /api/groups/{id}/members/{userId}|group_members.findUnique|3|4|5.11|
|DELETE /api/users/cuser|group_members.findMany|1|4|45.85|
|PUT /api/outings/{outingId}/my-departure-reminder|outings.findUnique|3|4|5.39|
|PUT /api/outings/{outingId}/my-departure-reminder|user_notification_preferences.findUnique|3|4|4.75|
|POST /api/groups/{id}/invitations|group_members.findUnique|2|4|6.04|
|PATCH /api/outings/{id}|raw.$queryRaw|1|4|20.90|
|GET /api/outings/{id}/voting-state|raw.$queryRaw|5|4|4.19|
|DELETE /api/outings/{id}/vote-options/{optionId}|raw.$queryRaw|2|4|2.31|
|PUT /api/outings/{id}/vote-options|raw.$queryRaw|1|4|2.27|
|GET /api/smart-meetups/{sessionId}/searches/current|meetup_sessions.findUnique|2|4|3.90|
|POST /api/smart-meetups/{sessionId}/searches/{searchId}/more|raw.$queryRaw|16|4|21.76|
|POST /api/smart-meetups/{sessionId}/searches/{searchId}/more|meetup_sessions.findUnique|16|4|4.85|
|POST /api/smart-meetups/{sessionId}/searches/{searchId}/cancel|raw.$queryRaw|2|4|3.05|
|POST /api/smart-meetups/{sessionId}/searches/{searchId}/cancel|meetup_sessions.findUnique|2|4|3.98|
|DELETE /api/users/cuser/locations/{locationId}|raw.$queryRaw|2|4|2.75|
|GET /api/groups/{groupId}/cuser/location-privacy|raw.$queryRaw|2|4|20.26|
|PUT /api/groups/{groupId}/cuser/location-privacy|raw.$queryRaw|3|4|2.11|
|PUT /api/users/cuser/location-preferences/private-routing/excluded-groups/{groupId}|raw.$queryRaw|1|4|2.26|
|DELETE /api/groups/{groupId}/cuser/location-privacy|raw.$queryRaw|2|4|2.48|
|DELETE /api/users/cuser/location-preferences/private-routing/excluded-groups/{groupId}|raw.$queryRaw|1|4|2.60|
|PATCH /api/places/{id}|raw.$queryRaw|1|4|20.65|
|PUT /api/places/{placeId}/my-rating|raw.$queryRaw|1|4|15.86|
|PATCH /api/places/{placeId}/my-rating|raw.$queryRaw|1|4|13.00|
|POST /api/places/sync|raw.$executeRaw|1|4|19.29|
|DELETE /api/places/{id}|raw.$queryRaw|1|4|40.17|
|POST /api/outings|outings.findUnique|3|3|9.71|
|DELETE /api/outings/{id}|raw.$queryRaw|1|3|1.97|
|PUT /api/users/me/default-starting-location|raw.$queryRaw|25|3|151.80|
|PUT /api/smart-meetups/{sessionId}/preferences|meetup_sessions.findUnique|13|3|19.25|
|PUT /api/smart-meetups/{sessionId}/preferences|meetup_preferences.findUnique|13|3|15.91|
|PUT /api/smart-meetups/{sessionId}/preferences|governorates.findMany|13|3|18.83|
|GET /api/smart-meetups/{sessionId}/results|raw.$queryRaw|3|3|3.38|
|POST /api/auth/whatsapp|raw.$queryRaw|7|3|202.12|
|POST /api/auth/signup|users.findUnique|1|3|6.96|
|POST /api/auth/recovery/start|raw.$queryRaw|1|3|4.68|
|POST /api/smart-meetups/{sessionId}/calculate|group_members.findMany|21|3|14.68|
|POST /api/smart-meetups/{sessionId}/calculate|starting_location_overrides.findMany|21|3|16.61|
|POST /api/smart-meetups/{sessionId}/calculate|meetup_participants.findMany|21|3|5.41|
|POST /api/smart-meetups/{sessionId}/calculate|meetup_sessions.findUniqueOrThrow|21|3|4.48|
|POST /api/smart-meetups/{sessionId}/calculate|countries.findUnique|2|3|4.05|
|POST /api/smart-meetups/{sessionId}/calculate|place_categories.count|1|3|3.29|
|POST /api/smart-meetups/{sessionId}/searches/restart|countries.findUnique|2|3|34.50|
|GET /api/smart-meetups/{sessionId}/searches/{searchId}|raw.$queryRaw|52|3|44.37|
|POST /api/users/me/saved-locations|raw.$queryRaw|9|3|136.92|
|DELETE /api/users/me/saved-locations/{id}|raw.$queryRaw|4|3|1.99|
|PATCH /api/users/me/saved-locations/{id}|raw.$queryRaw|3|3|2.92|
|DELETE /api/users/me/default-starting-location|raw.$queryRaw|1|3|1.63|
|DELETE /api/users/cuser|account_deletions.findUnique|3|3|3.34|
|DELETE /api/users/cuser|outing_participants.updateMany|3|3|2.98|
|PATCH /api/smart-meetups/{sessionId}/preferences|meetup_sessions.findUnique|1|3|3.16|
|PATCH /api/smart-meetups/{sessionId}/preferences|meetup_preferences.findUnique|1|3|3.18|
|POST /api/smart-meetups/{sessionId}/refresh|raw.$queryRaw|1|3|2.68|
|DELETE /api/smart-meetups/{sessionId}|raw.$queryRaw|3|3|4.03|
|GET /api/outings/{outingId}/my-starting-location|raw.$queryRaw|8|3|2.76|
|DELETE /api/outings/{outingId}/my-starting-location|raw.$queryRaw|2|3|1.59|
|POST /api/smart-meetups/{sessionId}/calculate|notification_events.createMany|3|3|11.78|
|POST /api/smart-meetups/{sessionId}/preferences/reset|raw.$queryRaw|1|3|2.52|
|POST /api/smart-meetups/{sessionId}/calculate|default_starting_locations.findMany|4|3|6.79|
|POST /api/smart-meetups/{sessionId}/calculate|saved_location_group_permissions.findMany|4|3|3.51|
|GET /api/outings/{id}/vote-options|outings.findUnique|8|3|8.58|
|DELETE /api/users/cuser|group_members.findFirst|1|3|4.95|
|DELETE /api/users/cuser|raw.$executeRaw|1|3|2.55|
|DELETE /api/media/{id}|raw.$queryRaw|2|3|5.27|
|POST /api/invitations/{invitationId}/accept|raw.$queryRaw|1|3|1.67|
|PATCH /api/outings/{id}|outings.findUnique|1|3|4.61|
|PUT /api/outings/{id}/vote-options|outings.findUnique|1|3|3.87|
|PUT /api/outings/{id}/attendance|outings.findUnique|3|3|9.44|
|GET /api/outings/{id}/attendance|raw.$queryRaw|3|3|66.51|
|GET /api/outings/{id}/votes|outings.findUnique|1|3|5.75|
|POST /api/outings/{id}/tie-break|outings.findUnique|1|3|4.38|
|PUT /api/outings/{id}/confirmed-venue|outings.findUnique|1|3|4.39|
|PUT /api/outings/{id}/confirmed-venue|notifications.createMany|1|3|5.21|
|PUT /api/outings/{id}/confirmed-venue|notification_events.createMany|1|3|4.22|
|GET /api/outings/{outingId}/my-route|raw.$queryRaw|1|3|2.58|
|PUT /api/outings/{id}/arrivals/self|raw.$queryRaw|3|3|2.57|
|POST /api/outings/{id}/invitations/accept|raw.$queryRaw|2|3|4.41|
|POST /api/outings/{id}/invitations/accept|outings.findUnique|2|3|6.76|
|POST /api/outings/{id}/voting/revote|outings.findUnique|1|3|5.54|
|POST /api/outings/{id}/votes|outings.findUnique|1|3|5.78|
|PATCH /api/outings/drafts/{id}|outing_drafts.findUnique|1|3|7.73|
|GET /api/smart-meetups/{sessionId}/searches/current|raw.$queryRaw|2|3|4.02|
|POST /api/smart-meetups/{sessionId}/searches/restart|meetup_discovery_searches.findFirst|5|3|7.32|
|POST /api/users/cuser/locations|raw.$queryRaw|3|3|2.46|
|PUT /api/users/cuser/locations/default|raw.$queryRaw|4|3|183.78|
|POST /api/places|raw.$queryRaw|1|3|43.04|
|POST /api/places|raw.$executeRaw|1|3|2.98|
|GET /api/places/{placeId}/reviews|raw.$queryRaw|1|3|4.72|
|PUT /api/places/{placeId}/reviews/{reviewId}/block|raw.$queryRaw|1|3|3.07|
|PATCH /api/places/{placeId}/reviews/{reviewId}/moderation|raw.$queryRaw|2|3|2.73|
|GET /api/places/changes|raw.$queryRaw|1|3|42.87|

Repeating an operation label is a review signal only. Different parameter sets, state transitions, authorization checks, and different raw SQL statements can share a label. Query arguments were never captured.

Out of 15386 Prisma operations across isolated test processes, 69 reached 100 ms. The following table includes setup and teardown. Unscoped work can include test setup, service calls outside Express, and asynchronous work after a response.

## All slow isolated operations grouped by fixture and caller

|Suite|Operation context|Label|N|Median|Max|Errors|
|---|---|---|---|---|---|---|
|cuser-location-settings|POST /api/groups/{groupId}/smart-meetup|meetup_participants.createMany|1|1970.94|1970.94|0|
|meetup-incremental-swagger|unscoped|places.deleteMany|1|1457.60|1457.60|0|
|flutter-social-v2-smoke|unscoped|users.createMany|1|916.33|916.33|0|
|catalog-publisher.database|unscoped|raw.$executeRaw|2|403.69|683.63|0|
|meetup-discovery-swagger|unscoped|places.createMany|1|632.27|632.27|0|
|catalog-publisher.database|unscoped|countries.findUniqueOrThrow|1|623.77|623.77|0|
|meetup-preferences|unscoped|raw.$queryRaw|3|313.62|581.45|0|
|account-deletion|unscoped|users.createMany|1|569.32|569.32|0|
|meetup-discovery-swagger|unscoped|place_categories.createMany|1|502.12|502.12|0|
|flutter-social-v2-smoke|GET /api/groups/cuser|raw.$queryRaw|1|423.62|423.62|0|
|meetup-discovery-swagger|unscoped|places.deleteMany|1|413.79|413.79|0|
|meetup-discovery-swagger|unscoped|raw.$executeRaw|1|328.07|328.07|0|
|meetup-discovery-swagger|POST /api/smart-meetups/{sessionId}/calculate|raw.$queryRaw|5|118.00|325.37|0|
|catalog-publisher.database|unscoped|raw.$queryRaw|2|258.44|323.70|0|
|meetup-discovery-swagger|unscoped|place_opening_intervals.createMany|1|299.02|299.02|0|
|meetup-discovery-swagger|unscoped|governorates.upsert|1|259.43|259.43|0|
|flutter-social-v2-smoke|unscoped|users.deleteMany|1|227.34|227.34|0|
|meetup-discovery-swagger|unscoped|raw.$queryRaw|4|153.26|209.98|0|
|meetup-discovery-swagger|unscoped|place_budgets.createMany|1|209.69|209.69|0|
|meetup-incremental-swagger|unscoped|users.createMany|1|208.98|208.98|0|
|flutter-social-v2-smoke|unscoped|raw.$queryRaw|1|204.02|204.02|0|
|password-recovery.api|unscoped|users.createMany|1|182.32|182.32|0|
|cuser-location-settings|PUT /api/users/cuser/locations/default|raw.$queryRaw|1|181.95|181.95|0|
|catalog-v2.database|unscoped|place_budgets.upsert|1|170.91|170.91|0|
|starting-location-overrides|PUT /api/smart-meetups/{sessionId}/my-starting-location|raw.$queryRaw|1|168.92|168.92|0|
|meetup-incremental-swagger|unscoped|outings.deleteMany|1|167.85|167.85|0|
|auth-swagger-flow|POST /api/auth/whatsapp|raw.$queryRaw|1|162.99|162.99|0|
|notification-v2.database|unscoped|notification_events.create|1|156.37|156.37|0|
|outings-v2-http|GET /api/outings/{id}/attendance|outing_attendance.findMany|1|152.76|152.76|0|
|whatsapp-reverse|POST /api/auth/whatsapp|raw.$queryRaw|1|150.61|150.61|0|
|saved-locations|PUT /api/users/me/default-starting-location|raw.$queryRaw|1|150.20|150.20|0|
|meetup-incremental-swagger|unscoped|place_opening_intervals.createMany|1|149.82|149.82|0|
|meetup-incremental-swagger|unscoped|raw.$queryRaw|9|114.07|142.13|0|
|catalog-publisher.database|unscoped|governorates.findFirst|1|136.99|136.99|0|
|saved-locations|POST /api/users/me/saved-locations|raw.$queryRaw|1|135.43|135.43|0|
|meetup-results|POST /api/outings|raw.$executeRaw|1|124.24|124.24|0|
|meetup-discovery-swagger|unscoped|place_opening_days.createMany|1|122.59|122.59|0|
|meetup-incremental-swagger|GET /api/smart-meetups/{sessionId}/searches/{searchId}/results|raw.$queryRaw|1|120.39|120.39|0|
|flutter-social-v2-smoke|POST /api/outings|notifications.createMany|1|117.07|117.07|0|
|meetup-results|unscoped|users.createMany|1|117.01|117.01|0|
|account-deletion|unscoped|chat_messages.update|1|116.63|116.63|1|
|notification-v2.database|unscoped|users.createMany|1|114.29|114.29|0|
|meetup-results|POST /api/groups/{groupId}/smart-meetup|notification_events.createMany|1|113.00|113.00|0|
|meetup-discovery-swagger|unscoped|place_rating_statistics.createMany|1|112.97|112.97|0|
|meetup-incremental-swagger|unscoped|places.createMany|1|111.72|111.72|0|
|smart-meetup|POST /api/groups/{groupId}/smart-meetup|meetup_sessions.create|1|108.65|108.65|1|
|routing-swagger|unscoped|users.createMany|1|105.36|105.36|0|
|smart-meetup-realtime|unscoped|users.createMany|1|103.94|103.94|0|
|meetup-discovery-swagger|unscoped|users.create|1|102.53|102.53|0|
|account-deletion|unscoped|users.create|1|100.02|100.02|0|

## Superseded fixtures before focused reruns

|Suite|Operation context|Label|N|Median|Max|Errors|
|---|---|---|---|---|---|---|
|meetup-discovery-swagger|unscoped|raw.$queryRaw|8|2978.35|3437.58|0|
|meetup-discovery-swagger|POST /api/smart-meetups/{sessionId}/calculate|raw.$queryRaw|28|1010.97|3331.14|0|
|meetup-preferences|unscoped|raw.$queryRaw|3|271.97|1818.42|0|
|meetup-incremental-swagger|unscoped|places.deleteMany|1|786.40|786.40|0|
|meetup-discovery-swagger|unscoped|places.deleteMany|1|359.55|359.55|0|
|meetup-results|POST /api/smart-meetups/{sessionId}/calculate|raw.$queryRaw|2|154.90|197.15|0|
|smart-meetup|unscoped|users.createMany|1|178.48|178.48|0|
|smart-meetup-realtime|unscoped|raw.$queryRaw|1|159.03|159.03|0|
|meetup-discovery-swagger|GET /api/smart-meetups/filter-options|areas.findMany|1|156.93|156.93|0|
|meetup-discovery-swagger|unscoped|places.createMany|1|156.36|156.36|0|
|meetup-discovery-swagger|unscoped|place_opening_intervals.createMany|1|133.60|133.60|0|
|meetup-results|unscoped|users.createMany|1|113.66|113.66|0|
|meetup-incremental-swagger|unscoped|place_opening_intervals.createMany|1|111.31|111.31|0|
