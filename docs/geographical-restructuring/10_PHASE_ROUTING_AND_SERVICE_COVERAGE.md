> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 10 — SERVICE COVERAGE & VALHALLA INTERNATIONAL READINESS

Prerequisite: geography schema and APIs; coordinate with Flutter phase 09.

## Requirements

- [ ] **P10-R01** — Separate known geography, populated public place data, actual routing coverage, and per-feature availability. Configure coverage independently for Discover, Smart Meetup, Valhalla, offline maps, imports and relevant features by country and region. Support enable/disable and documented precedence for parent/child rules, default-deny unsupported features, expose safe availability metadata via API and update Flutter states. Egypt is active; Smart Meetup targets Cairo/Giza (both or either) only where actual data/routing/config is ready. Do not claim support simply because a governorate exists or a road graph covers it. Preserve currently enabled features; report actual readiness.

- [ ] **P10-R02** — Keep existing Egypt road graph and current backend-to-Valhalla architecture. Configure routing service/provider identifier, supported coverage/regions/boundary, transport modes, dataset version/update, availability and health. Store private endpoints and secrets securely in backend config. Prepare simple coverage resolver that can support shared or regional/country-specific instances later; do not provision servers or download international datasets. Flutter calls backend, not private Valhalla. Maintain existing route/matrix/dynamic costing algorithms.

- [ ] **P10-R03** — Validate participant and branch coordinates, transport modes, service coverage and route availability. Handle unsupported/outside coverage, disconnected networks, unreachable places, timeouts and unavailable routing with clear errors; never fabricate ETA. Do not enable cross-country Smart Meetup routing without separately designed business rules and routing coverage. Test mocked and real local/isolated routing when available; report what is not verified.

## Exit gate
deterministic service availability, routing coverage checks and independent feature flags verified; no additional deployment/infrastructure.
