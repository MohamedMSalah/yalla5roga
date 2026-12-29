import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/landmark_details.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';

class OutingLocationMap extends StatelessWidget {
  const OutingLocationMap({
    super.key,
    required this.mapController,
    required this.center,
    required this.selectionBottom,
    required this.searching,
    required this.catalog,
    required this.showPersonalLocations,
    required this.onPin,
    required this.onIdle,
    required this.onChoose,
  });

  final YallaMapController mapController;
  final LatLng center;
  final double selectionBottom;
  final bool searching;
  final PlaceCatalogProvider? catalog;
  final bool showPersonalLocations;
  final ValueChanged<LatLng> onPin;
  final ValueChanged<LatLng> onIdle;
  final ValueChanged<Place> onChoose;

  @override
  Widget build(BuildContext context) => Consumer<PickLocationProvider>(
    builder: (_, state, _) => AppMap(
      controller: mapController,
      config: MapConfig.outingPicker(
        accountPersonalLocations: showPersonalLocations,
        personalLocationsToggle: showPersonalLocations && !searching,
        initialCenter: center,
        initialZoom: center == cairoMapCenter ? 12 : 15,
      ),
      onPersonalCatalogPlaceSelected: onChoose,
      personalTogglePadding: const EdgeInsetsDirectional.only(
        top: 8,
        start: 12,
      ),
      selectionBottom: selectionBottom,
      onTap: onPin,
      onLandmark: (atlas, site) => openLandmarkDetails(
        context,
        atlas,
        site,
        onDestination: onChoose,
        onPoint: onPin,
        initialPlace: catalog?.places
            .where((p) => p.id == site.placeId)
            .firstOrNull,
      ),
      onUserMove: () {
        catalog?.cameraMoving();
        state.startMoving();
      },
      onUserIdle: onIdle,
      onBoundsChanged: catalog?.setBounds,
      categories: catalog?.categories ?? const [],
      places:
          catalog?.places
              .where((p) => !p.id.startsWith('private:'))
              .map((p) => p.toOutingPlace())
              .toList() ??
          state.catalog,
      privatePlaces:
          catalog?.places
              .where((p) => p.id.startsWith('private:'))
              .map((p) => p.toOutingPlace())
              .toList() ??
          const [],
      selection: YallaMapPlaceSelection(
        mode: state.multiple
            ? YallaMapSelectionMode.multiple
            : YallaMapSelectionMode.single,
        focusedId: state.candidate?.id,
        selected: state.selected,
      ),
      onPlaceTap: onChoose,
    ),
  );
}
