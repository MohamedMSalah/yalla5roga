# Egypt catalogue review checkpoint

17 December 2026 · Isolated only · Release remains on hold

[Governorates, categories, sources and branches](results.md) · [Machine-readable audit](audit.json) · [API checks](probes.json) · [Replay tools](../../../../backend/scripts/egypt27/review/) · [Baseline and source rights](../README.md)

## Result

The new local database is `yalla_test_egypt27_review`. The source database `yalla_test_egypt27_final` remains available unchanged. This run used only existing local source archives and loopback services. No production or Cloudflare operations, external collection, device launch, Valhalla graph change, commit or deployment occurred.

| Measure | Before | After |
| --- | ---: | ---: |
| Raw observations | 625,581 | 625,581 |
| Canonical records including holds | 20,180 | 26,853 |
| Discoverable places | 19,408 | 25,769 |
| Source links | 20,198 | 26,896 |
| Brands | 98 | 98 |
| Attached branches | 792 | 933 |
| Visible branches | 782 | 920 |
| Area records | 1,423 | 1,691 |
| Governorates with visible results | 27 | 27 |

There were 6,673 new identities. The final pass withheld 312 of them, leaving 6,361 additional visible venues. Of those, 3,989 were outside Cairo, Giza and Alexandria. The Red Sea increased from 377 to 1,274, South Sinai from 250 to 784, Qena from 2 to 104, New Valley from 21 to 88 and North Sinai from 20 to 71. Fayoum gained three. All 27 improved but coverage is uneven. A point passing these tests does not establish real-time opening status, guaranteed accessibility, completeness or field-verified uniqueness.

## How the queues reconcile

The private review ledger contains 82,073 entries. Each keeps provider, source ID and occurrence. Multiple Wikidata statements for three Q IDs remained distinct. The original decisions and source files were retained. Use review27.final_review for the current disposition. Its final_state describes this review queue, distinct from source eligibility. Do not sum the geographic or identity queues into the original pending classification count.

| Input queue | Reviewed | New visible | Matched to a canonical place | Excluded | Awaiting stronger evidence |
| --- | ---: | ---: | ---: | ---: | ---: |
| Pending classification | 64,725 | 28 | 3 | 10,757 | 53,937 |
| Geographic uncertainty | 13,129 | 5,883 | 12 | 0 | 7,234 |
| Potential duplication | 4,216 | 450 | 10 | 0 | 3,756 |
| Prior branch holds | 3 | 0 | 0 | 0 | 3 |

**Classification.** Extracted previously unused structured tags, alternate labels, web hosts and brand identifiers. Most exclusions were explicit transit features, infrastructure, land-use polygons, offices and non-venue services. The 28 additions required a supported primary category, name corroboration, Egyptian address, contact and site evidence plus all geographic and identity checks. Three corroborated records became additional sources. Of the 53,937 still pending, 27,681 lack a supported category and 18,015 still have weak source confidence. Others have mixed activities, conflicting labels, unreliable status, incomplete names or weak cross-source matches. Missing names and missing categories were never filled with invented values. 725 pending observations already have historical references. They were not duplicated or reactivated.

**Geography.** For each of 139 reviewed bilingual district labels, the parent ISO code constrains matching. OSM features must also be covered by the current parent. The private geometry process intersects source polygons with current and historical governorate polygons. At least 85% of the source footprint must agree before an interior is considered. It subtracts occupied area coverage and slightly erodes the result to prevent shared-edge overlap. Points within 0.00020 degrees of a new interior edge remain on hold. Overlapping district claims and competing neighborhood claims also remain held. All new points must be strictly inside the original geometry, the accepted area and both governorate vintages. No nearest-city assignments or coordinate swaps were used.

These conservative interiors are application coverage masks, not new official boundaries. The threshold is a rehearsal choice. Both governorate vintages share OSM ancestry. Review this approach before production. The added 268 areas comprise 176 OSM and 92 geoBoundaries interiors. 34 have one containing bilingual OSM city or town. Unresolved city names remain unassigned. Two new areas have no currently visible new sites after final holds. Of the 13,129 geographic holds, 9,230 passed the spatial test. 3,335 of these still need identity or suitability evidence. The other 3,899 comprise 2,209 without an accepted area, 1,051 near edges, 523 disputed parent assignments and 116 competing OSM areas.

**Matching.** Candidate searches compare all nearby eligible observations and existing canonical pins, including suppressed pins. The initial GiST window is refined by geography distance up to 120 m. Signals include Arabic and Latin folding, original aliases, shared words, trigram similarity, contact fingerprints, source entity IDs, source brands and addresses. A rough cross-script consonant key is only a reason to defer a match. No automatic union of a connected chain, brand-only match or name-only merge was allowed. The conservative default holds close or ambiguous peers. It can also withhold separate neighboring businesses. 25 source attachments were made, including four to pre-existing places and 21 to newly consolidated pairs. No existing canonical records were merged or split. Contacts are source evidence without independent verification of ownership. Building units, transliteration ambiguities and many neighboring shops still require direct evidence. Of the 3,756 original duplicate candidates still pending, 3,719 have identity conflicts and the rest have additional review gates.

**Final safety pass.** Another check across related subcategories and newly assigned pins identified 99 potentially confusing neighbors. A further 199 had insufficient visitor-access evidence, including pools and archaeological features, and 14 lacked usable Arabic/English search labels. These 312 are retained with reversible suppressions. No suppressed result appeared in discovery. Existing IDs, coordinates, visibility, names, category, address, area and brand references passed comparison to the original snapshot. Inspect the original source row and peers before releasing any hold.

**Branches.** All 792 original links were checked across 98 brands. Of the 277 previously based on name and category, 238 also had a reviewed domain in the local source and a geographically separate same-group anchor. 25 lacked adequate evidence, and 14 had ambiguous brand IDs. Two pairs of active IDs use the labels Dunkin’ and Gold’s Gym. The reassessment flagged them without merging brands. Across all original links, 481 had direct brand evidence with separate group support, 238 had domain support and 73 require further review. Historical links are preserved. No live domain or branch-directory attestation was made. Additional links comprise 23 source-identifier matches, 75 explicit source and category matches and 43 domain-plus-anchor matches. Three attached places are held, so 138 additional links are visible. Do not treat corroboration as an independent brand certification.

## Validation and recovery

* All 27 governorates were tested against newly visible public venues through the local Express compact controller. The same place had to appear in its 500 m nearby request, a region/category-filtered map cell and a bounded Smart Meetup candidate query. The second nearby request had no changes. Personal history without credentials returned 401 and excessive nearby limits returned 400. The served application routes were checked against the Swagger specification. Nationwide searches for مطعم and coffee matched 25 and 22 governorates respectively in the returned pages with a distant viewport. Both reported limited coverage at 160 rows.
* 50 targeted backend tests and 24 Python tests passed. The database-backed regression tests used the separate API retention fixture. A repeat workflow preserved the sorted identity hash, source links, final counts and all 82,073 decisions. A fresh restore matched 26,853 canonical records, 25,769 visible records and the sorted ID hash `bb395703af3331c4eac91281c77a118f`. No Flutter files changed. Flutter, device behavior, live routing matrices and production load were outside this follow-up.
* The accepted follow-up backup is `backend/.places-data/egypt27/review/review-26853.dump`, 316,296,562 bytes. SHA-256 is `f8a64e6bcdcb09485bf62072569b12f2103c5092109f2abc0baa0e1beeb32acc`. The restore target was `yalla_test_egypt27_review_restore`. Keep the backup, private evidence and working files restricted. Do not expose contact hashes or the review schema to the API.
* To resume, start the existing isolated PostgreSQL fixture on loopback port 15469. Run `./scripts/egypt27/review/replay.ps1` from backend. Each SQL phase has a fixture check, transaction and completed-table checkpoint. The Python extractor verifies pinned archives, uses 2,048-row fetches and reuses completed per-provider files. A clean replay requires a fresh local clone named yalla_test_egypt27_review from the original yalla_test_egypt27_final template, with no users. Keep completed runs separate when changing inputs or rules.
* For local rollback, select the unchanged baseline. For recovery use an empty isolated database with pg_restore, exit-on-error, no-owner and no-privileges. Compare hashes and counts before using the copy. Never deploy these scripts or dumps into a shared database. Resolve the remaining holds with updated licensed district data, unit-level addresses, operational evidence and explicit branch IDs before any production decision. Follow the [existing release gates](../../../deployment/PLACES_API_CUTOVER.md) after separate authorization.
