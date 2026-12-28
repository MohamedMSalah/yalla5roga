import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_overlays.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_view.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';

/// Modular surface composing the Discover map view and floating control overlays.
class DiscoverMapSurface extends StatelessWidget {
  const DiscoverMapSurface({
    super.key,
    required this.catalog,
    required this.basemap,
    required this.topInset,
    required this.bottomInset,
    required this.pending,
    required this.onPoint,
    required this.onLandmark,
    required this.onInsets,
    required this.onBasemapChanged,
    required this.onCreate,
    required this.onDetails,
  });

  final DiscoverMapProvider catalog;
  final DiscoverBasemap basemap;
  final double topInset;
  final double bottomInset;
  final Place? pending;
  final void Function(LatLng point, {SuggestedPlace? existing}) onPoint;
  final void Function(DiscoveryAtlas atlas, Landmark site) onLandmark;
  final void Function(double header, double bottom) onInsets;
  final ValueChanged<DiscoverBasemap> onBasemapChanged;
  final ValueChanged<SuggestedPlace> onCreate;
  final ValueChanged<SuggestedPlace> onDetails;

  @override
  Widget build(BuildContext context) {
    final darkBasemap = switch (basemap) {
      DiscoverBasemap.automatic => null,
      DiscoverBasemap.day => false,
      DiscoverBasemap.night => true,
    };
    return DiscoverMapView(
      catalog: catalog,
      pending: pending,
      onPoint: onPoint,
      onLandmark: onLandmark,
      topInset: topInset,
      bottomInset: bottomInset,
      darkBasemap: darkBasemap,
      layoutBuilder: (map, locationsToggle) => DiscoverMapOverlays(
        map: map,
        locationsToggle: locationsToggle,
        catalog: catalog,
        basemap: basemap,
        onInsets: onInsets,
        onBasemapChanged: onBasemapChanged,
        onCreate: onCreate,
        onLandmark: onLandmark,
        onDetails: onDetails,
      ),
    );
  }
}
