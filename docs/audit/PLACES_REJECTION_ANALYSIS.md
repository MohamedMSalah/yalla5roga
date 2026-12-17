# Egypt provider decisions, 16 December 2026

The November V3 extracts contain **609,803 provider observations**. Of these, 580,417 were rejected, one failed validation, one was closed and 29,384 remained in review. The 24,535 preliminary candidates are a subset of review. There were zero automatic approvals. The [coverage replay](PLACES_COVERAGE_REPORT.md) uses the same files and confidence floor. The separate supplementary queues are outside this denominator.

## First reason recorded

The historical audit ran policy checks before provider normalization. The following rows are exclusive. A prior rejection can hide other defects.

| First reason | OSM | Overture | Treatment |
| --- | ---: | ---: | --- |
| Invalid or unmapped OSM | 268,051 | 0 | Reject |
| Low confidence | 0 | 225,907 | Reject |
| Unmapped Overture taxonomy | 0 | 50,891 | Reject |
| Irrelevant activity | 8,407 | 24,466 | Reject |
| Prohibited primary source | 548 | 1,168 | Reject |
| Private access | 979 | 0 | Reject |
| Invalid name | 1 | 0 | Invalid |
| Permanently closed | 1 | 0 | Closed |
| Mixed or ambiguous | 837 | 3,997 | Review |
| Temporarily closed | 13 | 0 | Review |
| Unverified | 2 | 0 | Review |
| Pending area and identity | 6,891 | 17,644 | Review |
| **Total** | **285,730** | **324,073** | |

## Independent checks beyond the first reason

- **OSM taxonomy.** Running the importer's `normalizeOsm` again separated 258,264 entries without any of the seven current primary tag keys from 9,787 with unsupported combinations. No missing identifier, blank fallback name or invalid point accounted for a combined rejection. The first available tag in diagnostic priority order identified 212,726 residential roads, 9,690 tertiary roads, 7,178 neighbourhoods, and 1,802 places of worship. Missing current primary tags can include historical prefixes. Keep the lifecycle checks.
- **Overture taxonomy.** Of 50,891 taxonomy failures, 49,095 had unrecognized tokens, 1,762 had no primary, hierarchy or basic category, and 34 had a mapped alternate alone. Common first tokens included dental clinics (3,271), geographic entities (3,145), doctors' offices (1,127) and places of worship (1,105). An alternate alone cannot establish a venue's primary activity.
- **Confidence.** All 225,907 low-confidence entries had a numeric score below 0.70. Of these, 179,454 had unsupported taxonomy, 16,342 had no taxonomy and just 30,111 mapped. At 0.60, 35,932 would clear the score gate and 6,796 of them mapped. At 0.50 those counts become 99,918 and 16,924. These are overlapping sensitivity scenarios with no status, identity, rights or geography clearance. The cutoff stayed at 0.70.
- **Names.** All 609,803 had at least one usable nonblank name field. 1,523 OSM observations, including 542 preliminary candidates, relied on the Arabic or English fallback. Checking normalized characters and the minimum length independently flagged 17 OSM and eight Overture names, including 13 inside the combined OSM rejection. Only one reached the explicit invalid-name outcome. Neither a missing translation nor a missing brand was a rejection rule. 3,550 OSM and all 17,644 Overture candidates had neither explicit Arabic nor English names. Original-script names remain intact.
- **Coordinates.** Zero missing, nonfinite or out-of-range coordinates in these files, including OSM center fallback. The earlier V3 scope verification and this candidate replay are distinct from upstream extraction. The manifests report 9,789 missing governorates before the Overture export. OSM records 302,390 named objects scanned, 218 missing governorates, three ambiguous governorates and two invalid relation geometries. These counters do not explain the entire scan-to-output difference. Do not infer loss reasons for the unaccounted portion or assume all upstream unnamed features were scanned.

## Upstream overlap

For Overture, expand `payload.record.sources` in the raw Parquet, distinct by provider line, lowercase dataset and record ID, then join to the normalized table by source and line. Each entry also references Overture for confidence. Excluding this metadata contributor, 28 observations had two dataset labels. All paired Meta with PinMeTo (11), OpenTravel (10), Uberall (4) or Overture Signals (3). Two of the 28 were preliminary candidates.

| Dataset | Observations | Distinct non-null reference IDs | Preliminary candidates |
| --- | ---: | ---: | ---: |
| Meta | 310,867 | 293,747 | 15,327 |
| Foursquare | 6,781 | 6,781 | 1,963 |
| Microsoft | 3,397 | 3,397 | 244 |
| AllThePlaces | 1,478 | 1,477 | 104 |
| Uberall | 901 | 901 | 7 |
| PinMeTo | 659 | 659 | 0 |
| OpenTravel | 15 | 15 | 0 |
| Overture Signals | 3 | 3 | 1 |

An upstream attribution cannot be counted as a second independent branch. Provider observation IDs were unique within source and object type. Repeated contributor IDs require investigation before merging or counting as independent corroboration. No direct Foursquare release was joined. Keep the separate 232 All The Places and 161 Wikidata observations in their own rights and identity queues. The [original source and license register](NATIONWIDE_CATALOG.md) includes the 42 rights holds.

## Follow-up

Prioritize the 34 alternate-only classifications for human review, inspect mapped low-confidence sources against independent dated evidence and review the 4,834 mixed signals separately. Never approve from text alone. Preserve all source releases, denials, policy flags, exact provider identifiers and historical names through reassessment. Re-run the original audit whenever provider policy or taxonomy changes. This replay preserves those historical first reasons and independently rechecks dimensions. It does not re-certify eligibility under a future policy.

## Reconciled exclusions and December comparison

The 585,268 observations outside the preliminary subset reconcile to **580,417 historical rule rejections + 1 invalid name + 1 closure + 4,849 deferred** (4,834 mixed, 13 temporarily closed, two unverified). Exactly 24,535 remained preliminary. Zero unprocessed rows, zero coordinate failures within the two V3 files, zero rows rejected solely for absent optional data, zero separate first-reason licensing failures and zero first-stage duplicate removals. The 33 historic duplicate decisions and 749 identity ambiguities occurred *within* preliminary candidates. Rights screening and geography have separate denominators. A zero first-reason count does not certify all licenses or mean all optional fields were present. The diagnostic address field (OSM addr:full or first Overture freeform) was blank in 285,728 OSM and 37,304 Overture observations. That includes 6,891 and 2,072 preliminary candidates respectively, even when other component fields existed.

The [classification replay](PLACES_CLASSIFICATION_REPORT.md) identified 156 additional exact mappings, not 156 verified category errors. A provider's factual miscoding cannot be established solely from its own taxonomy. Keep old decisions immutable.

| December OSM first outcome | Observations |
| --- | ---: |
| Invalid or unmapped OSM | 268,559 |
| Irrelevant activity | 8,502 |
| Private | 979 |
| Prohibited | 566 |
| Mixed | 846 |
| Temporarily closed | 13 |
| Unverified | 2 |
| Invalid name | 1 |
| Permanently closed | 1 |
| Preliminary | 6,977 |
| Main extract total | 286,446 |
| Additional unnamed-category review observations outside main extract | 14,901 |

The December PBF reader counted 303,404 named callbacks. There were 301,347 unique type/ID outputs, including 14,901 from the supplemental pass. The main pass counted 219 missing governorates, three ambiguities and two invalid relation geometries. The supplement counted 52 missing and two invalid relation geometries. The remaining 1,779 callback difference cannot be equated with rejected destinations. The reader counts relation callbacks before it assembles areas and can report geometry failures in both passes. No missing coordinates were inferred.

Of the December OSM IDs, 285,577 also occurred in November and 15,770 were first seen in this comparison, including the wider tag scope. Another 153 were absent, with no closure inferred. Of 6,977 preliminary OSM rows, 6,881 had already been preliminary, 93 had new IDs and **three recovered** from prior non-preliminary outcomes. Overture remained unchanged. The current broad review universe is 625,420 (301,347 + 324,073). GeoNames, Wikidata and chain datasets add 35,424 separate evidence rows before overlap. None of these additive observations measures physical venues.
