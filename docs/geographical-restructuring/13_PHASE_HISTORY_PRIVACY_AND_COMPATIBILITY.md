> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 13 — HISTORY, PHYSICAL REFERENCES, PRIVACY & COMPATIBILITY

Prerequisite: phases 03–12.

## Requirements

- [ ] **P13-R01** — Audit every consumer of place and geography identifiers: outings (group/standalone), place voting, final destination, maps/navigation, ETA, attendance/GPS check-in, saved places, private pins, historical snapshots, notifications, chat links if applicable, and API clients. Every physical action uses canonical physical place ID, never generic brand ID. Preserve IDs, existing votes, images/ratings/prices and dependent foreign keys. Closing one branch does not affect others or rewrite historical records. Brand rename/logo change does not corrupt historical outing snapshots. Maintain existing location snapshot behavior and handling of closed/unavailable places.

- [ ] **P13-R02** — Preserve current authorization and privacy: pending invitations confer no group privileges; maintain standalone access rules; enforce participant authorization for recommendation/outing state and location sharing. Respect approximate/hidden/per-group privacy and consent. Do not expose exact private starting locations through public geography/brand APIs, caches or migration reports. Private locations remain separate from public POIs; never classify/import into public catalog. Ensure no cross-country or cross-session cache leaks and no sensitive data in logs.

- [ ] **P13-R03** — Review API/Flutter compatibility with existing clients, cached IDs, legacy geographical fields and rollout ordering. Use additive changes and explicit migration paths; do not remove legacy fields in this phase. Review rollback of app/backend schema compatibility; do not silently reinterpret old area strings as IDs. Update docs and tests for changed contracts.

- [ ] **P13-R04** — Apply P06 historical-access exception only to authorized existing outings, votes and saved references; never offer excluded places for new selections. Preserve snapshots, IDs and dependent records.

- [ ] **P13-R05** — Preserve media references and authorized historical access per P17; withdrawn or unlicensed media must use safe fallback without rewriting historical place IDs. Keep user uploads/private media separate and preserve account deletion requirements.

## Exit gate
existing physical references and historical snapshots preserved; auth/privacy negative tests and old-client compatibility pass in isolation, blockers documented.
