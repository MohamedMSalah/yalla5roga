import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';

/// Retains converted place lists across selection changes while rendering
/// through the single-source [AppMap] widget.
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
    final focusedPlace = catalog.focusedMapPlace;
    return AppMap(
      controller: catalog.mapController,
      config: MapConfig.discover(
        initialCenter: catalog.userLocation ?? cairoMapCenter,
        darkBasemap: widget.darkBasemap,
        idleDebounce: catalog.paging.cameraDebounce,
      ),
      layoutBuilder: widget.layoutBuilder,
      onRegion: catalog.explore,
      onLandmark: widget.onLandmark,
      userLocation: catalog.userLocation,
      selectionBottom: widget.bottomInset,
      userAccuracy: catalog.locationAccuracy,
      userLocationApproximate: catalog.locationApproximate,
      attributionTop: widget.topInset + 8,
      controlsEndInset: DiscoverMapControls.extent + AppSpacing.sm,
      places: _places,
      privatePlaces: _privatePlaces,
      categories: catalog.categories,
      selection: YallaMapPlaceSelection(
        focusedId: focusedPlace?.id,
        focusedPlace: focusedPlace?.toOutingPlace(),
        selected: [?widget.pending],
      ),
      onPlaceTap: (place) {
        final match =
            catalog.markerPlaces.where((p) => p.id == place.id).firstOrNull ??
            (focusedPlace?.id == place.id ? focusedPlace : null);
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
  }
}
