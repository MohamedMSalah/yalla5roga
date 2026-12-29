import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/maps/map_config.dart';
import 'package:yalla_5roga/core/maps/map_layout.dart';
import 'package:yalla_5roga/core/maps/map_shapes_layer.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/personal_route_map_layer.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_features.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/places/catalog_definition.dart';
import 'package:yalla_5roga/core/places/place.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/personal_locations_map.dart';

export 'package:yalla_5roga/core/maps/map_config.dart';
export 'package:yalla_5roga/core/maps/map_layout.dart';
export 'package:yalla_5roga/core/maps/map_shapes_layer.dart';
export 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart'
    show cairoMapCenter;
export 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
export 'package:yalla_5roga/core/maps/yalla_map_features.dart';
export 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
export 'package:yalla_5roga/core/widgets/yalla_map_view.dart';

/// Single-source configurable map widget used across the entire Yalla5roga app.
///
/// Screens supply a [MapConfig] (or one of its named presets like
/// [MapConfig.discover], [MapConfig.smartMeetup], [MapConfig.locationPicker],
/// [MapConfig.outingPicker], [MapConfig.placeDetails], or
/// [MapConfig.homePreview]) to control layout, sizing, modular capabilities,
/// and built-in controls without duplicating MapLibre setup.
class AppMap extends StatefulWidget {
  const AppMap({
    super.key,
    required this.controller,
    this.config,
    this.layout,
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
    this.polygons = const [],
    this.circles = const [],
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
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.isEmpty = false,
    this.onExpandedChanged,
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
  final MapConfig? config;
  final MapLayout? layout;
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
  final List<MapPolygonOverlay> polygons;
  final List<MapCircleOverlay> circles;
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

  final WidgetBuilder? loadingBuilder;
  final WidgetBuilder? errorBuilder;
  final WidgetBuilder? emptyBuilder;
  final bool isEmpty;
  final ValueChanged<bool>? onExpandedChanged;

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

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> {
  late bool _expanded = _effectiveLayout.initiallyExpanded;

  YallaMapFeatures get _effectiveFeatures =>
      widget.config?.features ?? widget.features;

  MapLayout get _effectiveLayout =>
      widget.layout ?? widget.config?.layout ?? const MapLayout.fullScreen();

  LatLng get _effectiveCenter =>
      widget.center != cairoMapCenter || widget.config == null
      ? widget.center
      : widget.config!.initialCenter;

  double get _effectiveZoom => widget.config?.initialZoom ?? widget.zoom;

  double get _effectiveMinZoom => widget.config?.minZoom ?? 3;

  double get _effectiveMaxZoom => widget.config?.maxZoom ?? 20;

  bool? get _effectiveDarkBasemap =>
      widget.darkBasemap ?? widget.config?.darkBasemap;

  Duration get _effectiveIdleDebounce =>
      widget.config?.idleDebounce ?? widget.idleDebounce;

  @override
  void didUpdateWidget(covariant AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldLayout =
        oldWidget.layout ??
        oldWidget.config?.layout ??
        const MapLayout.fullScreen();
    final nextLayout = _effectiveLayout;
    if (oldLayout.initiallyExpanded != nextLayout.initiallyExpanded &&
        oldLayout.mode != nextLayout.mode) {
      _expanded = nextLayout.initiallyExpanded;
    }
  }

  Widget _buildView({
    required List<PersonalMapMarker> markers,
    required void Function(String key, Place? catalogPlace)? onMarkerTap,
  }) {
    final features = _effectiveFeatures;
    final layout = _effectiveLayout;
    return YallaMapView(
      controller: widget.controller,
      features: features,
      center: _effectiveCenter,
      zoom: _effectiveZoom,
      minZoom: _effectiveMinZoom,
      maxZoom: _effectiveMaxZoom,
      embeddedInScrollable: layout.embeddedInScrollable,
      places: widget.places,
      placeLabelPrefixes: widget.placeLabelPrefixes,
      privatePlaces: widget.privatePlaces,
      recentPlaces: widget.recentPlaces,
      personalLocations: markers,
      personalLocationColors: widget.personalLocationColors,
      participantPins: features.participantPins,
      personalRoute: widget.personalRoute,
      reachability: widget.reachability,
      polygons: widget.polygons,
      circles: widget.circles,
      pinEntrance: widget.pinEntrance,
      loadingBuilder: widget.loadingBuilder,
      errorBuilder: widget.errorBuilder,
      emptyBuilder: widget.emptyBuilder,
      isEmpty: widget.isEmpty,
      onPersonalLocationTap: onMarkerTap,
      categories: widget.categories,
      selection: widget.selection,
      onPlaceTap: widget.onPlaceTap,
      onLandmark: widget.onLandmark,
      onRegion: widget.onRegion,
      onReferencePoint: widget.onReferencePoint,
      idleDebounce: _effectiveIdleDebounce,
      onTap: widget.onTap,
      onUserMove: widget.onUserMove,
      onMapTouchChanged: widget.onMapTouchChanged,
      onUserIdle: widget.onUserIdle,
      onSelectionSettled: widget.onSelectionSettled,
      onBoundsChanged: widget.onBoundsChanged,
      onMovingBounds: widget.onMovingBounds,
      onViewportChanged: widget.onViewportChanged,
      onMarkerUpdate: widget.onMarkerUpdate,
      selectionBottom: widget.selectionBottom,
      userLocation: widget.userLocation,
      userAccuracy: widget.userAccuracy,
      userLocationApproximate: widget.userLocationApproximate,
      darkBasemap: _effectiveDarkBasemap,
      customControls: features.customControls,
      showOfflineResourcesMessage: features.offlineStatusBanner,
      interactive: features.interactive,
      showLocationButton: features.locationButton,
      onLocationFound: widget.onLocationFound,
      controlsTop: widget.controlsTop,
      attributionTop: widget.attributionTop,
      controlsEndInset: widget.controlsEndInset,
    );
  }

  Widget _applyLayout(BuildContext context, Widget child) {
    final layout = _effectiveLayout;
    Widget result = child;
    if (layout.mode == MapLayoutMode.expandable && layout.showExpandButton) {
      result = Stack(
        fit: StackFit.expand,
        children: [
          result,
          PositionedDirectional(
            top: 8,
            end: 8,
            child: Material(
              color: context.palette.surface,
              elevation: 2,
              shape: const CircleBorder(),
              child: IconButton(
                key: const ValueKey('app-map-expand-toggle'),
                tooltip: _expanded ? 'Collapse map' : 'Expand map',
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                onPressed: () {
                  setState(() => _expanded = !_expanded);
                  widget.onExpandedChanged?.call(_expanded);
                },
                icon: Icon(
                  _expanded
                      ? Icons.close_fullscreen_rounded
                      : Icons.open_in_full_rounded,
                  size: 20,
                  color: context.palette.brandStrong,
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (layout.borderRadius case final radius?) {
      result = ClipRRect(
        borderRadius: radius,
        clipBehavior: layout.clipBehavior == Clip.none
            ? Clip.antiAlias
            : layout.clipBehavior,
        child: result,
      );
    } else if (layout.clipBehavior != Clip.none) {
      result = ClipRect(clipBehavior: layout.clipBehavior, child: result);
    }

    result = switch (layout.mode) {
      MapLayoutMode.fullScreen => result,
      MapLayoutMode.fullWidth => SizedBox(
        width: double.infinity,
        height: layout.height,
        child: layout.minHeight != null || layout.maxHeight != null
            ? ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: layout.minHeight ?? 0,
                  maxHeight: layout.maxHeight ?? double.infinity,
                ),
                child: result,
              )
            : result,
      ),
      MapLayoutMode.fixedSize => SizedBox(
        width: layout.width,
        height: layout.height,
        child: result,
      ),
      MapLayoutMode.expandable => AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.standard),
        curve: AppMotion.enter,
        width: double.infinity,
        height: _expanded ? layout.expandedHeight : layout.collapsedHeight,
        child: result,
      ),
      MapLayoutMode.custom => _applyCustomLayout(layout, result),
    };

    if (layout.padding case final padding?) {
      result = Padding(padding: padding, child: result);
    }
    if (layout.margin case final margin?) {
      result = Padding(padding: margin, child: result);
    }
    return result;
  }

  Widget _applyCustomLayout(MapLayout layout, Widget child) {
    var result = child;
    if (layout.aspectRatio case final ratio?) {
      result = AspectRatio(aspectRatio: ratio, child: result);
    }
    if (layout.constraints != null ||
        layout.minHeight != null ||
        layout.maxHeight != null) {
      final base =
          layout.constraints ??
          BoxConstraints(
            minHeight: layout.minHeight ?? 0,
            maxHeight: layout.maxHeight ?? double.infinity,
          );
      result = ConstrainedBox(constraints: base, child: result);
    }
    if (layout.width != null || layout.height != null) {
      result = SizedBox(
        width: layout.width,
        height: layout.height,
        child: result,
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final features = _effectiveFeatures;
    if (!features.accountPersonalLocations) {
      final map = _buildView(
        markers: features.personalLocations
            ? widget.personalLocations
            : const [],
        onMarkerTap: features.personalLocations
            ? widget.onPersonalLocationTap
            : null,
      );
      return _applyLayout(
        context,
        widget.layoutBuilder?.call(map, null) ?? map,
      );
    }
    return PersonalLocationsMap(
      controller: widget.controller,
      showToggle: features.personalLocationsToggle,
      onCatalogPlaceSelected: widget.onPersonalCatalogPlaceSelected,
      layoutBuilder: widget.layoutBuilder == null
          ? null
          : (map, toggle) =>
                _applyLayout(context, widget.layoutBuilder!(map, toggle)),
      toggleAlignment: widget.personalToggleAlignment,
      togglePadding: widget.personalTogglePadding,
      builder: (context, accountMarkers, onAccountTap) {
        final merged = widget.personalLocations.isEmpty
            ? accountMarkers
            : [...accountMarkers, ...widget.personalLocations];
        final view = _buildView(
          markers: merged,
          onMarkerTap: (key, catalogPlace) {
            if (accountMarkers.any((marker) => marker.key == key)) {
              onAccountTap(key, catalogPlace);
              return;
            }
            widget.onPersonalLocationTap?.call(key, catalogPlace);
          },
        );
        return widget.layoutBuilder == null
            ? _applyLayout(context, view)
            : view;
      },
    );
  }
}
