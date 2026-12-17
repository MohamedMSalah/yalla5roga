# Nationwide places architecture

**17 December 2026.** [API-only catalogue, source import and branch results](../audit/PLACES_API_CUTOVER.md) and [release and rollback](../deployment/PLACES_API_CUTOVER.md) supersede earlier archive instructions and counts. Production remains unchanged.

## Current nearby delivery path

The [December compact replay](../audit/PLACES_COMPACT_REPLAY.md) adds an Express PostGIS read path, revision-scoped cell cache and separate authenticated history changes. Production is blocked. The app factory selects nearby-only storage. Search and map responses remain transient.

```mermaid
flowchart LR
  P[PostgreSQL discoverable view] --> C[Public cells and national search]
  P --> N[Nearby membership changes]
  O[Saved places, outings, references and confirmed visits] --> H[Authenticated history changes]
  P --> H
  C --> M[Bounded mobile memory]
  N --> S[Account scoped SQLite retention]
  H --> S
  M --> D[Discover]
  S --> D
```

## Authority and trust

The existing Database V2 model remains authoritative. A branch is a physical venue. A brand may have multiple branches, each with its own place UUID and first-party reviews. [Coverage](../audit/PLACES_COVERAGE_REPORT.md) distinguishes observations, review cases, approved rows and pilot visibility. Backend queries use the canonical view.

```mermaid
flowchart TD
  A[Country sources] --> B[Checksummed source manifests]
  B --> C[Private raw Parquet and DuckDB]
  C --> D[Geography, classification and policy]
  D --> E[Identity and conflict review]
  F[Authenticated reports and owner evidence] --> E
  E --> G[Reviewed batch]
  G --> H[PostgreSQL and PostGIS]
  H --> I[Existing Express APIs]
  I --> M[Nearby SQLite and temporary viewport cache]
  I --> O[Bounded Smart Meetup and Valhalla]
  I --> P[Connected discovery and live details]
```

## Private processing

Use the repository adapters in backend/scripts and normalization and policy code in backend/src/services/places. Geofabrik downloads use the publisher MD5, SHA-256 and replication timestamp. Named OSM objects include nodes, interpolated ways and polygon points on surface. Preserve the coordinates' derivation. The PBF is authoritative for the chosen OSM release, not proof of operation. Overture uses indexed GeoParquet and geometry filtering. A hash-pinned reclip does not restore previously omitted points. Conditional requests and strong ETag range resumption reduce traffic. Keep one downloader per cache path. A checkpoint never authorizes unverified input.

Source, release, file digest and line join raw records to normalized Parquet. DuckDB performs bounded scans, joins and coverage summaries. The shared TypeScript normalization rules prevent provider taxonomies drifting between CLI and API. The GIS replay uses spatial indexes and exact polygon predicates. The earlier candidate pair pass still materializes candidates and pairs in memory. Benchmark tiling before processing several hundred thousand candidate rows.

Use governorate aliases in Arabic and English. Missing address is valid. A verified governorate can remain associated while its district or V2 area remains unresolved. Never use a district centroid as a place location. Resolve nested shapes by selecting the strictly contained verified area only when every peer covering the point is an enclosing parent. Equal or competing peers prevent assignment. Independent 2020 ADM2 matches are evidence only. V2 still requires a verified area to publish. No new district hierarchy or guessed neighborhoods were inserted.

The confidence and ambiguity rules are in the [classifier report](../audit/PLACES_CLASSIFICATION_REPORT.md). Identity uses provider/type/ID, Overture identifiers, folded multilingual names, contact and address evidence, compatible category, branch reference and distance. Same name and coordinates can justify review, not merging. Known IDs survive revisions. Never hard-delete an absent venue. No consolidation of existing canonical IDs was executed. Before adding redirects, rehearse reference rewrites and enforce one effective review per user and destination. Preserve both historical rows privately. If the same account has reviewed both branches, require moderator confirmation of the physical identity, keep the latest valid user edit as the only counted review and recompute statistics in the same transaction. Do not run this as an automatic merge.

## Transactional model

Reuse places, place_sources, place_categories, brands, geography, place_sync_runs, place_import_candidates, place_suppressions, history and catalog_state. Use the dedicated staging evidence schema only on the pilot. The new place_contributions migration handles private submissions and curator decisions. Active identity, daily quota, fingerprint, separate reviewer, authorization and an audited terminal decision precede any catalog action. Approval is not an automatic public write. CSV intake is an offline evidence queue, not an authenticated API substitute. Do not persist partner CSV files or raw extracts to Neon.

Prisma uses bounded pools and operation timeouts. The existing batch importer owns leases, checkpoint counters, stale source detection, place-source upserts, brand resolution and publication changes. Rejection writes and pilot evidence are batched. Some accepted rows still require individual relation writes inside a batch. The local selection command adds advisory locking, a selection digest and an insert-only guard. It refuses to modify existing identities. No suppression deletes user history.

Only the existing authenticated in-app review pathway contributes ratings and summaries. The external-rating legacy table is not used for ingestion. Nearby sync must never modify reviews. Unknown rating and a known count of zero are distinct. Known zero uses “Not rated yet” or “لم يتم تقييمه بعد”. An explicit user minimum still requires evidence. Unknown ratings do not subtract from Smart Meetup's accessibility score.

## Delivery and reads

Flutter requests nearby membership, incremental changes, viewport cells and nationwide search through Express. Personal history requires authentication. Apply a complete page and its cursor atomically. Treat an expired or mismatched nearby cursor as a bounded refresh. Keep distant results in RAM. The database enforces a page limit with journal headroom and keeps independent retention flags for saved places, outings, visits and references. Consult the [mobile guide](../development/DISCOVER_LOCAL_CATALOG.md) and [release procedure](../deployment/PLACES_API_CUTOVER.md).

## Smart Meetup

The existing consent flow resolves usable participants. The geographic shortlist intersects conservative indexed bounds, filters eligible places, then checks spheroidal distances for all origins. Configurable increasing expansion handles sparse regions. The opt-in ranking path requests a matrix for a capped, pre-ranked subset only. Incomplete authorization or incomplete routes fall back to geography. Defaults are ten recommendations, twenty matrix candidates and three hundred participant-destination pairs. Average, worst travel and spread affect ranking when estimates are available. Preserve transport profiles and route-preview authorization. This path does not yet use a verified live Valhalla isochrone as the initial area. End-to-end transport suggestions and graph latency are release gates. No graph, volume or routing deployment was modified.
