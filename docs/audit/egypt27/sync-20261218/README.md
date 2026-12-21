# Egypt catalogue checkpoint · 18 December 2026

Neon main is authoritative. Database revision 74628 at 11:45 UTC. Both transactions committed. No release of application code. No branch changes. Keep the frozen local audit fixture and its original 27,046 IDs. Apply this report and the two ledgers as an overlay when planning further reviews. Never replay the initial import against a later revision.

| Stage | Canonical | Discoverable | Active place holds | Added | Enriched |
|---|---:|---:|---:|---:|---:|
| Before | 8,028 | 8,028 | 0 | | |
| Initial transaction | 26,328 | 25,733 | 595 | 18,300 | 7,433 |
| Siwa and entrance review | 26,329 | 25,731 | 598 | 1 | 0 |

[Production by governorate and category](production.csv) uses ALL for subtotals. Coverage reaches all 27 governorates. There are 761 referenced or pre-existing areas, 99 brand entities, 1,028 assigned branches including 1,021 visible and 26,496 source links. Brand assignments do not certify all brands. The baseline registry has 21 verified brands. No automatic translation of proper names was performed. All visible IDs have both descriptions, 1,129 have both explicit language name columns. The canonical schema has no separate mandatory city table. The area and governorate polygons cover all visible points. City-level and street-level evidence remains incomplete.

**Maximum progress is 25.731%**. At least 74,269 further distinct destinations are required. 25,725 visible IDs have unknown operational status. The public view allows that status. Visible rows are not proof of independent current-operation checks. Do not count observation, suppression, brand or candidate totals toward the milestone.

## Reconciliation and recovery

[Preflight](reconciliation.csv) groups the frozen 27,046 rows by region, category, existing ID and issue. All 8,028 IDs matched on coordinates, category, normalized name and area, and all original provider keys matched. 599 possible brand enrichments had no previous brand. No existing brand was replaced. The import filled missing descriptions and brand IDs only on visible matches. Original rows were guarded by UTC row fingerprints, transaction locks, active policy and revision-independent final membership checks. The 595 holds comprise 573 already hidden in research, 20 ambiguous close folded-name matches and two unsuitable or ambiguous activity signals. No automatic merge of those ten pairs. Of 718 excluded new rows, 484 were hidden, 212 bookstores and juice shops lacked production policy approval and 22 had activity conflicts. One unreferenced brand stayed local.

The second transaction resolved ledger rows 42454, 80657 and 576901 as one physical site, [Mountain of the Dead](https://www.wikidata.org/wiki/Q14209830), with two OSM records and one Overture observation. [Egypt's Ministry of Tourism and Antiquities](https://mota.gov.eg/ar/الآثار-والمتاحف/المجلس-الأعلى-للآثار/دليل-المواقع-الأثرية-المفتوحة-للزيارة-جديد/مقابر-جبل-الموتى/) lists the tombs for visitors. The record uses the Wikidata point, corroborated within 60 m, and no invented street. Three separate entrance markers in Giza, Minya and Matrouh were put on review hold pending evidence they are destinations in their own right. Existing 382 provider suppressions remain.

## Evidence files and continuation

[Coverage](coverage.csv) combines separate dimensions by category and governorate. Raw and dispositions cover the fixed 961,268-row observation ledger. Linked observations are recorded creations, links and legacy origins, not unique venues. Pending includes insufficient and suppressed. Earlier supplemental screens and new regional claims are separate overlapping evidence cohorts. See [prior reconciliation](../reconciliation/README.md) for the original 302 institutional and 1,325 heritage claims. Regional claims are listed as unmapped until classified. The legacy queue overlaps those dispositions. Never sum overlapping cohorts or brand subtotals.

[Legacy screening](legacy-screen.csv) records a second automated review of 63,662 rows with verified polygon containment, locality hints, activity tokens and nearby folded-name tests against available language labels. No rejection for an absent street alone. Three rows resolved, 36 proposed unsupported-type exclusions awaiting confirmation, 63,623 further unresolved. The 63,659 unclosed rows need better evidence. The screen did not establish the true category, address or operating status for every observation. [Prior exclusions and pending](revisit.csv) rescreens 897,125 rows, including 48,627 requiring independent evidence, 7,366 geographic issues and 708 nearby matches requiring branch review. Five observation versions point to the Siwa recovery. Row-level traces are private.

The smallest visible inventories are North Sinai (71), New Valley (87), Qena (103), Beni Suef (174), Aswan (184) and Sohag (194). Use the [area inventory](../reconciliation/geographic-coverage.csv) for local research boundaries, then compare with current main before accepting a new record. Prioritize independent licensed municipal and tourism inventories, georeferenced branch lists with permission, visitor access and closure records, and address or phone evidence for ambiguous branches. [Foursquare](https://huggingface.co/datasets/foursquare/fsq-os-places) requires account data sharing and agreement to partner marketing terms. No acceptance on the user's behalf. Existing Overture and OSM layers heavily overlap prior releases. See [licences and prior acquisition](../reconciliation/SOURCES.md). No fresh full OSM, Overture, mall or chain refresh in these two transactions.

## Regional acquisition

[Wikidata input hashes](claims.log) cover 3,811 CC0 claims for 3,465 items. Arish, Kharga, Siwa, Dakhla and Tanta used 22 km radii. Tanta reached the 3,000-row cap and needs subdivision. Qena, Sohag, Beni Suef, Aswan, Farafra and Fayoum used 18 km radii with restricted visitor types. Screening considered 103 distinct item leads across the 11 searches. A type, nearby label or ancient site alone does not establish visitor access. Dendera Temple complex (Q735254), Philae (Q1503673) and Aswan Botanical Garden (Q31844053) have no verified covering area in the fixture despite location evidence. Prioritize licensed island and district polygons, then compare the whole complex and entrances. Do not assign a nearby mainland area. Check reopening evidence before promoting [Kharga](https://www.shorouknews.com/news/view.aspx?cdate=08042026&id=957e35bd-ab56-4047-934a-b6df13ebf203) or [Arish](https://www.elwatannews.com/news/details/5612773) museums. Regional rows retain the pre-recovery nearest canonical point for triage. That point is not an identity decision.

## Verification

The isolated restore used schema and catalogue tables, local brand market and alias seeds and a separate revision counter. No private users restored. Both SQL imports were run twice there, with no duplicate writes. The pre-import and current PostgreSQL COPY streams for 32 protected tables matched by SHA-256 in memory. This includes users, messages, notifications, group and outing relationships and saved places. No Firebase operations. No invalid indexes or unvalidated constraints. No missing licence or attribution, broken assigned brand market, or uncovered area or governorate among visible IDs. Final production counts by region and category and both ordered digests equal the local rehearsal.

- Catalogue digest abadebe40e7823dc469b20327331888f
- Source-link digest 90e35fe687df1bebf384680aabb9bfb4
- Main logical database size 173,965,312 bytes at verification. One active connection at the final sample. Initial place insertion 14.44 s, vibe insertion 38.24 s, final batch validation and change block 1.04 s. Prefer smaller future batches. These measurements do not characterize peak production load.
- [API samples](api.json) and [Siwa](siwa-api.json) ran through local Express using a read-only connection to main. Production API_BASE_URL is empty. No independently hosted listener was verified. Nationwide Arabic and English search, details with both descriptions, nearby, empty revision delta, category and governorate cells, a brand filter and bounded meetup repository calls passed. The Siwa ID returned for both full translated names. No live route call. No field-device or installed storage assertion. A real cross-revision device refresh and visual marker clustering remain unverified.
- Backend 497 passed, 59 skipped. Python 24 passed. TypeScript no-emit passed. Express/OpenAPI matched 220 operations excluding two explicit local transports. Flutter host 468 passed, three skipped. Dart analysis 56 infos, exit zero. Separate nearby suite six passed. Downtown Cairo 2,416 rows, 1,409,024 SQLite bytes, 105 ms import, 2.476 ms local search p95. Retention sample peaked at 4,718,592 bytes. This covers the measured SQLite files only. Total app storage under 200 MB is unverified.

| 27 region samples | Median ms | p95 ms | Max ms |
|---|---:|---:|---:|
| Details | 398 | 433 | 891 |
| Nearby | 831 | 1,078 | 1,083 |
| Delta | 267 | 351 | 377 |
| Category cell | 539 | 803 | 887 |
| Meetup repository | 289 | 377 | 624 |

## Recovery manifest

Private materials remain under backend/.places-data/egypt27/audit/neon-private. Both pg_dump custom archives were encrypted with Windows CurrentUser DPAPI, read back, decrypted, byte-compared, listed and streamed through pg_restore with exit-on-error. Keep the original Windows profile. Verify the encrypted hash before recovering into an isolated database. Do not overwrite main.

| Before | File | SHA-256 |
|---|---|---|
| Batch 1 | main-before-sync.dump.dpapi | 15A8FEA4D5ECD7856A0CA59D96D716A4D79E924ABF5A3069DB006405671C6E53 |
| Batch 2 | main-before-siwa.dump.dpapi | A2584FE761EA5C461D74DB4D046E6C0CA681B94C069B9057192F1CB08BDA9A2C |

For rollback, pause catalogue writers, compare the relevant restored snapshot against current IDs, revision and field history. Use the private plan, changes, new_places, checksums.csv and siwa.sql to identify affected IDs. Hold newly inserted places if rollback is required, preserving references and newer edits. Restore only unchanged batch-owned enrichment fields after comparison. Review each sync18-v1 or sync18-v2 suppression before deactivation. Never release prohibited venues. Keep source evidence and incremental change history. Verify downstream deltas after any approved compensation. No rollback performed.

Continue from main with the private screen.csv, reconsidered.csv, regional-review.csv and both batch receipts. Scripts plan.sql and sync.sql are frozen initial-state tools. Generate a new plan against the current version. Do not rerun original fixture publication or replace production with the research dump.
