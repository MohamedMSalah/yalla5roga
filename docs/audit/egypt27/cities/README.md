# Cairo, Giza and Alexandria catalogue checkpoint

18 December 2026 · Isolated PostGIS · **Below target. Hold production release.**

[Catalogue totals](catalogue.json) · [All 417 areas](areas.json) · [Source types](subcategories.json) · [Source registry](sources.json) · [Validation](verification.json) · [Measurements](measurements.json) · [Preceding checkpoint](../metro/README.md) · [Implementation](../../../../backend/scripts/egypt27/cities/)

## Result and what can be counted

The locally restored original had 26,853 canonical IDs, 25,769 discoverable places, 1,691 areas, 98 brands and 933 links. After the preceding metro pass and this pass, there are **27,034 canonical IDs** (+181, 0.67%), **25,978 discoverable** (+209), 1,691 areas, 100 brands, 1,034 branch links including 1,021 visible, and 27,181 source links. No pre-existing canonical ID was deleted. The cities pass started with 26,861 IDs and 25,813 visible. It added 173 IDs, restored two hidden records and suppressed ten existing records. The rest of Egypt retained the metro checkpoint's IDs, locations, visibility and assignments.

| Governorate | Original visible | Metro visible | Added IDs | Current canonical | Discoverable | 70% threshold | Full goal | Discoverable / goal | Minimum gap |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Cairo | 8,761 | 8,789 | 102 | 9,407 | 8,888 | 28,000 | 40,000 | 22.22% | 19,112 |
| Giza | 3,649 | 3,662 | 47 | 3,878 | 3,705 | 17,500 | 25,000 | 14.82% | 13,795 |
| Alexandria | 3,016 | 3,020 | 24 | 3,164 | 3,043 | 14,000 | 20,000 | 15.22% | 10,957 |
| Combined | 15,426 | 15,471 | 173 | 16,449 | 15,636 | 59,500 | 85,000 | 18.40% | 43,864 |

The rates are **upper bounds** calculated from distinct, eligible, published, geographically assigned IDs passing the existing discovery view. The view accepts unknown operating status. Of the 15,636, 15,338 fall inside both administrative layers. Just 2 Cairo, 4 Giza and 0 Alexandria records explicitly say open. None of those six also have a last-verification timestamp. There is no defensible independently verified open-venue completion percentage. Unknown does not establish closure. No unlinked candidates, brand entities or additional source matches were counted as destinations. The figures do not establish an exhaustive maximum.

## Geographic coverage

All visible points in scope passed the assigned area and governorate checks. Every new point required agreement with the comparison layer as well. Of the older assignments, 296 in Cairo and two in Alexandria lack that second confirmation. Preserve the original assignments for now and audit the boundary vintage and enclaves before release. Cairo and Giza are separate polygons. New Cairo, Sheikh Zayed and 6th of October were checked separately. The similarly named 6th October City in Alexandria has no visible places.

The matrix covers the 83 Cairo, 235 Giza and 99 Alexandria areas in the database. Respectively 21, 125 and 55 are empty. A further 107 have one to four venues. These are gaps in observed coverage. They do not prove an area lacks destinations. Of the mapped units, 341 are neighborhoods, 64 districts, nine settlements and three localities. Only 63 have a separate supported city link. Missing city and district parents remain unknown. There are 11,792 observations without a unique area match. Area observation counts are based on containment, and exclude these ambiguous assignments. Other administrative coverage may be missing from the local hierarchy.

## Source investigation and rights

Public product pages gave the following layer counts. They were used to verify the published arithmetic only. No commercial file was purchased or imported.

| Source page | Foursquare | OSM points | OSM polygons | Overture | Wikidata | Sum |
|---|---:|---:|---:|---:|---:|---:|
| [Cairo](https://data.nextgis.com/en/region/EG-C/poi/) | 53,774 | 6,641 | 7,706 | 98,943 | 7,304 | 174,368 |
| [Giza](https://data.nextgis.com/en/region/EG-GZ/poi/) | 22,458 | 3,649 | 2,759 | 41,579 | 6,789 | 77,234 |
| [Alexandria](https://data.nextgis.com/en/region/EG-ALX/poi/) | 13,839 | 4,250 | 2,346 | 32,421 | 5,390 | 58,246 |

The **309,848** sum includes different dates and definitions, including September Overture and June Foursquare and Wikidata. It cannot be treated as a pool of unique new destinations. The direct December extracts have different boundaries, selection rules and release dates.

| Newly processed source | Cairo | Giza | Alexandria | In scope | Visible IDs represented | Added IDs |
|---|---:|---:|---:|---:|---:|---:|
| Overture 2026-12-16.0 | 110,211 | 45,489 | 35,942 | 191,642 | 11,950 | 120 |
| Geofabrik OSM 16 December | 50,459 | 48,253 | 19,716 | 118,428 | 2,423 | 0 |
| All The Places 5 December | 161 | 81 | 41 | 283 | 129 | 53 |

Do not sum the represented IDs across providers. Of the Overture records, 19,587 source IDs were absent from the previous national input. 6,688 OSM IDs were absent. The new OSM IDs included geographic labels, infrastructure and non-outing businesses. OSM contributed ten corroborating branch observations. The latest GeoNames Egypt download was byte-identical and was skipped. See the [metro notes](../metro/README.md) for the earlier Wikidata and brand reference runs.

* [Overture terms and attribution](https://docs.overturemaps.org/attribution/#places) were checked by source component. 185,109 rows carried CDLA-Permissive 2.0 alone, 5,645 included Apache 2.0 and 888 included CC0. Preserve [license and provider notices](../../../../backend/licenses/). Provider confidence alone never certifies continuing operation.
* [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright), ODbL 1.0, via [Geofabrik](https://download.geofabrik.de/africa/egypt.html). Keep attribution and derivative database obligations in the release review. The publisher MD5 matched the reconstructed 179,530,241-byte file. Two timed-out range requests retried. The redundant rolling URL retry was stopped after verifying the pinned file.
* [All The Places data](https://github.com/alltheplaces/alltheplaces#license) are offered under CC0. Verified ZIP headers, lengths and CRC for [17 selected members](atp-members.json). Of 341 coarse points, 58 fell outside scope. No spiders ran. Source terms do not confer trademark, logo or image rights. One Overture corroboration is derived from All The Places and counts only once.
* [Foursquare OS Places](https://docs.foursquare.com/data-products/docs/access-fsq-os-places) now requires portal access and an Iceberg token. No account was created. Foursquare components in Overture are accounted for above. [GeoNames](https://www.geonames.org/export/) is primarily a geographic reference. HOT and HDX searches did not establish a distinct, current Egyptian outing directory with reusable venue records. OSM-derived copies do not add independent evidence.
* [CAPMAS census materials](https://www.censusinfo.capmas.gov.eg/en/index.php/catalog/821/related-materials) support gap investigation, not venue identity. The [Ministry](https://egymonuments.gov.eg/en/museums/alexandria-national-museum), governorate portals, [fine arts directory](https://www.fineart.gov.eg/eng/About/halls.htm), [Cairo Festival City](https://www.cairofestivalcity.com/retail/), cinema, sports and business directories did not establish reusable bulk rights in this review. No restricted copying or commercial acquisition. The [Mena House redesign](https://www.rtj2.com/news-release/rtj-ii-selected-reimagine-historic-mena-house-golf-course-egypt) is a reason to recheck access before accepting a golf site. Open coverage remains incomplete.

## Evidence and decisions

The private cities schema stores 310,353 release decisions. Counts are 14,414 eligible provider observations, 96 duplicate observations, 185,494 irrelevant, 1,070 prohibited, six permanently closed, seven temporarily closed, 17,753 requiring verification and 91,513 with insufficient evidence. No closure or prohibition decision in these observations links to a visible place. A second review of non-outing types moved 59,400 observations from insufficient evidence into irrelevant. The separate previous national queue has 63,690 unresolved rows after matching the new outcomes. The queues overlap. A single unique candidate count for unlinked identities cannot be justified.

The primary screen checks region, closure, category conflicts, access, mixed activity, address, contact presence, source confidence and normalized names. It compares aliases, Arabic normalization, phonetic keys, spelling, source IDs, brand IDs, nearby records and address conflicts. Only 115 of the initial 711 Overture candidates survived, including eight previous review records. A further five libraries were verified individually using [Heliopolis Association](https://misralgadeda.org/), [Misr Public Library](https://mpl.org.eg/contact-us/), [Bibliotheca Alexandrina](https://www.bibalex.org/en/center/details/childrenslibrary), and [documented cultural activity](https://www.youm7.com/story/2018/9/8/3940926) alongside more recent event references and the December source. No claim about current hours. The Misr Public Library Dokki observations disagree on area near a boundary. The Cairo theatre and library remain separate. The Children's Library has a distinct ID linked to its host.

Of the 283 target locator records, 53 produced new physical IDs and 76 matched existing records. Four matches added brand links. 154 remain unresolved. Ten OSM and eight Overture source links corroborated units, with independent-provider support for 13 distinct IDs after excluding one shared lineage. [Simonds](https://order.simondsbakery.com/en/branches) confirmed three existing physical units. Two recovered their visibility. Sheikh Zayed has competing markers and stays pending. [Starbucks Dokki](https://locations.starbucks.eg/cairo/chill-out-dokki-gas-station) was also checked. Prior background checks do not establish every one of the 1,034 national branch links. Owner verification remains distinct. No parent companies or logos were inferred.

Eight conflicting business types were reversibly suppressed, including a bar, shisha-related businesses and conflicting mall classifications. Two Mall of Arabia duplicates were suppressed in favor of the existing OSM-backed venue. The originals and references remain intact. There are 42 Mall of Arabia and 14 Cairo Festival City Mall address-and-distance tenant associations. Two Four Winters claims 573 m apart remain separate for investigation. Membership is stored in the private research schema. Public APIs do not expose these relationships or the review tables.

Confidence is categorical. Per-source rows retain provider confidence when supplied. The profile ledger separately records original or corroborated identity, one or two boundary layers, brand evidence, operational status and label provenance. The observation ledger stores category decisions, holds and release evidence. Missing details remain unknown. No religion, prices, hours, accessibility or amenities were inferred. The 15,636 bilingual draft pairs are conservative category and location summaries. They are not editorially reviewed translations. Only 183 public records have descriptions. The compact payload omits this copy. Category labels come from existing bilingual IDs. Source subtypes may overlap and must not be added as separate destinations.

[Performance, limitations and restart instructions](RUNBOOK.md)
