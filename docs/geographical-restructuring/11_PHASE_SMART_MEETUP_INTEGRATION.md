> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 11 — COUNTRY-AWARE SMART MEETUP & PHYSICAL BRANCH SCORING

Prerequisite: phases 03–10.

## Requirements

- [ ] **P11-R01** — Integrate flexible geography, service coverage and brands with existing Group and Standalone Smart Meetup. Select whole supported governorates or multiple regions, cities/districts/neighborhoods; Cairo and Giza individually or together loaded from backend configuration, not hardcoded engine logic. Validate country/participant permissions and existing location consent. Preserve saved starting locations and temporary overrides, transportation modes, realtime sessions, notifications and private location settings.

- [ ] **P11-R02** — Pipeline: country/coverage validation → geography and descendant selection → place availability and eligibility → optional category/budget/rating (and existing filters) → candidate selection/pre-ranking → Valhalla route/matrix per participant and physical branch → existing optimization/ranking. Apply inexpensive filters before routing. Preselection must not incorrectly discard suitable fair alternatives; measure behavior and use existing route batching/cache where appropriate. Use branch-specific coordinates, rating/review count, prices/currency, availability and hours. Do not route to brand centroids or substitute another branch's values. Preserve Bayesian weighted rating, distance, time, fairness and budget optimization. Unrated places remain explicitly unrated.

- [ ] **P11-R03** — Preserve Balanced default (distance/time), optional category including All, optional budget and rating, default 10 results, max 50 under existing result-limit contract, Search for More excluding returned physical IDs and previous selectable map pins. Preserve group/standalone authorization, existing outing/voting integration and session notification behavior. No unrelated changes to routing algorithms. Expose original recommendation scores and stable ranking inputs internally for phase 12; retain existing API response compatibility.

- [ ] **P11-R04** — Apply P06 eligibility before any candidate pre-ranking or Valhalla call, including Search for More and explicit brand search. Revalidate stale recommendations before new outing/vote selection.

## Exit gate
existing recommendation regression passes; country/region/branch filters verified before routing; original quality/ranking, session, privacy and result contracts preserved. Capture diversity-disabled baseline for phase 12.
