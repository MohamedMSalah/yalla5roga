import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/map_layout.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/maps/yalla_map_features.dart';

/// Unified, immutable configuration object for the centralized [AppMap] widget.
///
/// Screens select one of the named presets (or construct a custom [MapConfig])
/// to control sizing/layout, modular capabilities, camera bounds, basemap mode,
/// and debounce behavior in one place.
@immutable
class MapConfig {
  const MapConfig({
    this.layout = const MapLayout.fullScreen(),
    this.features = const YallaMapFeatures(),
    this.initialCenter = cairoMapCenter,
    this.initialZoom = 12,
    this.minZoom = 3,
    this.maxZoom = 20,
    this.darkBasemap,
    this.idleDebounce = const Duration(milliseconds: 400),
  });

  /// Full-screen Discover map configuration.
  factory MapConfig.discover({
    MapLayout layout = const MapLayout.fullScreen(),
    bool accountPersonalLocations = true,
    bool personalLocationsToggle = true,
    bool customControls = true,
    bool locationButton = false,
    bool offlineStatusBanner = false,
    bool zoomControls = false,
    bool scaleIndicator = false,
    LatLng initialCenter = cairoMapCenter,
    double initialZoom = 12,
    bool? darkBasemap,
    Duration idleDebounce = const Duration(milliseconds: 400),
  }) => MapConfig(
    layout: layout,
    features: YallaMapFeatures.discover(
      accountPersonalLocations: accountPersonalLocations,
      personalLocationsToggle: personalLocationsToggle,
      customControls: customControls,
      locationButton: locationButton,
      offlineStatusBanner: offlineStatusBanner,
      zoomControls: zoomControls,
      scaleIndicator: scaleIndicator,
    ),
    initialCenter: initialCenter,
    initialZoom: initialZoom,
    darkBasemap: darkBasemap,
    idleDebounce: idleDebounce,
  );

  /// Smart Meetup map configuration (compact preview or interactive group map).
  factory MapConfig.smartMeetup({
    bool compact = false,
    bool groupMap = false,
    MapLayout layout = const MapLayout.fullScreen(),
    LatLng initialCenter = cairoMapCenter,
    double initialZoom = 8,
    bool? darkBasemap,
    bool zoomControls = false,
    bool scaleIndicator = false,
    Duration idleDebounce = const Duration(milliseconds: 400),
  }) => MapConfig(
    layout: layout,
    features: YallaMapFeatures.smartMeetup(
      compact: compact,
      groupMap: groupMap,
      zoomControls: zoomControls,
      scaleIndicator: scaleIndicator,
    ),
    initialCenter: initialCenter,
    initialZoom: initialZoom,
    darkBasemap: darkBasemap,
    idleDebounce: idleDebounce,
  );

  /// Outing location picker configuration.
  factory MapConfig.outingPicker({
    MapLayout layout = const MapLayout.fullScreen(),
    bool selectionChecks = false,
    bool customControls = false,
    bool accountPersonalLocations = true,
    bool personalLocationsToggle = true,
    bool locationButton = false,
    bool offlineStatusBanner = true,
    bool zoomControls = false,
    LatLng initialCenter = cairoMapCenter,
    double initialZoom = 12,
    bool? darkBasemap,
    Duration idleDebounce = const Duration(milliseconds: 400),
  }) => MapConfig(
    layout: layout,
    features: YallaMapFeatures.outingPicker(
      selectionChecks: selectionChecks,
      customControls: customControls,
      accountPersonalLocations: accountPersonalLocations,
      personalLocationsToggle: personalLocationsToggle,
      locationButton: locationButton,
      offlineStatusBanner: offlineStatusBanner,
      zoomControls: zoomControls,
    ),
    initialCenter: initialCenter,
    initialZoom: initialZoom,
    darkBasemap: darkBasemap,
    idleDebounce: idleDebounce,
  );

  /// Coordinate picker configuration for My Locations and first-location setup.
  factory MapConfig.locationPicker({
    MapLayout layout = const MapLayout.fullScreen(),
    bool interactive = true,
    bool landmarks = true,
    bool personalLocations = false,
    bool customControls = false,
    bool zoomControls = false,
    bool locationButton = false,
    bool offlineStatusBanner = true,
    LatLng initialCenter = cairoMapCenter,
    double initialZoom = 12,
    bool? darkBasemap,
    Duration idleDebounce = const Duration(milliseconds: 400),
  }) => MapConfig(
    layout: layout,
    features: YallaMapFeatures.locationPicker(
      interactive: interactive,
      landmarks: landmarks,
      personalLocations: personalLocations,
      customControls: customControls,
      zoomControls: zoomControls,
      locationButton: locationButton,
      offlineStatusBanner: offlineStatusBanner,
    ),
    initialCenter: initialCenter,
    initialZoom: initialZoom,
    darkBasemap: darkBasemap,
    idleDebounce: idleDebounce,
  );

  /// Embedded single-place preview configuration for Place Details.
  factory MapConfig.placeDetails({
    required LatLng center,
    double height = 190,
    double initialZoom = 15,
    BorderRadius? borderRadius,
    EdgeInsetsGeometry? margin,
    bool interactive = false,
    bool embeddedInScrollable = true,
    bool? darkBasemap,
  }) => MapConfig(
    layout: MapLayout.fullWidth(
      height: height,
      borderRadius: borderRadius,
      margin: margin,
      embeddedInScrollable: embeddedInScrollable,
    ),
    features: YallaMapFeatures.placePreview(
      interactive: interactive,
      gestures: interactive,
    ),
    initialCenter: center,
    initialZoom: initialZoom,
    darkBasemap: darkBasemap,
  );

  /// Fixed or expandable preview configuration for the Home screen.
  factory MapConfig.homePreview({
    LatLng initialCenter = cairoMapCenter,
    double initialZoom = 12,
    double height = 190,
    double? expandedHeight,
    bool expandable = false,
    BorderRadius? borderRadius,
    EdgeInsetsGeometry? margin,
    bool interactive = false,
    bool places = true,
    bool clustering = false,
    bool userLocation = false,
    bool zoomControls = false,
    bool locationButton = false,
    bool? darkBasemap,
  }) => MapConfig(
    layout: expandable
        ? MapLayout.expandable(
            collapsedHeight: height,
            expandedHeight: expandedHeight ?? 380,
            borderRadius: borderRadius,
            margin: margin,
          )
        : MapLayout.fullWidth(
            height: height,
            borderRadius: borderRadius,
            margin: margin,
            embeddedInScrollable: true,
          ),
    features: YallaMapFeatures.homePreview(
      interactive: interactive,
      places: places,
      clustering: clustering,
      userLocation: userLocation,
      zoomControls: zoomControls,
      locationButton: locationButton,
    ),
    initialCenter: initialCenter,
    initialZoom: initialZoom,
    darkBasemap: darkBasemap,
  );

  final MapLayout layout;
  final YallaMapFeatures features;
  final LatLng initialCenter;
  final double initialZoom;
  final double minZoom;
  final double maxZoom;
  final bool? darkBasemap;
  final Duration idleDebounce;

  MapConfig copyWith({
    MapLayout? layout,
    YallaMapFeatures? features,
    LatLng? initialCenter,
    double? initialZoom,
    double? minZoom,
    double? maxZoom,
    bool? darkBasemap,
    Duration? idleDebounce,
  }) => MapConfig(
    layout: layout ?? this.layout,
    features: features ?? this.features,
    initialCenter: initialCenter ?? this.initialCenter,
    initialZoom: initialZoom ?? this.initialZoom,
    minZoom: minZoom ?? this.minZoom,
    maxZoom: maxZoom ?? this.maxZoom,
    darkBasemap: darkBasemap ?? this.darkBasemap,
    idleDebounce: idleDebounce ?? this.idleDebounce,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapConfig &&
          layout == other.layout &&
          features == other.features &&
          initialCenter == other.initialCenter &&
          initialZoom == other.initialZoom &&
          minZoom == other.minZoom &&
          maxZoom == other.maxZoom &&
          darkBasemap == other.darkBasemap &&
          idleDebounce == other.idleDebounce;

  @override
  int get hashCode => Object.hash(
    layout,
    features,
    initialCenter,
    initialZoom,
    minZoom,
    maxZoom,
    darkBasemap,
    idleDebounce,
  );
}
