> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 08 — BACKEND API, GEOGRAPHICAL SEARCH & BRANCH SEARCH

Prerequisite: phases 02–07.

## Requirements

- [ ] **P08-R01** — Update Node.js/TypeScript/Express/Prisma controllers, services, validators, DTOs, repositories and jobs. Reuse existing APIs and generic hierarchy endpoints rather than one endpoint per possible subdivision. Support active countries, public country config, entity types/root/children/ancestors/descendants, localized name/alias search, coordinate resolution, feature coverage, place filtering and counts, brand details/search, physical branch listings, nearby branches and branch counts.

- [ ] **P08-R02** — Use stable IDs and country context; resolve parent selection to direct + descendant places. Support multiple overlapping selections without duplicates, geographic and viewport filtering, categories, budget, ratings, vibes, availability/status, distance and pagination. Maintain deterministic ordering and stable pagination. Respect country/service availability, validate identifiers, reject unsupported/malformed selections, handle unresolved places clearly. Use physical place IDs for detail/outing/routing; brand IDs only for grouping/search. Return appropriate branch-specific information and shared asset fallbacks. Include other branches within the selected country/filters, not cross-country unless explicitly supported. Distinguish direct and aggregated counts and avoid double-counting.

- [ ] **P08-R03** — Maintain backwards compatibility with existing mobile API contracts during migration; document legacy field mappings and versioning. Preserve auth, authorization, privacy, errors and rate limits. No private user locations in public queries. Keep internal routing endpoints and credentials out of responses. Avoid N+1 queries and full-tree fetches, use pagination and sensible cache invalidation. Coordinate coverage/routing behavior with phase 10.

- [ ] **P08-R04** — Update Swagger request/response schemas, examples, validation, pagination, errors, coverage, branch data and compatibility. Execute automated integration assertions and Swagger smoke tests against isolated environment.

- [ ] **P08-R05** — Apply P06 centrally to public lists, search, map/viewport, direct detail visibility, brand/branch lists, counts, new outing/voting selection and recommendation endpoints. Preserve authorized historical access; reject blocked IDs submitted by older or modified clients.

- [ ] **P08-R06** — Coordinate media DTOs and compatibility with P17: direct URL, thumbnail, attribution and correct branch/brand distinction, with eligibility and authorization. Avoid image-byte proxying and unverified external URLs.

## Exit gate
geographic/brand searches, overlap dedup, counts, pagination, unsupported country handling, privacy and backwards compatibility pass.
