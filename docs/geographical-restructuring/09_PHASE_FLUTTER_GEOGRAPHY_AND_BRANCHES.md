> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 09 — FLUTTER DYNAMIC GEOGRAPHY, BRANCHES & UX

Prerequisite: phase 08.

## Requirements

- [ ] **P09-R01** — Update existing Flutter/Provider screens, widgets, models, repositories, API services and relevant cache schemas. Preserve visual design, navigation, Arabic/English, RTL/LTR, dark/light modes and responsive layouts. No unrelated redesigns.

- [ ] **P09-R02** — Retrieve active supported countries dynamically; default to Egypt and hide unnecessary country selector while only Egypt is active. Enable selection when multiple countries are supported. Persist chosen country and separate it from GPS, phone country and timezone. Load hierarchy/types dynamically, lazy-load children, support whole country where appropriate, governorate/region, city, district, neighborhood and optional lower levels. Support multi-selection (including Cairo/Giza together where enabled), localized name search, reset, clear selected labels and counts where useful. Selecting parent includes descendants; overlapping selection does not duplicate places. Invalidate incompatible selections/caches on country switch. Handle loading/empty/error/offline states; do not fetch full hierarchy every time.

- [ ] **P09-R03** — Update Discover, map filters, place search/details, Home previews where affected, outing creation, group/standalone outings, Smart Meetup, saved locations/private pins and offline map flows as relevant. Keep public vs private data separate. Maintain MapLibre category pins, clustering, viewport behavior and cached data. Display each physical branch separately with branch name and location/address; brand logos in place cards/details where appropriate, not as replacement for category pins. Search by brand name/alias, branch/place name, area and category. Show branch-specific ratings/prices/hours/images/contact/availability; no brand rating substitution.

- [ ] **P09-R04** — Implement functional View Other Branches for branded places with other eligible branches. Respect selected country and geographic filters; show relevant nearby branches, branch-specific ratings/prices/status and distance when available. Selecting a branch opens its own place details and supported map actions. Hide action if no other eligible branches; independent places have no unnecessary brand section. Use existing API and error patterns.

- [ ] **P09-R05** — Display service availability and unsupported-area states accurately; no fake coverage. Preserve previous Smart Meetup result pins and physical IDs. Do not introduce diversity sliders or unnecessary user settings.

- [ ] **P09-R06** — Hide excluded and review-pending catalog entries from all new selection flows and cached results according to P06. On an eligibility version change invalidate stale catalogue caches/pins; preserve authorized historical snapshots and private pins.

- [ ] **P09-R07** — Coordinate P17 image rendering, approved URL loading, attribution, shared brand logos, exact-branch photo and category fallback with existing Flutter widgets and caching. Preserve historical references and private media access.

## Exit gate
widget/unit tests for selection, localization, country switching with synthetic fixtures, map pins, brand search, other branches, independent place and offline/error states; run Flutter analyze and targeted build/tests where available.
