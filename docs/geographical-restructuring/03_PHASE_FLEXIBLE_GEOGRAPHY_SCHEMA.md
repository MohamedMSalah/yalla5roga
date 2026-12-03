> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 03 — FLEXIBLE ADMINISTRATIVE GEOGRAPHY & PLACE ASSOCIATIONS

Prerequisite: phases 01–02.

## Requirements

- [ ] **P03-R01** — Implement a normalized, country-aware parent-child hierarchy. Conceptual path: Country → Region/Governorate/State/Province → City/Municipality → District → Area/Neighborhood → Place. Actual administrative structure may skip levels or have additional levels (villages, suburbs, etc.). Verify Egyptian official/credible boundary sources and OpenStreetMap mappings; do not impose identical trees or classify every locality as a city. All Egyptian governorates must be representable. Agouza, Dokki, Haram, Maadi, Nasr City and Heliopolis are examples to verify, not authoritative parent mappings.

- [ ] **P03-R02** — Prefer existing tables extended or a unified geographical_entities model (country_id, parent_id, entity type/level, stable ID), with configurable types and country-specific source-level mapping. Support localized names/aliases, normalized search, center coordinates, bbox, boundary geometry/reference, authoritative external identifiers (source + object type + ID as relevant), source provenance/version, classification confidence and status, active state and timestamps. Do not use name as identity or enforce name-only uniqueness that conflates distinct same-named entities. Enforce same-country parent links, no self-parent/cycles, valid coordinate ranges, referential integrity and appropriate contextual uniqueness. Consider database enforcement for cross-country constraints and hierarchy safety; verify concurrency cases.

- [ ] **P03-R03** — Link each physical public place to the most specific verified geographical entity; derive its ancestors and country efficiently. Permit unresolved assignments safely during migration; distinguish verified, automatic, manual review and unclassified. Preserve raw source address/metadata and historical references. Do not fabricate a city or assign arbitrary geography just to satisfy a required field. Selecting an ancestor includes direct and descendant places; overlapping selections must not double-count. Support identical names in different countries/parents.

- [ ] **P03-R04** — Evaluate recursive CTE vs materialized path vs closure table, choose one simple strategy based on data and query plans. Evaluate PostGIS compatibility and point-in-polygon/spatial indexing benefits; only add if justified. Avoid duplicating large polygons; distinguish simplified display geometry from accurate classification geometry. Preserve source licensing/attribution and provenance. Define indexes and migration order in isolation.

## Exit gate
schema/Prisma changes and hierarchy tests pass for optional levels, parent/descendant filtering, cycles, cross-country links, aliases and synthetic second country; document selected architecture.
