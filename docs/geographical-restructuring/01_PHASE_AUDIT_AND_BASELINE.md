> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 01 — EXISTING SYSTEM AUDIT & BASELINE

Prerequisites: global execution rules.

## Requirements

- [ ] **P01-R01** — Inspect PostgreSQL schema, Prisma models, migration history, FKs, constraints and indexes. Identify existing countries/cities/areas/locations/places tables, raw geographical strings, source IDs, brand fields, ratings, categories, images, prices, hours, vibes, synchronization and status history. Identify misclassified neighborhoods, inconsistent Arabic/English names, duplicate geographical entities, possible duplicate physical places and possible legitimate branches. Inspect coordinate validity and ambiguous/missing classifications. Do not infer brand identity or administrative relationships from names alone.

- [ ] **P01-R02** — Trace all impacted controllers, services, routes, repositories, DTOs, validation, jobs, auth, OpenStreetMap import/sync, Smart Meetup candidate selection/ranking/pagination, Valhalla integration, Swagger, Flutter screens/providers/models/repos, local caches, map loading, offline resources, saved locations and historical references.

- [ ] **P01-R03** — Record actual counts: all places and geographical entities; current labels; Cairo and Giza governorate counts where reliable; other governorates; direct/descendant counts where known; unclassified/misclassified/duplicate candidates; known brands/branches; storage by table and index; representative query plans/latency and recommendation runtime, Valhalla calls and diversity metrics. Mark uncertain counts as provisional. Do not equate existing city labels with verified governorates. Capture identity/relationship invariants and a reproducible baseline using safe read-only queries; redact private data.

- [ ] **P01-R04** — Deliverables: DATABASE_BASELINE.md, IMPLEMENTATION_PLAN.md, impact/dependency map, requirement checklist and measurement procedure. Record available branch/backup tooling and current test baseline including pre-existing failures.

- [ ] **P01-R05** — Inventory existing place eligibility rules, categories, blocked-source identifiers, mixed-use venues and all public/admin read/write paths. Capture current excluded, eligible and uncertain counts before cleanup, without exposing private user locations.

- [ ] **P01-R06** — Inventory existing media, rights/source metadata, R2 references and image consumers per P17; capture baseline owned bytes, external URL counts and missing/unknown rights where measurable. Read P17 before planning shared schema changes.

## Exit gate
baseline verified to available evidence, all affected components and safety risks identified, no production writes; any missing access recorded as a blocker.
