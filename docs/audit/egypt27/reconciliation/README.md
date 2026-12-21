# Nationwide observation reconciliation · 18 December 2026

This is a local research checkpoint. Production has a different data history. Do not restore these fixtures to a live project.

| Metric | Restored baseline | Audited fixture |
|---|---:|---:|
| Canonical IDs | 27,034 | 27,046 |
| Discoverable IDs | 25,978 | 25,989 |
| Hidden IDs | 1,056 | 1,057 |
| Areas | 1,691 | 1,691 |
| Brand entities | 100 | 100 |
| Branded physical places | 1,034 | 1,035 |
| Legacy review queue | 63,690 | 63,662 |
| Public places with description | 183 | 25,989 |
| Completed Prisma migrations | 26 | 27 |

The 12 additions are recoveries. One existing duplicate was suppressed, with both historical IDs preserved. Canonical growth was 0.044%. No research-only rows count toward coverage. The public view permits unknown operational status. Discoverability is an upper bound on verified operating venues.

| Region | Previous | Now | Full objective | Upper bound |
|---|---:|---:|---:|---:|
| Cairo | 8,888 | 8,889 | 40,000 | 22.22% |
| Giza | 3,705 | 3,707 | 25,000 | 14.83% |
| Alexandria | 3,043 | 3,043 | 20,000 | 15.22% |

The three regions total 15,639, or 18.40% of 85,000. Of 417 areas, 201 remain empty and 107 have one to four visible places. Geographic-coverage.csv covers all 1,691 area IDs. City names use available city evidence. Districts, neighborhoods, localities and settlements are area types, not proven nested levels. Blank city and district parents are unknown. The 300,000 nationwide objective remains open.

## 1–4 · Evidence and rejection accounting

The retained pre-change ledger contains **961,268 observations and 646,181 distinct provider keys**. It includes 24,535 pilot evidence records, 625,420 original rows, 161 national Wikidata claims, 532 GeoNames references, 209 metro claims and 310,411 city rows including 58 outside scope. It does not reconstruct discarded downloads. The original OSM supplement uses OSM IDs. Of 6,688 OSM keys previously treated as new in the city comparison, 6,680 already existed in the supplement. All 17,644 pilot Overture keys recur. The city Overture batch added 19,587 keys. Different releases of one provider are not independent corroboration.

[Observation reconciliation](observation-reconciliation.csv) includes grouping totals with blank dimensions. [Source yield](source-yield.csv) counts first appearances in retained chronological order. [Category statistics](category-statistics.csv) includes unmapped types and missing tokens. Geographic and source totals must count distinct destinations again at each level. Never sum overlapping canonical counts. Acceptance measures the recorded eligibility gate, rejection the primary excluded disposition, and visible percentage the observation link to a public ID. The recorded gate can differ from the latest known link.

| Primary before recovery | Rows |
|---|---:|
| Excluded | 711,131 |
| Specific evidence missing | 158,547 |
| Pending | 27,447 |
| Linked | 25,823 |
| Duplicate or repeated | 17,796 |
| Creation attributed | 17,302 |
| Suppressed link | 2,027 |
| Earlier origin uncertain | 1,195 |

These sum to 961,268. The duplicate total includes 17,644 prior-release rows, 13 repeated claims and 139 explicit duplicate dispositions. The 63,690 legacy queue is a separate workflow cohort. [Remaining queue](remaining-queue.csv) removes 28 resolved observations. The city and institutional review cohorts overlap it. They are not additive.

[Exclusion reasons](exclusion-reasons.csv) provides counts, shares, regions, category families and sample keys. [Rule notes](RULES.md) and [SQL](../../../../backend/scripts/egypt27/audit/02-ledger.sql) give precedence and evidence. [Suppression breakdown](suppression-reasons.csv) may list several causes per place. The private CSV retains source decision, reason, secondary geographic flags and IDs.

**14,414 city-eligible rows** yielded 173 new IDs (53 directory branches and 120 Overture venues including five institution reviews). 2,413 OSM and 11,828 Overture rows linked to 14,219 pre-existing IDs. All 14,414 had a visible link at the checkpoint, including 730 branded observations. No unmatched, blocked or silently dropped eligible row was found in that batch. The 22 excess links are repeated destinations, not evidence of 22 bad merges. There is no per-attempt exception log proving historical inserts never retried. Across all older gates [10,653 unlinked observations](eligible-not-inserted.csv) included 6,560 original OSM/Overture identity holds. This pass linked 27 previously eligible rows. The private unlinked-eligible.csv retains the before state and resolution ID.

## 5–11 · Geography, identity and licensing

[Governorate matrix](governorate-category-matrix.csv) describes observations. [Final regions](final-regions.csv) counts current destinations. [Area evidence](geographic-coverage.csv) identifies empty areas, local categories, research status and remaining work. [Mapping review](mapping-review.csv) flags category disagreements including 610 bakery and 608 library records from the city extract. A label alone cannot distinguish a public library from a shop, or retail bakery from production premises. [Policy](category-policy.csv) is versioned candidate guidance for audit imports. Legacy classifiers remain versioned separately.

[Pair evidence](duplicate-audit.csv) covers historical matches. [Nine additional pairs](nearby-identities.csv) have equal folded names and categories within 75 m. These are leads. One pair has equivalent Arabic and English street addresses but physical unit evidence remains missing. Existing place IDs were never rewritten. See [recovered places](recovered-places.csv), [source links](review-links.csv), [brand audit](brand-branch-audit.csv) and [complex memberships](mall-tenants.csv). The registry labels 21 brands verified and 79 unverified. A non-null brand ID does not certify every branch. Complex memberships are research relations in audit27, not a new mobile contract.

[Sources and decisions](SOURCES.md) describes the ten museum, restaurant and branch recoveries, the duplicate redirect, targeted research and licence limits. New Wikidata claims and Pleiades references are reported separately in [institution decisions](institutions.csv), [type breakdown](acquisition-categories.csv) and [heritage screen](heritage-coverage.csv). Including both screens gives 962,895 retained rows and 647,556 provider keys. No blanket promotion of ancient settlements, private venues or uncertain businesses occurred.

## 12–17 · Delivery and remaining work

[Descriptions](description-coverage.json) are factual category and location summaries. The old cities/enrich.sql explicitly restricted publication to selected additions, units and metro records to limit revision churn. It did not implement an approval queue. Of 15,636 drafts, 15,574 pairs reproduced exactly, 61 were recomposed from current labels without complex hints, and the suppressed duplicate stayed hidden. The other 10,354 visible IDs received label-based copy. Existing plain descriptions survived. Validation checked nonempty language labels, lengths, visibility and script, not native-speaker review. Foreign proper names are retained. No new claims of hours, accessibility or current operation were generated.

The migration adds nullable translations and clears stale copies on changed identity, category, location area or description. Only detail responses join the new columns. Flutter selects the active language and falls back to legacy copy. Marker payloads stay compact. Apply the migration before releasing this backend. Publishing all copy creates catalogue changes, so batch any eventual production backfill.

The API probes caught strict RFC variant validation rejecting 15,160 PostgreSQL place IDs, including 15,150 prior IDs. Another 11,919 visible rows referenced areas with non-RFC bits. Catalogue identifiers now accept hexadecimal GUID shape, including change cursors. Session and authentication identifiers remain separate.

[Performance and validation](VALIDATION.md) covers PostgreSQL, Node, Flutter, SQLite, Smart Meetup and Cloudflare. [Machine totals](final-catalogue-statistics.json) and [continuation](RUNBOOK.md) include restoration checks. Exhaustive source discovery, complete administrative ancestry, manual branch verification and physical-device validation remain outstanding.
