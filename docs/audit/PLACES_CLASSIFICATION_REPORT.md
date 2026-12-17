# Classification and recovery

## What changed

The collection boundary now admits named OSM objects without the previous activity-key requirement. Its review-only supplement cannot masquerade as a complete import. Overture is read for all categories. The raw layer preserves source evidence and the normalized layer diagnoses fields independently of early rejection. We accept Arabic, English or original names. A coordinate and verified Egyptian coverage remain mandatory for public display. No price, rating, address, image, telephone, description, hours or translation is inferred.

The classifier reads hash-pinned Parquet, respects existing decisions and uses the source taxonomy, Arabic and English word boundaries, alternate names, brand text and within-provider brand consensus. Learned brand hints require at least three previously preliminary observations with a single category. Generic roads, residential buildings and suspicious words do not become destinations from a keyword. Exact tokens include tea rooms, juice shops, food courts and skate parks. Category IDs stay in the existing taxonomy. A tea room, juice shop or food court needs activity review before the broader café or restaurant category can be accepted. No paid model, external rating or review is used.

## November replay

| Evidence state | OSM | Overture | Score | Treatment |
| --- | ---: | ---: | ---: | --- |
| Additional exact mapping | 24 | 132 | 90 | Check policy, rights and physical identity |
| Brand and name agree without token | 0 | 0 | 80 | Review |
| Brand alone | 0 | 43 | 55 | Verify physical branch |
| Bilingual or original name clue | 40 | 236 | 45 | Verify activity |
| Conflicting proposed categories | 0 | 52 | 0 | Keep all signals |
| Source confidence hold | 0 | 976 | 0 | Seek dated corroboration |

All **1,503** observations remain pending, across 27 governorates and 235 distinct district hits. Of the 156 exact proposals, 86 were cafés, 42 restaurants, 19 fast food and nine sports centers. Of the 1,503 rows, 16 had another nearby normalized name in the comparison. These are review flags, not physical merges. The score is a deterministic priority, not a calibrated probability. The original 0.70 provider floor and primary policy restrictions still apply. Conflicts precede provider-confidence labeling. No input without a category is silently discarded from the raw layer.

The December OSM pass produced 28 exact and 96 name-only leads. Of those 96, **56** came from 14,901 newly retained observations outside the historical tag filter. Of 6,977 current preliminary OSM records, three previously filtered IDs now pass the primary normalization and 93 were absent in the earlier extract. None of these changes alone authorizes publication. The 22 visible staging additions came from the established primary eligibility path, not keyword promotion.

## Remaining limitations

Existing raw data is name-filtered in OSM. Unnamed geometries are not venues without identity evidence. Descriptions are not available consistently across provider projections and do not automatically override conflicting business activity. OSM relation geometry requires assembled polygons. The script does not geocode a missing point from a locality. Direct cross-provider contact and branch evidence is evaluated by the importer, while classifier overlap is a weaker proximity signal. The current comparison handles changed OSM with unchanged Overture. A changed Overture checksum stops that shortcut and requires a fresh audit and GIS pass. See [operations](../development/PLACES_OPERATIONS.md).
