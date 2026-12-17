# Egypt geographic review, 16 December 2026

**Historical file replay. See the later isolated import below for current results.** The local baseline remained 8,028 physical branches in 51 represented V2 areas across three governorates. The [previous live aggregate](NATIONWIDE_CATALOG.md) recorded 52 areas total. This file-only run used isolated snapshot revision 8700, with the same count as the earlier live revision 8699. No live readback was performed here.

## Where the review queue stands

All 24,535 preliminary candidates passed the WGS84 governorate replay. Of the 14,136 whose prior verified area was missing or ambiguous, **12,817 intersected exactly one independent district**, spanning 293 districts. Another 1,319 fell outside all districts. None intersected multiple districts. None acquired a V2 area through this check. The 2020 CAPMAS inventory predates the extracts. Unique coverage can still be wrong near changing borders. Do not adopt an area from a locality string, centroid or nearest polygon.

| Prior outcome | OSM | Overture | Total |
| --- | ---: | ---: | ---: |
| Existing provider | 1,858 | 5,750 | 7,608 |
| Area unresolved | 4,376 | 9,760 | 14,136 |
| Ambiguous identity | 434 | 315 | 749 |
| Duplicate | 2 | 31 | 33 |
| Relocation review | 2 | 0 | 2 |
| New lead | 219 | 1,788 | 2,007 |

OSM contributed 3,923 unique district hits and 453 misses to the unresolved queue. Overture contributed 8,894 and 866. Across all candidates 347 of 365 districts had hits. See the [complete district inventory](NATIONWIDE_DISTRICTS.csv), [area and district gaps](NATIONWIDE_COVERAGE.md) and [rejection analysis](PLACES_REJECTION_ANALYSIS.md).

The local replay generated the same 38,048 candidate pairs using an indexed 0.0007 degree prefilter across governorate lines. The shared matcher applies a 60 m cap, category, multilingual names, contact and address rules. It returned 438 ambiguous and 35 confirmed pairs touching 814 observations. Exact normalized name, coordinates and category alone yield 24,525 distinct keys. Neither measurement proves physical uniqueness. The earlier reconciliation also compared stored venues and used one-sided suppression for confirmed pairs. This review flags **both** endpoints without merging. Withhold 17 of the 12,817 unique district hits and 14 of the prior 2,007 new leads. That leaves 12,800 for polygon and alias checks and 1,993 for further identity, status and licensing work under these filters. All remain pending. The previous relocation, ambiguity and policy flags continue to apply.

## Geographic priorities

The baseline column gives branch counts before and after this file-only replay. All other columns count observations except districts. Area queue means prior unresolved. Hits and paired are subsets of that queue, and paired is a subset of hits. Districts count unique shape IDs intersected by all candidates in that governorate. District boundaries can span several V3 regions. New review excludes matched endpoints.

| Governorate | Code | Baseline | Candidates | Area queue | Hits | Paired | Districts | New review |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Cairo | EG-C | 5201 | 7245 | 858 | 520 | 0 | 49 | 1204 |
| Giza | EG-GZ | 1472 | 3576 | 1714 | 1702 | 0 | 22 | 364 |
| Qalyubia | EG-KB | 0 | 569 | 559 | 505 | 0 | 22 | 0 |
| Alexandria | EG-ALX | 1355 | 2671 | 860 | 654 | 2 | 20 | 425 |
| Red Sea | EG-BA | 0 | 1800 | 1689 | 1630 | 10 | 10 | 0 |
| South Sinai | EG-JS | 0 | 1245 | 1173 | 990 | 2 | 8 | 0 |
| Matrouh | EG-MT | 0 | 521 | 511 | 409 | 0 | 10 | 0 |
| Aswan | EG-ASN | 0 | 413 | 387 | 279 | 0 | 7 | 0 |
| Assiut | EG-AST | 0 | 321 | 311 | 307 | 0 | 16 | 0 |
| Beheira | EG-BH | 0 | 303 | 302 | 297 | 1 | 20 | 0 |
| Beni Suef | EG-BNS | 0 | 163 | 162 | 161 | 1 | 9 | 0 |
| Dakahlia | EG-DK | 0 | 810 | 800 | 768 | 0 | 29 | 0 |
| Damietta | EG-DT | 0 | 407 | 394 | 336 | 0 | 12 | 0 |
| Fayoum | EG-FYM | 0 | 224 | 222 | 211 | 0 | 8 | 0 |
| Gharbia | EG-GH | 0 | 528 | 526 | 524 | 0 | 14 | 0 |
| Ismailia | EG-IS | 0 | 288 | 288 | 284 | 0 | 8 | 0 |
| Kafr El Sheikh | EG-KFS | 0 | 261 | 261 | 214 | 0 | 16 | 0 |
| Qena | EG-KN | 0 | 126 | 124 | 120 | 0 | 12 | 0 |
| Luxor | EG-LX | 0 | 702 | 675 | 618 | 1 | 10 | 0 |
| Minya | EG-MN | 0 | 233 | 225 | 222 | 0 | 13 | 0 |
| Monufia | EG-MNF | 0 | 380 | 374 | 373 | 0 | 15 | 0 |
| Port Said | EG-PTS | 0 | 408 | 400 | 397 | 0 | 13 | 0 |
| Sohag | EG-SHG | 0 | 188 | 186 | 173 | 0 | 18 | 0 |
| Sharqia | EG-SHR | 0 | 615 | 611 | 611 | 0 | 23 | 0 |
| North Sinai | EG-SIN | 0 | 59 | 59 | 59 | 0 | 9 | 0 |
| Suez | EG-SUZ | 0 | 270 | 264 | 252 | 0 | 5 | 0 |
| New Valley | EG-WAD | 0 | 209 | 201 | 201 | 0 | 12 | 0 |

Verify Giza and Qalyubia aliases and polygon coverage first. Cairo has 338 misses and Alexandria 206. The Red Sea and South Sinai need particular coastline and resort access checks. Across unresolved observations the largest district hits include Hurghada 1 (791), Zemam Out (649), Sharm el-Sheikh (639), Muntazah (548), Safaga (384), DuqqI (365) and Al-Aguza (301). Two distinct Luxor polygons have 275 and 170. Preserve shape identifiers and review cross-layer discrepancies before choosing parents.

## Category and brand review

| Category | Baseline | OSM | Overture | Area queue | New review |
| --- | ---: | ---: | ---: | ---: | ---: |
| adventure_activities | 4 | 0 | 7 | 3 | 0 |
| amusement_parks | 21 | 25 | 66 | 56 | 10 |
| arcades | 10 | 3 | 15 | 6 | 2 |
| art_galleries | 77 | 6 | 135 | 37 | 27 |
| bakeries | 271 | 0 | 0 | 0 | 0 |
| beaches | 0 | 74 | 0 | 71 | 3 |
| billiards | 5 | 0 | 15 | 9 | 1 |
| bowling | 5 | 2 | 17 | 11 | 1 |
| cafes | 1949 | 1004 | 5307 | 3696 | 566 |
| cinemas | 76 | 53 | 127 | 73 | 23 |
| coffee_shops | 9 | 0 | 0 | 0 | 0 |
| cultural_centers | 47 | 26 | 61 | 29 | 11 |
| dessert_shops | 375 | 118 | 557 | 253 | 49 |
| escape_rooms | 12 | 1 | 20 | 5 | 4 |
| family_entertainment | 0 | 0 | 6 | 6 | 0 |
| fast_food | 691 | 581 | 1231 | 814 | 155 |
| football_fields | 3 | 68 | 12 | 56 | 19 |
| gaming_centers | 20 | 0 | 0 | 0 | 0 |
| gardens | 30 | 71 | 8 | 43 | 4 |
| historical_attractions | 197 | 773 | 1167 | 1559 | 109 |
| horse_riding | 0 | 7 | 30 | 32 | 5 |
| ice_cream | 95 | 36 | 180 | 98 | 17 |
| ice_skating | 1 | 1 | 3 | 3 | 0 |
| karting | 0 | 4 | 1 | 4 | 1 |
| kids_entertainment | 2 | 5 | 3 | 5 | 1 |
| libraries | 0 | 60 | 0 | 32 | 28 |
| markets | 20 | 0 | 0 | 0 | 0 |
| museums | 70 | 125 | 137 | 136 | 34 |
| outdoor_attractions | 6 | 69 | 0 | 63 | 0 |
| parks | 152 | 293 | 283 | 370 | 44 |
| picnic_areas | 1 | 11 | 0 | 10 | 0 |
| restaurants | 2754 | 2027 | 6133 | 4547 | 595 |
| shopping_malls | 317 | 234 | 584 | 388 | 86 |
| social_clubs | 3 | 1 | 0 | 1 | 0 |
| sports_centers | 647 | 317 | 1379 | 874 | 162 |
| swimming_pools | 24 | 157 | 70 | 181 | 11 |
| theaters | 37 | 89 | 60 | 91 | 20 |
| tourist_attractions | 93 | 614 | 0 | 516 | 3 |
| water_parks | 0 | 26 | 19 | 41 | 2 |
| zoos | 4 | 10 | 11 | 17 | 0 |

The baseline links 100 branches to 21 brands. In the candidate data, 1,646 observations provide a brand label, with 323 distinct labels. The other 22,889 have no explicit label. These are the twelve most frequent exact labels, before alias resolution. Count branches separately and check Wikidata and provider IDs before linking Arabic and English variants.

| Label | Exact baseline label | Candidate observations |
| --- | ---: | ---: |
| KFC | 5 | 167 |
| McDonald's | 6 | 121 |
| Pizza Hut | 6 | 75 |
| Costa Coffee | 33 | 74 |
| Starbucks | 6 | 59 |
| Burger King | 13 | 46 |
| Buffalo Burger | 0 | 42 |
| ماكدونالدز | 0 | 38 |
| Hardee's | 2 | 34 |
| Dunkin' | 4 | 30 |
| دجاج كنتاكي | 0 | 27 |
| ستاربكس | 0 | 23 |

## Reproduce locally

From `backend` with Node 24, installed backend dependencies and the Python environment from `scripts/places-requirements.txt`, choose a fresh output directory. Use the verified inputs from the [nationwide operations guide](../development/NATIONWIDE_OPERATIONS.md). Do not use an incomplete output directory as evidence.

```sh
pnpm places:gis .places-data/audit-eg-XkBziG .places-data/osm-v3-ba2599db0964.manifest.json .places-data/overture-v3-ba2599db0964.manifest.json --cache .places-data/nationwide-1216 --baseline .places-data/nationwide-1216/export/places-sUj6fE/manifest.json --output .places-data/gis-1216-final
python -m unittest discover -s tests -p "test_places_gis.py"
```

The direct Python entry point took 58.369 s on this host through the analysis step. Input verification, district checks and pairs took 18.206 s, OSM 14.475 s and Overture 24.565 s. Final output hashing is extra. DuckDB used two threads with a 640 MB engine limit. No peak process memory measurement was taken. Raw and diagnostic records stream by provider. Candidates, points, pair flags and spatial indexes reside in memory.

| Source | Raw Parquet bytes | Normalized Parquet bytes |
| --- | ---: | ---: |
| OSM | 15,817,352 | 13,424,935 |
| Overture | 45,049,216 | 25,821,638 |

Require `complete.json` and validate its checksums. Join raw and normalized tables by source, SHA-256 and one-based line. Raw payloads retain upstream licenses and references. Normalized categories are diagnostics, including for rejected rows. Only non-null decisions identify candidates. `leads.ndjson` includes original candidate, source and boundary hashes, previous decision, district and pair flags. Its SHA-256 was `c3355c7116d7c63d56c201e02f8a0f76cd7563a21666f37dce0f8f1c60d5828e` on both passes. Pair files reference zero-based candidate positions. The `counts-*.parquet` files break down all candidate outcomes by source, governorate, district, category and brand. `baseline.json` contains separate area, category, governorate and brand counts.

Keep the evidence private and source-separated. Retain © OpenStreetMap contributors, ODbL 1.0, Overture Maps Foundation and individual contributor terms, and geoBoundaries EGY-ADM2-37247803 from OCHA ROMENA/HDX and CAPMAS under CC BY 3.0 IGO. Follow the [rights review](NATIONWIDE_CATALOG.md) before any use beyond local evaluation. No fresh provider or closure checks are implied.

## December staging result

The main December extract and unchanged Overture output contain 610,519 observations, with 24,621 preliminary. The additional 14,901 unnamed-category OSM observations stayed outside this main funnel. PostGIS used the branch writer's strict nested-area checks and withheld both unmatched sides of a duplicate. Of 24,621, the exclusive results were 7,617 known identities, 14,193 missing or ambiguous verified areas, 747 identity ambiguities, 68 confirmed-match flags, two relocations and **1,994 unmatched leads** (1,203 Cairo, 366 Giza and 425 Alexandria). Flags count observations. A match does not authorize merging two existing UUIDs.

The isolated database retained 8,028 existing IDs, held 376 for policy review and tested a selected cohort of 112 named observations. This selection favored clear food, café and museum evidence, not a random or representative sample. The importer held 87 nearby observations before insertion. Of 25 inserted records, subsequent checks withheld two address conflicts and one possible duplicate. Two separate dry runs would have admitted 27, showing why each source must see the preceding committed batch. Replays added zero. There are **8,053 stored, 379 held, 7,674 visible** in the pilot. Only staging changed. The 22 additions are provisional, not a certification of real-world uniqueness or open status. The other 1,882 unmatched leads remain unselected.

| Governorate | Original | After holds | New visible | Final visible |
| --- | ---: | ---: | ---: | ---: |
| Cairo | 5,201 | 4,941 | 17 | 4,958 |
| Giza | 1,472 | 1,403 | 2 | 1,405 |
| Alexandria | 1,355 | 1,308 | 3 | 1,311 |
| Other 24 combined | 0 | 0 | 0 | 0 |

By category the additions were nine cafés, six fast-food branches, four museums, two restaurants and one ice cream venue. Nine new links comprise four Starbucks and one each for McDonald's, Cook Door, Dunkin', Cold Stone Creamery and Cinnabon. Thirteen additions had no brand link. Fifty-one distinct area labels, 22 brand names and 103 brand-linked rows are visible. Area increases were four New Cairo, three Misr al-Gadida, three Nasr City, two Misr Al-Qadima, two Zamalik and one each in Sheikh Zayed, Al Zahir, Sidi Gabir, 6th of October, Muharam Bik, Al Khalifa, Al Raml and Abdin. Keep the source spelling separate from canonical IDs. The exact per-area, per-brand, per-category and per-governorate histograms are in ignored national-pilot/coverage.json. See the earlier district table for the independent district evidence.

The pilot represents 2.56% of 300,000 with a gap of 292,326. The historical [CAPMAS economic census](https://censusinfo.capmas.gov.eg/metadata-ar-v4.2/index.php/catalog/1592/download/5222) reported 182,455 accommodation and food-service establishments nationally in 2017/18. The pilot has 5,832 across restaurants, cafés, fast food, desserts and ice cream. The sector includes accommodations and other ineligible activities, has a different vintage, and covers a different geographic scope. No coverage percentage or district quota can be inferred. Comparable current eligible establishment counts by district were not established. Prioritize verified areas in Qalyubia, Red Sea and other large queues before adding branch observations there.

## December coordinate cross-check

The two source releases pinned different governorate boundary hashes. One of 27 polygons, South Sinai, differed geometrically. The coverage rerun required exactly the same unique governorate assignment from **both** files and the audit for each of 24,621 candidate points. All passed. This says nothing about points excluded before either provider export. The independent district layer gave 12,874 single hits across 293 districts and 1,319 gaps among the current 14,193 V2 area holds. There were no multiple matches in the held set. Differences from November include newly observed points and changes to the branch writer checks. No assignment was inferred from proximity.

The December replay inspected 38,203 nearby pairs, flagging 437 ambiguous pairs and 37 confirmed pairs across 816 distinct observations. A pair count differs from the 68 observations classified as confirmed matches in the exclusive queue. Existing provider matches can take priority over a pair flag. The two sources yielded 210 OSM and 1,784 Overture unmatched leads before selection. The tables below use the pre-selection state for leads and the post-hold state for visible records.

| Region | Preliminary | Distinct ADM2 hits | V2 area holds | Single ADM2 in holds | Confirmed flags | Unmatched leads |
| --- | --- | --- | --- | --- | --- | --- |
| EG-ALX | 2,671 | 20 | 858 | 652 | 5 | 425 |
| EG-ASN | 420 | 7 | 394 | 286 | 0 | 0 |
| EG-AST | 323 | 16 | 313 | 309 | 0 | 0 |
| EG-BA | 1,818 | 10 | 1,697 | 1,638 | 24 | 0 |
| EG-BH | 303 | 20 | 301 | 296 | 2 | 0 |
| EG-BNS | 163 | 9 | 161 | 160 | 2 | 0 |
| EG-C | 7,253 | 49 | 856 | 519 | 19 | 1,203 |
| EG-DK | 813 | 29 | 803 | 771 | 0 | 0 |
| EG-DT | 407 | 12 | 394 | 336 | 0 | 0 |
| EG-FYM | 224 | 8 | 222 | 211 | 0 | 0 |
| EG-GH | 529 | 14 | 527 | 525 | 0 | 0 |
| EG-GZ | 3,582 | 22 | 1,718 | 1,706 | 10 | 366 |
| EG-IS | 288 | 8 | 288 | 284 | 0 | 0 |
| EG-JS | 1,249 | 8 | 1,175 | 991 | 4 | 0 |
| EG-KB | 570 | 22 | 560 | 506 | 0 | 0 |
| EG-KFS | 262 | 16 | 262 | 215 | 0 | 0 |
| EG-KN | 126 | 12 | 124 | 120 | 0 | 0 |
| EG-LX | 727 | 10 | 699 | 642 | 2 | 0 |
| EG-MN | 234 | 13 | 226 | 223 | 0 | 0 |
| EG-MNF | 380 | 15 | 374 | 373 | 0 | 0 |
| EG-MT | 521 | 10 | 511 | 409 | 0 | 0 |
| EG-PTS | 408 | 13 | 400 | 397 | 0 | 0 |
| EG-SHG | 191 | 18 | 189 | 176 | 0 | 0 |
| EG-SHR | 620 | 23 | 616 | 616 | 0 | 0 |
| EG-SIN | 60 | 9 | 60 | 60 | 0 | 0 |
| EG-SUZ | 270 | 5 | 264 | 252 | 0 | 0 |
| EG-WAD | 209 | 12 | 201 | 201 | 0 | 0 |
| Total | 24,621 | 347 | 14,193 | 12,874 | 68 | 1,994 |

| Source | Reconciliation | Rows | With district | Distinct districts |
| --- | --- | --- | --- | --- |
| osm | ambiguous_match | 433 | 406 | 86 |
| osm | confirmed_match | 25 | 25 | 13 |
| osm | existing_source | 1,867 | 1,867 | 52 |
| osm | new_candidate | 210 | 210 | 39 |
| osm | relocation | 2 | 2 | 2 |
| osm | unverified_or_ambiguous_area | 4,440 | 3,986 | 235 |
| overture | ambiguous_match | 314 | 301 | 76 |
| overture | confirmed_match | 43 | 43 | 18 |
| overture | existing_source | 5,750 | 5,750 | 54 |
| overture | new_candidate | 1,784 | 1,784 | 53 |
| overture | unverified_or_ambiguous_area | 9,753 | 8,888 | 284 |

Source files for these aggregates are national-pilot/dec-geo-verified/counts-*.parquet and coverage.json in the same directory. Regenerate with the [runbook](../development/PLACES_OPERATIONS.md). For the 365 named districts, join adm2_id to shape IDs in the pinned boundary layer, retaining the zero rows by left join. Never sum distinct districts across governorates.

## Visible pilot breakdown at revision 9690

The following counts use the validated public projection in the local pilot. The source is national-pilot/coverage.json. The local database has 23 distinct visible brand IDs with 22 display labels. This grouping does not collapse business identities.

### Areas

| Label | Visible | Label | Visible |
| --- | --- | --- | --- |
| New Cairo | 1,161 | Al Darb al-Ahmar | 57 |
| Nasr City | 839 | Gamaliyya | 57 |
| 6th of October | 487 | Bulaq Al-DakrUr | 45 |
| Sheikh Zayed | 398 | Kardasa | 43 |
| Misr al-Gadida | 389 | Muharam Bik | 41 |
| Nuzha | 386 | Kesm than Al Raml | 40 |
| Sidi Gabir | 360 | Hadaiq Al-Qubba | 40 |
| Maadi | 347 | 15 Mayu | 38 |
| Zamalik | 290 | Al Manshiyya | 35 |
| Basatin | 259 | Rud Al-Farag | 32 |
| Al Attarin | 243 | Al Wayli | 29 |
| Al-Ahram | 241 | Badr | 27 |
| Al Raml | 195 | Tura | 24 |
| Umraniyya | 186 | Al Zahir | 21 |
| Bab Sharqi | 176 | Karmuz | 21 |
| Al Khalifa | 168 | Mina Al-Basal | 18 |
| Abdin | 152 | Bab Al-Shariyya | 15 |
| Qasr Al-Nile | 133 | Bulaq | 14 |
| Misr Al-Qadima | 108 | Shubra | 13 |
| Al Dikhila | 102 | Minshat Nasir | 9 |
| Sayyida Zainab | 76 | Muski | 9 |
| Al Zaytun | 72 | A L Labban | 7 |
| Al Gumruk | 70 | Al Sharabiyya | 5 |
| Madinat Nasr-2 | 68 | Hwamdeia | 5 |
| Al Azbakiyya | 62 | Port Alexandria Police Department | 3 |
| Ain Shams | 58 |  |  |

### Brand labels

| Label | Visible | Label | Visible |
| --- | --- | --- | --- |
| No linked brand | 7,571 | Cook Door | 2 |
| Costa Coffee | 33 | Caribou Coffee | 2 |
| Burger King | 13 | Papa John's | 2 |
| Starbucks | 10 | Auntie Anne's | 1 |
| McDonald's | 7 | Cold Stone Creamery | 1 |
| Pizza Hut | 6 | Ruby Tuesday | 1 |
| Dunkin' | 5 | Subway | 1 |
| KFC | 5 | The Coffee Bean & Tea Leaf | 1 |
| Chili's | 3 | Gold's Gym | 1 |
| Coffeeshop Company | 3 | Second Cup | 1 |
| Hardee's | 2 | Cinnabon | 1 |
| Krispy Kreme | 2 |  |  |

### Categories

| Label | Visible | Label | Visible |
| --- | --- | --- | --- |
| restaurants | 2,720 | gardens | 30 |
| cafes | 1,948 | swimming_pools | 24 |
| fast_food | 697 | amusement_parks | 21 |
| sports_centers | 647 | escape_rooms | 12 |
| dessert_shops | 371 | arcades | 10 |
| shopping_malls | 316 | outdoor_attractions | 6 |
| historical_attractions | 196 | bowling | 5 |
| parks | 152 | billiards | 5 |
| ice_cream | 96 | zoos | 4 |
| tourist_attractions | 93 | adventure_activities | 4 |
| art_galleries | 77 | football_fields | 3 |
| cinemas | 76 | kids_entertainment | 2 |
| museums | 73 | ice_skating | 1 |
| cultural_centers | 47 | picnic_areas | 1 |
| theaters | 37 |  |  |
