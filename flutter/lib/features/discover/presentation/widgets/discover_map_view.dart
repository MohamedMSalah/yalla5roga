import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/personal_locations_map.dart';

/// Retains the native map and converted input across selection changes.
class DiscoverMapView extends StatefulWidget {
  const DiscoverMapView({
    super.key,
    required this.catalog,
    required this.topInset,
    required this.bottomInset,
    required this.layoutBuilder,
    this.darkBasemap,
    required this.onPoint,
    this.onLandmark,
    this.pending,
  });
  final DiscoverMapProvider catalog;
  final void Function(DiscoveryAtlas, Landmark)? onLandmark;
  final double topInset, bottomInset;
  final Widget Function(Widget map, Widget? toggle) layoutBuilder;
  final bool? darkBasemap;
  final ValueChanged<LatLng> onPoint;
  final Place? pending;
  @override
  State<DiscoverMapView> createState() => _DiscoverMapViewState();
}

class _DiscoverMapViewState extends State<DiscoverMapView> {
  List<SuggestedPlace>? _source;
  List<Place> _places = const [], _privatePlaces = const [];
  ({
    List<Place> places,
    List<Place> privatePlaces,
    List<CatalogDefinition> categories,
    LatLng? location,
    double? accuracy,
    bool approximate,
    bool? dark,
    String? selected,
    SuggestedPlace? focusedPlace,
    Place? pending,
    double topInset,
    double bottomInset,
  })?
  _inputs;
  PersonalMapBuilder? _mapBuilder;
  bool _sameFeatures(List<Place> a, List<Place> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if ((
            x.id,
            x.name,
            x.nameAr,
            x.nameEn,
            x.categoryId,
            x.mapPinAssetKey,
            x.latitude,
            x.longitude,
          ) !=
          (
            y.id,
            y.name,
            y.nameAr,
            y.nameEn,
            y.categoryId,
            y.mapPinAssetKey,
            y.latitude,
            y.longitude,
          )) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    if (!identical(_source, catalog.markerPlaces)) {
      _source = catalog.markerPlaces;
      final public = <Place>[], private = <Place>[];
      for (final p in catalog.markerPlaces) {
        (p.id.startsWith('private:') ? private : public).add(p.toOutingPlace());
      }
      int byId(Place a, Place b) => a.id.compareTo(b.id);
      public.sort(byId);
      private.sort(byId);
      if (!_sameFeatures(_places, public)) _places = public;
      if (!_sameFeatures(_privatePlaces, private)) _privatePlaces = private;
    }
    final safeTop = MediaQuery.paddingOf(context).top;
    catalog.mapController.selectionTop = widget.topInset + safeTop;
    final inputs = (
      places: _places,
      privatePlaces: _privatePlaces,
      categories: catalog.categories,
      location: catalog.userLocation,
      accuracy: catalog.locationAccuracy,
      approximate: catalog.locationApproximate,
      dark: widget.darkBasemap,
      selected: catalog.focusedMapPlace?.id,
      focusedPlace: catalog.focusedMapPlace,
      pending: widget.pending,
      topInset: widget.topInset,
      bottomInset: widget.bottomInset,
    );
    if (_inputs != inputs) {
      _inputs = inputs;
      List<PersonalMapMarker>? renderedMarkers;
      Object? renderedTap;
      Widget? view;
      _mapBuilder = (context, markers, onTap) {
        if (view != null &&
            renderedTap == onTap &&
            listEquals(renderedMarkers, markers)) {
          return view!;
        }
        renderedMarkers = markers;
        renderedTap = onTap;
        return view = YallaMapView(
          controller: catalog.mapController,
          onRegion: catalog.explore,
          onLandmark: widget.onLandmark,
          personalLocations: markers,
          onPersonalLocationTap: onTap,
          center: catalog.userLocation ?? cairoMapCenter,
          userLocation: catalog.userLocation,
          selectionBottom: inputs.bottomInset,
          userAccuracy: catalog.locationAccuracy,
          userLocationApproximate: catalog.locationApproximate,
          darkBasemap: widget.darkBasemap,
          customControls: true,
          showLocationButton: false,
          showOfflineResourcesMessage: false,
          attributionTop: inputs.topInset + 8,
          controlsEndInset: DiscoverMapControls.extent + AppSpacing.sm,
          places: _places,
          privatePlaces: _privatePlaces,
          categories: catalog.categories,
          selection: YallaMapPlaceSelection(
            focusedId: inputs.selected,
            focusedPlace: inputs.focusedPlace?.toOutingPlace(),
            selected: [?widget.pending],
          ),
          onPlaceTap: (place) {
            final match =
                catalog.markerPlaces
                    .where((p) => p.id == place.id)
                    .firstOrNull ??
                (inputs.focusedPlace?.id == place.id
                    ? inputs.focusedPlace
                    : null);
            if (match != null) {
              FocusScope.of(context).unfocus();
              catalog.toggleMarker(match);
            }
          },
          onTap: (point) {
            FocusScope.of(context).unfocus();
            widget.onPoint(point);
          },
          onMovingBounds: catalog.movingViewport,
          onUserMove: catalog.cameraMoving,
          idleDebounce: catalog.paging.cameraDebounce,
          onViewportChanged: catalog.viewportChanged,
          onMarkerUpdate: RequestDiagnostics.enabled
              ? (duration, count) =>
                    RequestDiagnostics.instance.recordDiscoverOperation(
                      DiscoverOperation.markerUpdate,
                      duration,
                      items: count,
                    )
              : null,
        );
      };
    }
    return PersonalLocationsMap(
      controller: catalog.mapController,
      layoutBuilder: widget.layoutBuilder,
      builder: _mapBuilder!,
    );
  }
}
