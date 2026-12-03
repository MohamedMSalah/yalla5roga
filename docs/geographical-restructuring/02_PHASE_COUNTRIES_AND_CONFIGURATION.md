> **Historical.** Superseded pre-V2 geography plan. Storage names, commands and release claims belong to that revision. Use the [Database V2 architecture](../DATABASE_ARCHITECTURE.md) for current work.

# PHASE 02 — COUNTRIES & INTERNATIONAL CONFIGURATION

Prerequisite: phase 01.

## Requirements

- [ ] **P02-R01** — Create or extend a countries entity with stable ID, unique ISO 3166-1 alpha-2/alpha-3 codes, localized names, international calling code (not necessarily unique), ISO 4217 default currency, default/supported languages and IANA timezones, flag identifier, map center/zoom, boundary reference, active status and timestamps. Use extensible translations or equivalent established architecture. Country defaults are not universal rules for every user or establishment.

- [ ] **P02-R02** — Seed Egypt only: EG, EGY, EGP, +20, Africa/Cairo, Arabic and English. Additional countries must stay inactive or absent in production. Support configurable country-specific geography terminology/type mappings, place discovery, Smart Meetup, transport modes, routing, offline maps, import, budget ranges, authentication/OTP/WhatsApp provider availability and feature flags. Keep private endpoints/secrets in secure configuration, not public country responses.

- [ ] **P02-R03** — Remove unnecessary Egypt/Cairo/Giza/EGP/+20/Africa/Cairo hardcoding from reusable geographical logic; retain appropriate Egypt launch configuration. Do not replace authentication or payment architecture. Support future locale/currency/phone/timezone configuration without implementing unrelated integrations. Distinguish selected search country, physical GPS location, phone country code and user timezone; support multiple timezones and local opening hours.

- [ ] **P02-R04** — Use an additive migration in an isolated environment, coordinate with phase 03 for boundary relationships. Test stable IDs, uniqueness, disabled country handling and synthetic second-country configuration without schema changes.

## Exit gate
Egypt is the only active country, country config is extensible and verified; no international datasets or paid services introduced.
