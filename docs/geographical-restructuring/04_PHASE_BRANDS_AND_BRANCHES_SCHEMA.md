> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 04 — GLOBAL BRANDS, PHYSICAL BRANCHES & SHARED ASSETS

Prerequisite: phases 01–03.

## Requirements

- [ ] **P04-R01** — Brand & Branch Architecture, Branch-aware Deduplication, Independent Branch Ratings, International Brand Support, Shared Brand Assets and View Other Branches are mandatory overall. This phase establishes the canonical model; later phases integrate behavior.

- [ ] **P04-R02** — Prefer keeping places as the canonical physical establishment table. Add/reuse a global brands entity with optional places.brand_id FK. Independent places have no brand. Preserve every existing places.id and all current child relationships. Do not add a separate physical branches table unless demonstrably required. A brand spans countries; do not create a brand per country merely because it has international branches. Distinguish legitimate same-name independent businesses; verify brand identity. Support same-brand branches even inside one mall or building.

- [ ] **P04-R03** — Brand fields as applicable: stable ID, localized names/aliases, verified identifiers (e.g. OSM brand:wikidata), official website, logo, description, default categories, verification/status and timestamps. Optional localized or market-specific brand overrides for assets, websites and names where warranted; use existing localization patterns.

- [ ] **P04-R04** — Physical branch data: stable place ID, optional brand ID, branch name, country/geographic entity, GPS/address, own contacts, opening hours, categories/vibes, pictures, prices/menus, reviews/ratings, facilities/parking where available, operational status, source identity and sync history. Preserve existing schema and features; do not invent missing data or unrelated facilities systems. Allow brand association later without changing place IDs. Store legitimate shared assets once (prefer approved external URLs; reuse R2 for owned or authorized copies per P17); define explicit inheritance and branch overrides for shared brand name/logo/website/description/default categories. Do not inherit branch-specific data, ratings, review counts, prices, hours, contacts, coordinates, operational status or photos. Do not substitute a brand average for an unrated branch. Preserve Bayesian weighted scoring and independent reviews.

- [ ] **P04-R05** — Use stable brand/source identity, contextual uniqueness and indexes; name equality alone is never identity. Ensure closing a branch does not close brand or other branches. Preserve country-specific currency, timezone and localization. No non-Egypt live datasets. Plan additive migration and compatibility with old clients.

## Exit gate
isolated schema tests demonstrate independent places, same-brand branches, cross-country brand with synthetic data, asset inheritance/override and independent ratings/status; all current place IDs unchanged.
