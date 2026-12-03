> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 05 — VERIFIED BACKUP, GEOGRAPHY BACKFILL & BRAND ASSOCIATION

Prerequisite: phases 01–04, verified isolated database target.

## Requirements

- [ ] **P05-R01** — Prepare an expand-and-contract migration: add schema first, backfill safely, validate, switch readers/writers during controlled rollout, retain legacy fields until separate contract approval. Document old-client compatibility and rollback/cutover including concurrent writes and reconciliation. Create a restorable backup of the authorized source and test restoration in isolation; use isolated Neon branch/test DB for all writes. Verify target before executing. Do not store backup dumps with secrets or personal data in Git.

- [ ] **P05-R02** — Import verified Egypt administrative boundaries/metadata where available (all governorates, applicable subdivisions) and source versions. Use coordinates and point-in-polygon where appropriate, handle overlaps/boundary ambiguity and missing/invalid coordinates; use trustworthy source identifiers and aliases as supporting evidence. Classify each existing place to its most specific verified geographic entity; queue unresolved records rather than guessing. Normalize Arabic/English names, preserve aliases and safely reconcile duplicate geographical entities with dependent FKs. Retain source metadata and audit history. No automatic physical place merges/deletion.

- [ ] **P05-R03** — Identify verified brands and link existing physical places based on sufficient evidence; do not associate based solely on similar names or proximity. Preserve unrelated independent businesses. Record ambiguous brand associations and candidate duplicate physical records for manual review. Existing branch IDs and all place IDs must survive. Preserve all images, ratings/reviews, prices, categories, hours, vibes, sync/status history, saved/private locations, outings, votes, attendance, snapshots, user data and existing foreign keys. Do not modify private location data unnecessarily.

- [ ] **P05-R04** — Run batched, resumable, idempotent scripts with transaction boundaries, dry-run/report and safe retry; avoid excessive locks or Neon compute. Validate primary-key sets, FK consistency, unchanged-field invariants, counts, no orphaning, hierarchy constraints, duplicate prevention and classification samples. Test rerun and rollback rehearsal. Keep destructive consolidation and legacy field removal separately approved. Preserve raw source fields. If any unexpected loss or corruption occurs, stop, document, and recover only in isolated environment.

- [ ] **P05-R05** — Deliverables: migration scripts and dry-run, source/verification provenance, classification review queue with non-sensitive IDs, MIGRATION_REPORT.md, ROLLBACK_PLAN.md, baseline comparison and test evidence.

- [ ] **P05-R06** — Preserve eligibility and suppression metadata through backfill. Treat deliberate catalogue exclusion in P06 as a status change, never as unexpected physical ID loss. Record baseline protected fields and allowable changes.

- [ ] **P05-R07** — Coordinate additive hybrid-media schema with P17. Preserve image IDs, URLs/object references, owners and historical references; unknown licenses are review-pending, not implicitly authorized. Do not delete existing files or mirror external images during migration.

## Exit gate
verified restorable backup and isolated migration/rollback; all existing physical IDs preserved and integrity checks pass. Unresolved geography/brands explicitly tracked. No production writes.
