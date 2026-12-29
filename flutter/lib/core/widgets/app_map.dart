import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/personal_route_map_layer.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_features.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/places/catalog_definition.dart';
import 'package:yalla_5roga/core/places/place.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/personal_locations_map.dart';

export 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart'
    show cairoMapCenter;
export 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
export 'package:yalla_5roga/core/maps/yalla_map_features.dart';
export 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
export 'package:yalla_5roga/core/widgets/yalla_map_view.dart';

/// Single-source configurable map widget used across the entire app.
///
/// Screens select which layers, overlays, and built-in controls are active via
/// [features] (or one of the named [YallaMapFeatures] presets).
class AppMap extends StatelessWidget {
  const AppMap({
    super.key,
    required this.controller,
    this.features = const YallaMapFeatures(),
    this.center = cairoMapCenter,
    this.zoom = 12,
    this.places = const [],
    this.placeLabelPrefixes = const {},
    this.privatePlaces = const [],
    this.recentPlaces = const [],
    this.personalLocations = const [],
    this.personalLocationColors = const {},
    this.personalRoute,
    this.reachability,
    this.pinEntrance,
    this.categories = const [],
    this.selection = const YallaMapPlaceSelection(),
    this.userLocation,
    this.userAccuracy,
    this.userLocationApproximate = false,
    this.darkBasemap,
    this.controlsTop = 8,
    this.attributionTop,
    this.controlsEndInset = 0,
    this.selectionBottom = 0,
    this.idleDebounce = const Duration(milliseconds: 400),
    this.onPlaceTap,
    this.onLandmark,
    this.onRegion,
    this.onReferencePoint,
    this.onTap,
    this.onUserMove,
    this.onMapTouchChanged,
    this.onUserIdle,
    this.onSelectionSettled,
    this.onBoundsChanged,
    this.onMovingBounds,
    this.onViewportChanged,
    this.onMarkerUpdate,
    this.onLocationFound,
    this.onPersonalLocationTap,
    this.onPersonalCatalogPlaceSelected,
    this.layoutBuilder,
    this.personalToggleAlignment = AlignmentDirectional.topStart,
    this.personalTogglePadding = const EdgeInsetsDirectional.only(
      top: 8,
      start: 12,
    ),
  });

  final YallaMapController controller;
  final YallaMapFeatures features;
  final LatLng center;
  final double zoom;
  final double selectionBottom;
  final Duration idleDebounce;
  final List<Place> places;
  final List<Place> privatePlaces;
  final List<Place> recentPlaces;
  final Map<String, String> placeLabelPrefixes;
  final List<PersonalMapMarker> personalLocations;
  final Map<String, String> personalLocationColors;
  final PersonalRouteOverlay? personalRoute;
  final ValueListenable<ReachabilityMapFrame?>? reachability;
  final ValueListenable<Map<String, double>>? pinEntrance;
  final List<CatalogDefinition> categories;
  final YallaMapPlaceSelection selection;
  final LatLng? userLocation;
  final double? userAccuracy;
  final bool userLocationApproximate;
  final bool? darkBasemap;
  final double controlsTop;
  final double? attributionTop;
  final double controlsEndInset;

  final ValueChanged<Place>? onPlaceTap;
  final void Function(DiscoveryAtlas, Landmark)? onLandmark;
  final void Function(DiscoveryAtlas, AtlasRegion)? onRegion;
  final ValueChanged<LatLng>? onReferencePoint;
  final ValueChanged<LatLng>? onTap;
  final VoidCallback? onUserMove;
  final ValueChanged<bool>? onMapTouchChanged;
  final ValueChanged<LatLng>? onUserIdle;
  final ValueChanged<LatLng>? onSelectionSettled;
  final ValueChanged<String>? onBoundsChanged;
  final ValueChanged<String>? onMovingBounds;
  final void Function(String bounds, ml.CameraPosition position)?
  onViewportChanged;
  final void Function(Duration elapsed, int features)? onMarkerUpdate;
  final ValueChanged<LatLng>? onLocationFound;
  final void Function(String key, Place? catalogPlace)? onPersonalLocationTap;
  final ValueChanged<Place>? onPersonalCatalogPlaceSelected;

  final Widget Function(Widget map, Widget? toggle)? layoutBuilder;
  final AlignmentDirectional personalToggleAlignment;
  final EdgeInsetsGeometry personalTogglePadding;

  Widget _buildView({
    required List<PersonalMapMarker> markers,
    required void Function(String key, Place? catalogPlace)? onMarkerTap,
  }) => YallaMapView(
    controller: controller,
    features: features,
    center: center,
    zoom: zoom,
    places: places,
    placeLabelPrefixes: placeLabelPrefixes,
    privatePlaces: privatePlaces,
    recentPlaces: recentPlaces,
    personalLocations: markers,
    personalLocationColors: personalLocationColors,
    participantPins: features.participantPins,
    personalRoute: personalRoute,
    reachability: reachability,
    pinEntrance: pinEntrance,
    onPersonalLocationTap: onMarkerTap,
    categories: categories,
    selection: selection,
    onPlaceTap: onPlaceTap,
    onLandmark: onLandmark,
    onRegion: onRegion,
    onReferencePoint: onReferencePoint,
    idleDebounce: idleDebounce,
    onTap: onTap,
    onUserMove: onUserMove,
    onMapTouchChanged: onMapTouchChanged,
    onUserIdle: onUserIdle,
    onSelectionSettled: onSelectionSettled,
    onBoundsChanged: onBoundsChanged,
    onMovingBounds: onMovingBounds,
    onViewportChanged: onViewportChanged,
    onMarkerUpdate: onMarkerUpdate,
    selectionBottom: selectionBottom,
    userLocation: userLocation,
    userAccuracy: userAccuracy,
    userLocationApproximate: userLocationApproximate,
    darkBasemap: darkBasemap,
    customControls: features.customControls,
    showOfflineResourcesMessage: features.offlineStatusBanner,
    interactive: features.interactive,
    showLocationButton: features.locationButton,
    onLocationFound: onLocationFound,
    controlsTop: controlsTop,
    attributionTop: attributionTop,
    controlsEndInset: controlsEndInset,
  );

  @override
  Widget build(BuildContext context) {
    if (!features.accountPersonalLocations) {
      final map = _buildView(
        markers: features.personalLocations ? personalLocations : const [],
        onMarkerTap: features.personalLocations ? onPersonalLocationTap : null,
      );
      return layoutBuilder?.call(map, null) ?? map;
    }
    return PersonalLocationsMap(
      controller: controller,
      showToggle: features.personalLocationsToggle,
      onCatalogPlaceSelected: onPersonalCatalogPlaceSelected,
      layoutBuilder: layoutBuilder,
      toggleAlignment: personalToggleAlignment,
      togglePadding: personalTogglePadding,
      builder: (context, accountMarkers, onAccountTap) {
        final merged = personalLocations.isEmpty
            ? accountMarkers
            : [...accountMarkers, ...personalLocations];
        return _buildView(
          markers: merged,
          onMarkerTap: (key, catalogPlace) {
            if (accountMarkers.any((marker) => marker.key == key)) {
              onAccountTap(key, catalogPlace);
              return;
            }
            onPersonalLocationTap?.call(key, catalogPlace);
          },
        );
      },
    );
  }
}
