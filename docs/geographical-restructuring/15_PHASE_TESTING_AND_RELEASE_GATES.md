> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 15 — FULL REGRESSION, MIGRATION REHEARSAL & RELEASE GATES

Prerequisite: phases 01–14 and 17; independent safe tests may run earlier.

## Requirements

- [ ] **P15-R01** — Run actual database/Prisma validation, migration integration tests, backend unit/integration tests, Swagger API smoke verification, Flutter unit/widget/integration tests, static analysis, TypeScript checks, relevant builds, query plans and benchmarks. Use existing project commands. Record command, environment, pass/fail/skip counts and actual failure details. Compare with pre-existing test baseline; do not conceal failures.

### Coverage checklist
- [ ] **P15-R02** — Country uniqueness, localization, optional levels, same-country parent constraints, cycles, contextual uniqueness, aliases, ancestor/direct/descendant counts, overlaps and country isolation; synthetic second country can be configured without schema changes.
- [ ] **P15-R03** — Geography classification at edges/missing coordinates, source provenance, unresolved review, OSM import idempotency, retries, concurrency, no false city classification, category/prohibited/closed rules.
- [ ] **P15-R04** — Global brand identity, independent places, same-name unrelated businesses, multiple same-brand branches including same mall, independent ratings/prices/hours/status, shared assets/overrides, View Other Branches, map search and stable physical IDs.
- [ ] **P15-R05** — API filters, pagination, Swagger contract, auth/privacy, unsupported country and region, coverage, legacy clients, Flutter country selection/hiding, RTL/LTR/dark/light, branch cards, offline/loading/error states.
- [ ] **P15-R06** — Smart Meetup group/standalone, permissions, branch routing, coverage/unreachable cases, original scoring/Bayesian ratings, optional filters and Balanced default, 10/50 contract, diversity enabled/disabled, quality guardrails, comparable and superior branches, explicit brand and category restrictions, independent places, limited availability, cross-page diversity, duplicate prevention, deterministic ordering, retry/concurrency/reset and prior pins preserved.
- [ ] **P15-R07** — History/voting/attendance/saved references, private pin segregation, snapshots, cache isolation/invalidation, performance and storage.

- [ ] **P15-R08** — Rehearse migration and rollback from verified restorable backup in isolated environment. Reconcile primary-key sets, unchanged fields, relationships, counts and classification evidence; prove no legitimate physical place or user data loss. Test production-style cutover/compatibility without touching production. Require explicit separate production approval. Mark any failing safety gate BLOCKED; fix in-scope defects before declaring ready. If real Valhalla/Neon/device unavailable, use mocks/fixtures for appropriate tests and clearly state unverified real integration.

- [ ] **P15-R09** — Verify P06 end-to-end: existing catalogue scan; prohibited and mixed-use fixtures in Arabic/English; manual review; suppression across sources and sync; policy version changes; direct-ID rejection; cached/offline data; branch-specific exclusions; historical authorization; counts and zero new recommendations of blocked/review-pending places. Confirm blocked candidates never reach Valhalla. Reconcile eligible/excluded/review totals and unchanged physical ID sets.

- [ ] **P15-R10** — Execute P17 media regression and security/rights checklist, including exact branch identification, source permissions/attribution, external/R2 delivery, shared logo fallback, broken URL and SSRF checks, withdrawal, exclusion, private media, offline and migration preservation. Verify with actual tests; distinguish mocked and live evidence.

## Exit gate
actual evidence for all relevant requirements, integrity and rollback passed, no unexplained regressions or safety blockers. No production deployment claim.
