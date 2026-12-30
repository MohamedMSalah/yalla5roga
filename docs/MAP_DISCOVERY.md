# Egyptian map references

The shared MapLibre view keeps the existing style, resource cache, camera, selection, place clusters, personal markers and route owners. The atlas adds two GeoJSON sources after the primary layers are ready. MapLibre handles tile clipping, collision placement and continuous scale interpolation. No Flutter widget tree is built per frame for the atlas. The PNGs and all atlas rows are loaded once per process. Each native style needs its own sprite registration and sources.

```mermaid
flowchart LR
  A[Bundled atlas] --> B[DiscoveryAtlas]
  C[Optional cached additions] --> B
  B --> D[LandmarkLayer]
  D --> E[Native symbols and labels]
  B --> F[Discover and location search]
  E --> G[Map hit test]
  F --> H[Screen callbacks]
  G --> H
  H --> I[Existing catalog scope and camera]
  H --> J[Existing venue or location flow]
```

## Data ownership

The 24 December 2026 migration snapshot supplied the verified Egyptian hierarchy, coordinates and public venue IDs. The export reads only public geography and place fields. Region tuples contain ID, English, Arabic, parent ID, area type, west/south/east/north envelope, aliases and a longitude/latitude label point. The point is the midpoint of an interior scan-line interval from the PostGIS multipolygon. The camera fits the envelope. Membership uses the catalog's canonical area or governorate ID. Settlement, locality, district and neighborhood are area types. There is no extra city table.

Landmark tuples contain optional place ID, English, Arabic, parent region ID, illustration key, latitude, longitude, pipe-separated search terms and an optional source URL. A null ID denotes a cartographic reference. These entries have external coordinate provenance in [the atlas](../flutter/assets/map/landmarks/atlas.json) and can be used as named custom locations. Sites on the Dahshur plateau use separate Red and Bent Pyramid points. The Giza group is represented at Khufu. Philae uses Agilkia Island. Site coordinates are orientation points and may differ from public entrances.

Refresh from a reviewed public catalog export before release. Recheck publication, eligibility, geographic membership, aliases, duplicates, coverage and any moved or retired venues. Do not publish backups, private records or raw source dumps. The snapshot does not track server changes automatically.

## Optional additional landmarks

The default build makes no manifest requests. To use an existing same-origin public static media host, set the Flutter define `MAP_LANDMARK_MANIFEST_PATH` to an HTTPS path on the configured API origin. No endpoint is installed by this change. Serve a JSON list of eight-field landmark tuples with canonical UUIDs and reviewed geographic parent IDs. Reuse a shipped illustration key. Unknown keys use the museum silhouette. Keep the response below 64 KiB and at most 128 entries. Use unique IDs and validate eligibility at publication. The client validates structure, country ranges and parent envelopes. Envelope checks do not establish venue eligibility.

The client stores a valid response by origin and path. It refreshes in the background after 24 hours and uses changes on the next cold start. The bundled snapshot is authoritative for existing IDs. Disable the feed by leaving the path empty. To retire supplemental records serve an empty list and allow refresh and restart.

## Single-source configurable map widget

> **Mandatory rule:** Any new feature requiring a map **MUST** use the centralized `AppMap` widget. Creating independent map implementations outside the shared map module is prohibited unless explicitly approved by the project architecture.

All screens render maps through [`AppMap`](../flutter/lib/core/widgets/app_map.dart) paired with [`MapConfig`](../flutter/lib/core/maps/map_config.dart), [`MapLayout`](../flutter/lib/core/maps/map_layout.dart), and [`MapFeatures` / `YallaMapFeatures`](../flutter/lib/core/maps/yalla_map_features.dart). See [AGENTS.md](../AGENTS.md) for the full configuration, layout, capability-extension, and lifecycle guide:

- `MapConfig.discover(...)`: places, standard clustering (`clusterRadius: 48`, `clusterMaxZoom: 13`), landmarks, regions, personal locations, account toggle, user GPS dot, custom controls. Search uses the main bottom `DiscoverPlaceCarousel` cards exclusively (no top `AtlasSuggestions` strip), and tapping any bottom card focuses and highlights that place on the map while keeping search results open.
- `MapConfig.outingPicker(...)`: places, standard clustering, landmarks, personal locations, optional selection checks.
- `MapConfig.smartMeetup(...)`: places, optional clustering/overlap, landmarks, participant pins, reachability overlay (with real Valhalla `/expansion` + `/route` road-network branching animation rendered via `RoadNetworkBranchEngine` and glow/core `ReachabilityMapLayer` lines for secondary, primary, shared, and leading segments — zero fabricated straight lines), recent highlight. The Smart Meet screen omits the participants app bar button and top readiness chip while retaining origin map markers.
- `MapConfig.placeDetails(...)`: non-interactive embedded single-place preview inside scroll views (`MapLayout.fullWidth`).
- `MapConfig.homePreview(...)`: minimal fixed or expandable preview (`MapLayout.fullWidth` / `MapLayout.expandable`).
- `MapConfig.locationPicker(...)`: coordinate picking without catalog venue layers.

`YallaMapView` still accepts legacy parameters when `features` is omitted so existing widget tests keep working unchanged. Atlas installation runs serialized inside the map work queue rather than concurrently with marker/filter writes, and `atlas-names` / `atlas-regions-*` are anchored below `yalla-pins` when place layers are enabled. Selected places are always written to `yalla-selected` so tapping a card highlights its pin immediately, even if it sits in the 20% off-screen buffer.

## Interaction and regression checks

Discover uses standard venue pin sizing and clustering (`clusterRadius: 48`, `clusterMaxZoom: 13`), matching the Outing map configuration on native devices. On Android the native renderer sizes raw bitmap images in physical pixels. Apply the device pixel ratio to illustrated landmarks, cluster teardrop sprites (with centered white counts and dark purple halo), and the 48 logical pixel fallback hit box. Keep native text sizes in logical units. Discover restores only camera/bounds on launch (never stale persisted filters or region locks), seeds initial viewport bounds immediately before local catalog sync finishes, clears stale `ratingRankingAvailable` notices when rating criteria are cleared, auto-clears casual region filters when manually panning outside the region or recentering to GPS, frames the camera onto off-viewport text-search matches, and pins active filter chips immediately after `All`. Discover card publishing and `_NearbyCatalog` center-prioritize in-viewport places ahead of 20%-buffer rows before applying page caps. The standard vector style gives secondary cultural POIs text labels without adding repeated generic symbols.

Ordinary places retain category icons alongside the illustrated landmarks. Other modes retain the 48 pixel radius through zoom 13 or their existing unclustered mode.

Discover, both Create Outing map pickers and the Smart Meetup canvases dispatch illustrated site taps through `openLandmarkDetails`. A canonical ID resolves via `revealPlace` (preserving the `revealBranch` alias) to focus the carousel card or open the existing place details route directly, guarded against stale/disposed requests. Only a matching initial record is accepted. In an outing picker, the primary action returns the loaded venue to the current picker. Back navigation leaves the selection alone. Reference-only sites show their own local description, illustration, and `LandmarkAction.createOuting` ("Create Outing Here"), handing off `landmarkPoint(...)` coordinates into `CreateOutingLocationStep` using existing selection limits. Nearby catalog places stay on the map and never populate the landmark sheet.

The personal location source uses bottom-anchored pins. The tip marks the saved coordinate. Home, work and custom glyphs are drawn once per icon, participant color and default flag for a style. The default has a lavender rim. A missing sprite uses the bundled private pin. Personal locations remain outside venue clustering. Smart Meetup continues to own participant visibility and origin colors. Live GPS and its accuracy radius remain separate.

Discover supports regional fit, existing filters, venue actions and an explicit clear-filter control. Search works in both scripts. The two saved-location editors frame a region without saving it. A reference can be chosen as a point through the sheet. Outing selection delegates to the existing candidate flow. Existing Smart Meetup participants, route lines, recommendations, personal locations and selected pins remain owned by their original layers. The standalone Directions action uses the app launcher. Valhalla previews retain their existing outing or recommendation scope.

The atlas parsing isolate projects each site into Web Mercator and scores nine native symbol anchors at integer zooms 4 through 14. Three deterministic passes minimize the intersecting area and favor centered artwork. The geographic point remains inside the sprite bounds, including for edge and corner anchors. The shared layout is computed after merging cached additions. Each language reuses its own GeoJSON on style reloads. Image registration runs in batches of six with style lifetime checks.

At dense country scales the same few pixels can represent many sites. A tap with several matching features offers a list. The solver assumes a north-up, unpitched camera. Rotation, tilt, tile edges and fractional zoom may still cause overlap. Native symbol anchors change in steps while size interpolates continuously.

Governorate labels hand off to settlements at zoom 8. Default-style exclusions use the displayed localized name, lowercased aliases and active zoom ranges. A native town may correspond to a canonical district. The comparison is name based, so other same-named places may be suppressed and unknown spellings may still repeat. Text uses native collision placement, which cannot reserve space for every line or independently styled layer. Hosted style overrides do not receive the default tile-name filters.

Before release, test real MapLibre Native style reloads, hit targets, offline glyphs, RTL text, pan and pinch performance, routing, location defaults and outing creation on authorized devices. Compare frame timelines and memory on the same build mode and device. The host renderer is useful for visual review only. There is no backend deployment, schema change, migration or paid dependency associated with the default atlas.

## Integrated inventory

The previous release bundled two generic landmark icons. The new atlas adds 42 illustrations for 55 sites, including Cairo, Giza, Alexandria and Upper Egypt. Of these, 40 link to public venues and 15 are reference points. Region labels cover 27 governorates and 761 areas. Icons allow overlap and stay enabled at low zoom. Nominal sizes at zoom 3, 6, 9, 12, 16 and 20 are 16, 18, 23, 29, 37 and 40 respectively, with separate dense-site scaling. Names start at 10.5. Governorate, settlement, district, locality and neighborhood label ranges are 4–8, 8–14, 9–16, 10–17 and 12–19 respectively, with exclusive upper limits. See [integration evidence](releases/maps-settings/REPORT.md).
