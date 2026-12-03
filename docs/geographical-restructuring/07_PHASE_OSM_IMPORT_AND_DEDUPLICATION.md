> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 07 — COUNTRY-AWARE OSM IMPORT, BRAND RESOLUTION & BRANCH DEDUPLICATION

Prerequisite: phases 02–05.

## Requirements

- [ ] **P07-R01** — Reuse existing discovery/import/sync jobs. Support country and region-scoped administrative and POI imports, dynamic mapping of OSM admin levels (country dependent), validated target boundaries, source versions and identifiers. Never create a city from raw locality/suburb strings. Resolve country and verified geographic entity using coordinates, boundaries, source identity and aliases. Keep uncertain records for review. Reject out-of-scope country imports. Respect source policies, rate limits, licenses and attribution; avoid unnecessary full-country imports or public reverse-geocoder bulk queries.

- [ ] **P07-R02** — Pipeline: target country/coverage → coordinate/source validation → geography resolution → category/eligibility → brand resolution → physical identity/dedup → safe insert/update → source mapping and audit/sync indexes. Preserve existing category requirement, prohibited-place exclusions (bars/discos and other existing prohibited categories), closed-place rules and branches at distinct locations. Use sufficient evidence from official brand identifiers, OSM brand/brand:wikidata, operator, verified website/branch listing, source type+ID, normalized names, coordinates, address, contacts, mall/building/branch identifiers. No name-only or distance-only matches. Multiple OSM node/way/relation records may represent one physical establishment; distinct nearby branches may exist. Handle four cases: same physical establishment, distinct same-brand branch, unrelated similar-name business, ambiguous association. Use idempotent source mapping and unique constraints to prevent duplicate insertions including concurrent imports; flag ambiguous matches rather than merging. Existing physical duplicates require separate approval for destructive consolidation; do not overwrite or delete dependent data.

- [ ] **P07-R03** — Resolve shared brand metadata separately from physical branch details. Updating/closing one branch never affects unrelated branches; source disappearance is not automatic deletion. Use existing status verification, logging and retry patterns. Incremental imports must be safely resumable, no unnecessary paid providers or international datasets.

- [ ] **P07-R04** — Tests: repeat import, missing/conflicting tags, boundary edges, outside-country, node/way duplicates, same brand at different locations or same mall, similar names independent, missing brand, branch closure, categories/prohibited places, concurrency and sync recovery.

- [ ] **P07-R05** — Use P06 eligibility policy for every OSM import/update and source alias, including retry, concurrent sync and reactivation. Suppression wins over source refresh; record policy version and reason. Never resurrect blocked places through an alternate source ID.

- [ ] **P07-R06** — Preserve OSM media tags/source identifiers as discovery leads for P17; no automatic publication of unverified image URLs. Enrichment runs after geography, branch identity and P06 eligibility checks.

## Exit gate
demonstrated no duplicate physical inserts for verified identity, no false branch merging in fixtures, correct geographic assignment and preserved sync rules.
