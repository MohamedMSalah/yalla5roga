> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 12 — MANDATORY QUALITY-AWARE RECOMMENDATION DIVERSITY

Prerequisite: phase 11; original scores and routing results available.

## Requirements

- [ ] **P12-R01** — Diversity is required, enabled by default for general Smart Meetup, and applied after original scores are calculated. It must improve variety without materially sacrificing travel time/distance, fairness, budget, ratings or user preferences. Never replace the existing optimizer, overwrite original scores, or add extra routing calls solely for diversity.

- [ ] **P12-R02** — Evaluate lightweight deterministic re-ranking: repeated-brand soft penalty, score-aware representation limits or marginal relevance approach. Select one maintainable implementation and document measured choice. Track original score, diversity adjustment, final score/rank, stable tie-breaker (e.g. original rank and place ID) and configuration version. Use actual existing score direction/scale; normalize only if necessary and justified. Do not group all unbranded businesses into a single pseudo-brand. Never use unverified brand matches to penalize unrelated businesses.

- [ ] **P12-R03** — Prefer different verified brands/independent businesses when original recommendation scores are comparable. Allow multiple same-brand branches where clearly better (travel time, max participant time, fairness or original quality), or when other eligible options are exhausted. No unconditional one-per-brand cap; do not return fewer valid places merely to increase variety. Protect score quality and important fairness/time dimensions with configurable guardrails and measured thresholds; do not invent untested production values. Preserve all hard filters. Explicit brand searches or brand-constrained recommendation requests disable inappropriate cross-brand diversity and still rank actual branches independently. Conditional category diversity: only evaluate when category is All/unset; apply if beneficial and quality-protected, never add unrelated categories to explicit filters. Record if not justified.

- [ ] **P12-R04** — Example: similar scores for three McDonald's branches, two KFC branches and several alternatives should yield more variety. If two McDonald's branches are substantially more fair or faster, both may remain near top. If limited brands exist, fill with remaining eligible branches. These examples are illustrative, not hardcoded ranking.

- [ ] **P12-R05** — Across Search for More: use session-scoped returned physical IDs AND verified brand representation counts from previous batches; apply diversity against accumulated results. Retain earlier results/pins and their order, no duplicate physical IDs; permit repeats when justified. Preserve default 10 and max 50 under existing contract. Use deterministic session-aware pagination, atomic/concurrency-safe next-page behavior and retry idempotency; avoid returning duplicate batches on rapid requests. Reset on new search; invalidate state when preferences/participants/coverage change as appropriate. Do not leak state across users/sessions. Store minimal state using existing mechanisms, not new paid infrastructure.

- [ ] **P12-R06** — Configuration: enabled default, repeated-brand penalty/soft limit, comparable-score threshold, minimum quality and time/fairness protections, conditional category diversity, explicit brand behavior and fallback. Backend-managed, no compulsory user sliders. Reuse scored candidates/Valhalla results and batch brand metadata; avoid N+1/pairwise blow-up.

- [ ] **P12-R07** — Test and compare on representative fixtures and safely available data: distinct brands, max same-brand representation, independent count, category variety, original and final scores, average/max travel time, fairness, result completeness, execution time, DB query count, extra Valhalla calls (target zero solely for diversity), cross-page diversity and deterministic output. Include superior branches, few candidates, explicit filters, no brands, tied scores, pagination concurrency, resets and disabled/config comparison. Document thresholds and limitations.

- [ ] **P12-R08** — Diversity must never reintroduce excluded or review-pending places. Revalidate candidates against P06 on subsequent batches; retain historical result records but mark newly excluded pins unavailable for new selection.

## Exit gate
measurable diversity improvement on suitable fixtures, verified hard-filter preservation, protected quality/fairness/time, no missing eligible results due solely to diversity, no duplicate physical IDs or reordering prior pages; actual benchmark results recorded.
