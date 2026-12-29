import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show
        Factory,
        ValueListenable,
        kDebugMode,
        listEquals,
        mapEquals,
        kIsWeb,
        defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/maps/landmark_layer.dart';
import 'package:yalla_5roga/core/maps/map_shapes_layer.dart';
import 'package:yalla_5roga/core/widgets/landmark_sheet.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/personal_route_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/maps/yalla_map_clusters.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_features.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_resources.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/maps/yalla_map_style.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/core/places/catalog_definition.dart';
import 'package:yalla_5roga/core/places/place.dart';
import 'package:yalla_5roga/core/widgets/map_basemap_status.dart';

/// Shared vector renderer. Routes retain search, network and commit ownership.
class YallaMapView extends StatefulWidget {
  const YallaMapView({
    super.key,
    required this.controller,
    this.features,
    this.center = cairoMapCenter,
    this.zoom = 12,
    this.minZoom = 3,
    this.maxZoom = 20,
    this.embeddedInScrollable = false,
    this.places = const [],
    this.placeLabelPrefixes = const {},
    this.privatePlaces = const [],
    this.recentPlaces = const [],
    this.personalLocations = const [],
    this.personalLocationColors = const {},
    this.participantPins = false,
    this.personalRoute,
    this.reachability,
    this.polygons = const [],
    this.circles = const [],
    this.pinEntrance,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.isEmpty = false,
    this.onPersonalLocationTap,
    this.categories = const [],
    this.selection = const YallaMapPlaceSelection(),
    this.onPlaceTap,
    this.onLandmark,
    this.onRegion,
    this.onReferencePoint,
    this.idleDebounce = const Duration(milliseconds: 400),
    this.onTap,
    this.onUserMove,
    this.onMapTouchChanged,
    this.onUserIdle,
    this.onSelectionSettled,
    this.onBoundsChanged,
    this.onMovingBounds,
    this.onViewportChanged,
    this.onMarkerUpdate,
    this.selectionBottom = 0,
    this.userLocation,
    this.userAccuracy,
    this.userLocationApproximate = false,
    this.darkBasemap,
    this.customControls = false,
    this.showOfflineResourcesMessage = true,
    this.interactive = true,
    this.showLocationButton = true,
    this.onLocationFound,
    this.controlsTop = 8,
    this.attributionTop,
    this.controlsEndInset = 0,
  });
  final Duration idleDebounce;
  final YallaMapController controller;
  final YallaMapFeatures? features;
  final LatLng center;
  final double zoom, minZoom, maxZoom, selectionBottom;
  final bool embeddedInScrollable;
  final List<Place> places, privatePlaces, recentPlaces;
  final Map<String, String> placeLabelPrefixes;
  final List<PersonalMapMarker> personalLocations;
  final Map<String, String> personalLocationColors;
  final bool participantPins;
  final PersonalRouteOverlay? personalRoute;
  final ValueListenable<ReachabilityMapFrame?>? reachability;
  final List<MapPolygonOverlay> polygons;
  final List<MapCircleOverlay> circles;
  final ValueListenable<Map<String, double>>? pinEntrance;
  final WidgetBuilder? loadingBuilder;
  final WidgetBuilder? errorBuilder;
  final WidgetBuilder? emptyBuilder;
  final bool isEmpty;
  final void Function(String key, Place? catalogPlace)? onPersonalLocationTap;
  final List<CatalogDefinition> categories;
  final YallaMapPlaceSelection selection;
  final ValueChanged<Place>? onPlaceTap;
  final void Function(DiscoveryAtlas, Landmark)? onLandmark;
  final void Function(DiscoveryAtlas, AtlasRegion)? onRegion;
  final ValueChanged<LatLng>? onReferencePoint;
  final ValueChanged<LatLng>? onTap, onUserIdle;
  final ValueChanged<LatLng>? onSelectionSettled;
  final VoidCallback? onUserMove;
  final ValueChanged<bool>? onMapTouchChanged;
  final ValueChanged<String>? onMovingBounds;
  final ValueChanged<String>? onBoundsChanged;
  final void Function(String bounds, ml.CameraPosition position)?
  onViewportChanged;
  final void Function(Duration elapsed, int features)? onMarkerUpdate;
  final LatLng? userLocation;
  final double? userAccuracy;
  final bool userLocationApproximate, customControls;
  final bool showOfflineResourcesMessage;
  final bool? darkBasemap;
  final double controlsTop;
  final double? attributionTop;
  final double controlsEndInset;
  final bool interactive, showLocationButton;
  final ValueChanged<LatLng>? onLocationFound;
  @override
  State<YallaMapView> createState() => _YallaMapViewState();
}

class _YallaMapViewState extends State<YallaMapView>
    with SingleTickerProviderStateMixin {
  final _initialization = kDebugMode ? (Stopwatch()..start()) : null;
  final _markers = YallaMapMarkers();
  final _personal = PersonalLocationMapLayer();
  final _route = PersonalRouteMapLayer();
  final _exploration = ReachabilityMapLayer();
  final _shapes = MapShapesLayer();
  StreamSubscription<Position>? _locationSubscription;
  bool _connectionListening = false;
  bool _reachabilityListening = false;
  bool _pinEntranceListening = false;
  bool _explorationQueued = false, _explorationDirty = false;
  bool _entranceQueued = false, _entranceDirty = false;
  (int, int)? _entranceFailedAt;
  (int, int)? _explorationFailedAt;
  bool _personalInstalled = false;
  bool _recentInstalled = false;
  bool _atlasInstalled = false;
  bool _atlasLoading = false;
  (int, int)? _atlasFailedAt;
  List<Place>? _mappedRecent;
  late final AnimationController _selectionAnimation = AnimationController(
    vsync: this,
    duration: AppMotion.standard,
    value: 1,
  )..addListener(_animationFrame);
  ml.MapLibreMapController? _native;
  String _style = '', _language = 'en';
  String? _renderStyle;
  List<Place>? _mappedPlaces, _mappedPrivate;
  DiscoveryAtlas? _atlas;
  YallaMapFeatures get _features =>
      widget.features ??
      YallaMapFeatures(
        places: true,
        clustering: widget.pinEntrance == null,
        compactPins: widget.onRegion != null,
        allowPinOverlap: widget.pinEntrance != null,
        landmarks: true,
        regions: widget.onRegion != null,
        personalLocations: true,
        participantPins: widget.participantPins,
        userLocation: true,
        routeOverlay: true,
        reachabilityOverlay: widget.reachability != null,
        recentHighlight: widget.recentPlaces.isNotEmpty,
        selectionChecks: widget.selection.showChecks,
        interactive: widget.interactive,
        customControls: widget.customControls,
        locationButton: widget.showLocationButton,
        offlineStatusBanner: widget.showOfflineResourcesMessage,
      );
  YallaMapFeatures _featuresFor(YallaMapView view) =>
      view.features ??
      YallaMapFeatures(
        places: true,
        clustering: view.pinEntrance == null,
        compactPins: view.onRegion != null,
        allowPinOverlap: view.pinEntrance != null,
        landmarks: true,
        regions: view.onRegion != null,
        personalLocations: true,
        participantPins: view.participantPins,
        userLocation: true,
        routeOverlay: true,
        reachabilityOverlay: view.reachability != null,
        recentHighlight: view.recentPlaces.isNotEmpty,
        selectionChecks: view.selection.showChecks,
        interactive: view.interactive,
        customControls: view.customControls,
        locationButton: view.showLocationButton,
        offlineStatusBanner: view.showOfflineResourcesMessage,
      );
  bool get _nativeLabels =>
      !_usingFallback &&
      (_dark ? YallaMapStyle.darkStyleUrl : YallaMapStyle.lightStyleUrl)
          .isEmpty;

  Future<void> _installAtlas(
    ml.MapLibreMapController map,
    DiscoveryAtlas atlas,
    YallaMapFeatures features,
    bool Function() current,
  ) async {
    try {
      await LandmarkLayer.install(
        map,
        atlas,
        spriteRatio: _spriteRatio,
        dark: _dark,
        language: _language,
        current: current,
        showLandmarks: features.landmarks,
        showRegions: features.regions,
        belowLayerId: features.places ? YallaMapMarkers.selectedPins : null,
        regionsBelowLayerId: features.places ? YallaMapMarkers.pins : null,
      );
      if (!current()) return;
      _atlasInstalled = true;
      if (_nativeLabels) {
        final style = YallaMapStyle.build(dark: _dark, language: _language);
        final filters = LandmarkLayer.filters(
          style,
          atlas,
          showLandmarks: features.landmarks,
          showRegions: features.regions,
        );
        for (final filter in filters.entries) {
          if (!current()) return;
          await map.setFilter(filter.key, filter.value);
        }
      }
    } catch (error) {
      // Decorative data must never disable the native location picker.
      if (kDebugMode) {
        debugPrint('Discovery layer unavailable: ${error.runtimeType}');
      }
    }
  }

  Map<String, String>? _mappedPrefixes;
  Map<String, dynamic>? _privateData;
  String? _privateKey, _privateLanguage;
  String? _mappedLanguage;
  Map<String, dynamic>? _mappedData;
  String? _mappedKey;
  (LatLng?, double?, bool)? _shownLocation;
  // Android MapLibre uses physical pixels for raw bitmap sprites and hit
  // rectangles. Text metrics and camera padding already use logical units.
  double _spriteRatio = 1;
  bool _dark = false;
  Timer? _idle, _watchdog, _movingTimer;
  bool _readingBounds = false;
  Future<void> _work = Future.value();
  bool _ready = false,
      _installed = false,
      _dirty = false,
      _queued = false,
      _userMoving = false,
      _animating = false;
  final _pointers = <int>{};
  int _epoch = 0, _mapKey = 0, _cameraRevision = 0, _styleLoads = 0;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  bool _active = true;
  bool _usingFallback = false;
  bool _retryWhenActive = false;
  bool _locating = false;
  MapLocationFix? _locationFix;
  final _resources = YallaMapResources.instance;
  Widget? _nativeSurface;
  (
    String,
    int,
    double,
    double,
    math.Point<double>,
    TextDirection,
    bool,
    bool,
    bool,
    bool,
    bool,
    double,
    double,
  )?
  _surfaceKey;

  void _syncListeners() {
    final features = _features;
    final wantConnection = features.offlineStatusBanner;
    if (wantConnection && !_connectionListening) {
      _resources.connection.addListener(_networkChanged);
      _connectionListening = true;
    } else if (!wantConnection && _connectionListening) {
      _resources.connection.removeListener(_networkChanged);
      _connectionListening = false;
    }
    final wantReachability =
        features.reachabilityOverlay && widget.reachability != null;
    if (wantReachability && !_reachabilityListening) {
      widget.reachability!.addListener(_queueExploration);
      _reachabilityListening = true;
    } else if (!wantReachability && _reachabilityListening) {
      widget.reachability?.removeListener(_queueExploration);
      _reachabilityListening = false;
    }
    final wantEntrance = features.places && widget.pinEntrance != null;
    if (wantEntrance && !_pinEntranceListening) {
      widget.pinEntrance!.addListener(_queueEntrance);
      _pinEntranceListening = true;
    } else if (!wantEntrance && _pinEntranceListening) {
      widget.pinEntrance?.removeListener(_queueEntrance);
      _pinEntranceListening = false;
    }
    final wantTracking = features.locationTracking && _active;
    if (wantTracking && _locationSubscription == null) {
      unawaited(_startLocationTracking());
    } else if (!wantTracking && _locationSubscription != null) {
      unawaited(_locationSubscription?.cancel());
      _locationSubscription = null;
    }
  }

  Future<void> _startLocationTracking() async {
    try {
      final permitted = await const MapLocation().permitted;
      if (!mounted || !_active || !_features.locationTracking || !permitted) {
        return;
      }
      await _locationSubscription?.cancel();
      _locationSubscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              distanceFilter: 15,
            ),
          ).listen(
            (position) {
              if (!mounted || !_features.locationTracking) return;
              _locationFix = (
                point: LatLng(position.latitude, position.longitude),
                accuracy: position.accuracy,
                timestamp: position.timestamp,
                issue: null,
              );
              _queueLayers();
            },
            onError: (Object _) {
              // Keep existing fix; screen controls handle explicit retry.
            },
          );
    } on Object {
      // Missing plugin or permission keeps tracking inert without failing map.
    }
  }

  @override
  void initState() {
    super.initState();
    _syncListeners();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spriteRatio = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? MediaQuery.devicePixelRatioOf(context)
        : 1;
    final active = TickerMode.valuesOf(context).enabled;
    if (active && !_active) _settled();
    final activeChanged = active != _active;
    _active = active;
    if (activeChanged) _syncListeners();
    _language = context.l10n.locale.languageCode;
    final reduced = AppMotion.reduce(context);
    final motionChanged = widget.controller.camera.reduceMotion != reduced;
    widget.controller.camera.reduceMotion = reduced;
    _resolveStyle();
    if (active && _retryWhenActive) _retry();
    if (motionChanged && reduced) {
      _selectionAnimation.stop();
      _queueLayers();
    }
  }

  void _resolveStyle() {
    final dark =
        widget.darkBasemap ?? (Theme.of(context).brightness == Brightness.dark);
    final style = YallaMapStyle.resolve(dark: dark, language: _language);
    if (_style != style || _dark != dark) {
      _dark = dark;
      _style = style;
      _restartSurface(fallback: false);
    }
  }

  void _restartSurface({required bool fallback}) {
    _epoch++;
    _mapKey++;
    _pointers.clear();
    _userMoving = false;
    _ready = _installed = false;
    _atlasInstalled = false;
    _atlasLoading = false;
    _atlasFailedAt = null;
    _usingFallback = fallback;
    _retryWhenActive = false;
    _watchdog?.cancel();
    _idle?.cancel();
    if (identical(widget.controller.camera.native, _native)) {
      widget.controller.detach(this);
    }
    _native = null;

    if (fallback) {
      _renderStyle = YallaMapStyle.fallback(dark: _dark);
      _startWatchdog();
      return;
    }
    final preference = _resources.prepareStyle(_style);
    _renderStyle = preference == null ? _style : null;
    if (preference == null) {
      _startWatchdog();
      return;
    }
    final epoch = _epoch;
    unawaited(
      preference.then((resolved) {
        if (!mounted || epoch != _epoch) return;
        setState(() => _renderStyle = resolved);
        _startWatchdog();
      }),
    );
  }

  void _networkChanged() {
    if (!mounted) return;
    final online = _resources.connection.value;
    if (online == true && (_usingFallback || widget.controller.failed)) {
      if (_active) {
        _retry();
        return;
      }
      _retryWhenActive = true;
    }
    if (online == false && !_ready && _renderStyle != null) _startWatchdog();
    setState(() {});
  }

  @override
  void didUpdateWidget(covariant YallaMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.darkBasemap != widget.darkBasemap) _resolveStyle();
    final oldFeatures = _featuresFor(oldWidget);
    final nextFeatures = _features;
    if (oldFeatures != nextFeatures) {
      if (oldFeatures.requiresLayerRestart(nextFeatures)) {
        _restartSurface(fallback: false);
        return;
      }
      _queueLayers();
    }
    if (oldWidget.reachability != widget.reachability) {
      if (_reachabilityListening) {
        oldWidget.reachability?.removeListener(_queueExploration);
        _reachabilityListening = false;
      }
      _syncListeners();
      _queueExploration();
    }
    if (oldWidget.pinEntrance != widget.pinEntrance) {
      if (_pinEntranceListening) {
        oldWidget.pinEntrance?.removeListener(_queueEntrance);
        _pinEntranceListening = false;
      }
      _syncListeners();
      _queueEntrance();
    }
    if (oldFeatures != nextFeatures) {
      _syncListeners();
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.detach(this);
    }
    widget.controller.selectionBottom = widget.selectionBottom;
    if (!identical(oldWidget.places, widget.places) ||
        !mapEquals(oldWidget.placeLabelPrefixes, widget.placeLabelPrefixes) ||
        !identical(oldWidget.privatePlaces, widget.privatePlaces) ||
        !identical(oldWidget.recentPlaces, widget.recentPlaces) ||
        !listEquals(oldWidget.personalLocations, widget.personalLocations) ||
        !mapEquals(
          oldWidget.personalLocationColors,
          widget.personalLocationColors,
        ) ||
        !listEquals(oldWidget.polygons, widget.polygons) ||
        !listEquals(oldWidget.circles, widget.circles) ||
        oldWidget.personalRoute != widget.personalRoute ||
        !identical(oldWidget.categories, widget.categories) ||
        oldWidget.selection.focusedId != widget.selection.focusedId ||
        !identical(
          oldWidget.selection.focusedPlace,
          widget.selection.focusedPlace,
        ) ||
        oldWidget.selection.mode != widget.selection.mode ||
        !identical(oldWidget.selection.selected, widget.selection.selected) ||
        oldWidget.userLocation != widget.userLocation ||
        oldWidget.userAccuracy != widget.userAccuracy ||
        oldWidget.userLocationApproximate != widget.userLocationApproximate) {
      _queueLayers();
    }
  }

  void _startWatchdog() {
    _watchdog?.cancel();
    final delay = _resources.connection.value == false && !_usingFallback
        ? const Duration(seconds: 3)
        : const Duration(seconds: 18);
    _watchdog = Timer(delay, () {
      if (!mounted || _ready) return;
      widget.controller.reportFailure(true);
      if (!_usingFallback) setState(() => _restartSurface(fallback: true));
    });
  }

  void _created(ml.MapLibreMapController native) {
    _native = native;
    widget.controller.camera.native = native;
  }

  void _loaded() {
    if (!mounted) return;
    _watchdog?.cancel();
    _selectionAnimation.stop();
    _styleLoads++;
    _atlas = null;
    _atlasInstalled = false;
    _atlasLoading = false;
    _atlasFailedAt = null;
    _mappedPlaces = null;
    _ready = true;
    _installed = false;
    _personalInstalled = false;
    _recentInstalled = false;
    _personal.reset();
    _route.reset();
    _exploration.reset();
    _shapes.reset();
    widget.controller.ready = false;
    if (!_usingFallback) widget.controller.reportFailure(false);
    _queueLayers();
  }

  void _queueLayers() {
    _dirty = true;
    if (!_ready || _queued) return;
    _queued = true;
    final generation = (_epoch, _styleLoads);
    bool current() => mounted && _ready && generation == (_epoch, _styleLoads);
    final number = context.l10n.n;
    final selfLabel = context.l10n.you;
    _work = _work
        .then((_) async {
          while (_dirty && current()) {
            _dirty = false;
            final map = _native!;
            final features = _features;
            final places = widget.places;
            final selection = widget.selection;
            final privatePlaces = widget.privatePlaces;
            final highlighted = features.places
                ? YallaMapMarkers.highlighted([
                    ...places,
                    ...privatePlaces,
                  ], selection)
                : const <Place>[];
            final showChecks = features.selectionChecks || selection.showChecks;
            if (!_installed) {
              _markers.reset();
              _shownLocation = null;
            }
            if (features.places) {
              await _markers.images(map, [
                ...places,
                ...privatePlaces,
                ...highlighted,
              ], dark: _dark);
              if (!current()) return;
            }
            if (!_installed) {
              if (features.places) {
                await YallaMapClusters.install(
                  map,
                  dark: _dark,
                  cluster: features.clustering,
                  compact: features.compactPins,
                  spriteRatio: _spriteRatio,
                );
                await _markers.install(
                  map,
                  dark: _dark,
                  showChecks: showChecks,
                  allowOverlap: features.allowPinOverlap,
                  compactVenues: features.compactPins,
                  spriteRatio: _spriteRatio,
                );
              }
              if (features.userLocation) {
                await map.addGeoJsonSource('yalla-user', {
                  'type': 'FeatureCollection',
                  'features': [],
                });
                await map.addFillLayer(
                  'yalla-user',
                  'yalla-user-accuracy',
                  const ml.FillLayerProperties(
                    fillColor: '#347CFA',
                    fillOpacity: .14,
                    fillOutlineColor: '#4379CC',
                  ),
                  filter: [
                    '==',
                    ['geometry-type'],
                    'Polygon',
                  ],
                  enableInteraction: false,
                );
                for (final (id, size, opacity) in [
                  ('halo', 23.0, .13),
                  ('ring', 15.0, .24),
                  ('dot', 7.0, 1.0),
                ]) {
                  await map.addCircleLayer(
                    'yalla-user',
                    'yalla-user-$id',
                    ml.CircleLayerProperties(
                      circleRadius: size,
                      circleColor: [
                        'case',
                        ['get', 'approximate'],
                        '#7B90B5',
                        '#3B87FF',
                      ],
                      circleOpacity: opacity,
                      circleStrokeWidth: id == 'dot' ? 2.5 : 0,
                      circleStrokeColor: '#F5F3FF',
                    ),
                    filter: [
                      '==',
                      ['geometry-type'],
                      'Point',
                    ],
                    enableInteraction: false,
                  );
                }
              }
              if (!current()) return;
              if (_initialization?.isRunning == true) {
                _initialization!.stop();
                debugPrint(
                  'Map initialization ${_initialization.elapsedMilliseconds} ms',
                );
              }
              _installed = true;
              if (features.reachabilityOverlay && widget.reachability != null) {
                _queueExploration();
              }
              if (features.places && widget.pinEntrance != null) {
                _queueEntrance();
              }
              widget.controller.attach(this);
              _settled();
            }
            if (!current()) return;
            if ((features.landmarks || features.regions) &&
                !_atlasInstalled &&
                _atlasFailedAt != generation) {
              final atlas = _atlas;
              if (atlas != null) {
                await _installAtlas(map, atlas, features, current);
                if (!current()) return;
                if (_atlasInstalled && features.landmarks) {
                  _mappedPlaces = null;
                }
              } else if (!_atlasLoading) {
                _atlasLoading = true;
                unawaited(
                  DiscoveryAtlas.shared.then(
                    (loaded) {
                      if (!current()) return;
                      _atlas = loaded;
                      _atlasLoading = false;
                      _queueLayers();
                    },
                    onError: (Object error) {
                      if (!current()) return;
                      _atlasLoading = false;
                      _atlasFailedAt = generation;
                      if (kDebugMode) {
                        debugPrint(
                          'Discovery layer unavailable: ${error.runtimeType}',
                        );
                      }
                    },
                  ),
                );
              }
            }
            if (features.places && features.recentHighlight) {
              await _renderRecent(map, current);
              if (!current()) return;
            }
            final personal = widget.personalLocations;
            if (features.personalLocations) {
              if (!_personalInstalled && personal.isNotEmpty) {
                await _personal.install(
                  map,
                  spriteRatio: _spriteRatio,
                  dark: _dark,
                  current: current,
                  participantPins: features.participantPins,
                );
                if (!current()) return;
                _personalInstalled = true;
              }
              if (_personalInstalled) {
                await _personal.update(
                  map,
                  personal,
                  current: current,
                  colors: widget.personalLocationColors,
                  participantPins: features.participantPins,
                  selfLabel: features.participantPins ? selfLabel : null,
                );
                if (!current()) return;
                if (features.places) {
                  await _markers.setPersonalOverlaps(map, {
                    for (final place in [...places, ...highlighted])
                      if (YallaMapMarkers.validPoint(place) &&
                          personal.any(
                            (marker) =>
                                marker.catalogPlaceId == place.id &&
                                PersonalLocationMapLayer.overlaps(
                                  marker.point,
                                  LatLng(place.latitude!, place.longitude!),
                                ),
                          ))
                        place.id,
                  });
                  if (!current()) return;
                }
              }
            }
            if (features.routeOverlay) {
              await _route.render(
                map,
                widget.personalRoute,
                dark: _dark,
                current: current,
              );
              if (!current()) return;
            }
            if (features.polygons) {
              await _shapes.render(
                map,
                polygons: widget.polygons,
                circles: widget.circles,
                belowLayerId: features.places ? YallaMapMarkers.pins : null,
                current: current,
              );
              if (!current()) return;
            }
            if (features.places) {
              if (!identical(privatePlaces, _mappedPrivate) ||
                  _privateLanguage != _language) {
                _mappedPrivate = privatePlaces;
                _privateLanguage = _language;
                _privateData = YallaMapMarkers.collection(
                  privatePlaces,
                  language: _language,
                );
                _privateKey = jsonEncode(_privateData);
              }
              final recent = widget.recentPlaces;
              final hideAtlasLandmarks =
                  _atlasInstalled &&
                  features.landmarks &&
                  widget.pinEntrance == null;
              if (!identical(places, _mappedPlaces) ||
                  !identical(recent, _mappedRecent) ||
                  !mapEquals(widget.placeLabelPrefixes, _mappedPrefixes) ||
                  _language != _mappedLanguage) {
                _mappedPlaces = places;
                _mappedRecent = recent;
                _mappedPrefixes = widget.placeLabelPrefixes;
                _mappedLanguage = _language;
                _mappedData = YallaMapMarkers.collection(
                  !hideAtlasLandmarks || _atlas == null
                      ? places
                      : places.where(
                          (p) => !_atlas!.landmarks.containsKey(p.id),
                        ),
                  language: _language,
                  labelPrefixes: widget.placeLabelPrefixes,
                  recentIds: recent.map((place) => place.id).toSet(),
                );
                _mappedKey = jsonEncode(_mappedData);
              }
              final data = _mappedData!;
              final selected = YallaMapMarkers.collection(
                highlighted,
                language: _language,
                includeUnavailable: showChecks,
                labelPrefixes: widget.placeLabelPrefixes,
              );
              final custom = <String, dynamic>{
                'type': 'FeatureCollection',
                'features': [
                  for (final (index, place) in selection.selected.indexed)
                    if (place.id.isEmpty && YallaMapMarkers.validPoint(place))
                      {
                        'type': 'Feature',
                        'id': index,
                        'geometry': {
                          'type': 'Point',
                          'coordinates': [place.longitude, place.latitude],
                        },
                        'properties': {
                          'custom_index': index,
                          'name': place.displayName(_language),
                          if (selection.mode == YallaMapSelectionMode.multiple)
                            'selection_order': number(index + 1),
                        },
                      },
                ],
              };
              final markerTimer = kDebugMode || widget.onMarkerUpdate != null
                  ? (Stopwatch()..start())
                  : null;
              final markersChanged = await _markers.update(
                map,
                dataKey: _mappedKey!,
                privateKey: _privateKey!,
                privateData: _privateData!,
                data: data,
                custom: custom,
                customKey: jsonEncode(custom),
              );
              if (!current()) return;
              if (markersChanged && markerTimer != null) {
                widget.onMarkerUpdate?.call(
                  markerTimer.elapsed,
                  places.length + privatePlaces.length,
                );
              }
              final startAnimation = await _markers.updateSelection(
                map,
                selected,
                animate: !widget.controller.camera.reduceMotion,
                progress: AppMotion.settle.transform(_selectionAnimation.value),
              );
              if (startAnimation && current()) {
                _selectionAnimation.forward(from: 0);
              }
              if (!current()) return;
              if (kDebugMode) {
                debugPrint(
                  'Map layers ${markerTimer!.elapsedMilliseconds} ms displayed=${places.length + privatePlaces.length}',
                );
              }
            }
            if (features.userLocation) {
              final location = (
                widget.userLocation ?? _locationFix?.point,
                widget.userLocation == null
                    ? _locationFix?.accuracy
                    : widget.userAccuracy,
                widget.userLocationApproximate,
              );
              if (_shownLocation != location) {
                await map.setGeoJsonSource(
                  'yalla-user',
                  _locationData(location),
                );
                _shownLocation = location;
              }
            }
          }
        })
        .catchError((Object error) {
          if (current()) widget.controller.reportFailure(true);
        })
        .whenComplete(() {
          _queued = false;
          if (_dirty && mounted && _ready) _queueLayers();
        });
  }

  void _queueExploration() {
    _explorationDirty = true;
    final generation = (_epoch, _styleLoads);
    if (!_ready ||
        !_installed ||
        !_features.reachabilityOverlay ||
        _explorationQueued ||
        _explorationFailedAt == generation) {
      return;
    }
    _explorationQueued = true;
    bool current() => mounted && _ready && generation == (_epoch, _styleLoads);
    _work = _work
        .then((_) async {
          if (!current()) return;
          _explorationDirty = false;
          await _exploration.render(
            _native!,
            () => widget.reachability?.value,
            below: YallaMapMarkers.pins,
            dark: _dark,
            current: current,
          );
        })
        .catchError((Object error, StackTrace stack) {
          if (kDebugMode) {
            debugPrint(
              '[SmartMeetupRoads] ReachabilityMapLayer error: '
              '${error.runtimeType}: $error\n$stack',
            );
          }
          // An optional overlay must not fail the map or place interaction.
          if (current()) _explorationFailedAt = generation;
        })
        .whenComplete(() {
          _explorationQueued = false;
          if (mounted && _explorationDirty) _queueExploration();
        });
  }

  void _queueEntrance() {
    _entranceDirty = true;
    final generation = (_epoch, _styleLoads);
    if (!_ready ||
        !_installed ||
        !_features.places ||
        _entranceQueued ||
        _entranceFailedAt == generation) {
      return;
    }
    _entranceQueued = true;
    bool current() => mounted && _ready && generation == (_epoch, _styleLoads);
    _work = _work
        .then((_) async {
          if (!current()) return;
          _entranceDirty = false;
          await _markers.entranceFrame(
            _native!,
            widget.pinEntrance?.value ?? const {},
          );
        })
        .catchError((Object error) {
          if (current()) _entranceFailedAt = generation;
        })
        .whenComplete(() {
          _entranceQueued = false;
          if (mounted && _entranceDirty) _queueEntrance();
        });
  }

  Future<void> _renderRecent(
    ml.MapLibreMapController map,
    bool Function() current,
  ) async {
    if (_recentInstalled || widget.recentPlaces.isEmpty) return;
    await map.addCircleLayer(
      YallaMapClusters.source,
      'yalla-recent-halo',
      ml.CircleLayerProperties(
        circleRadius: 13 * YallaMapStyle.pinScale,
        circleColor: _dark ? '#C4B5FD' : '#7C3AED',
        circleOpacity: .22,
        circleStrokeColor: _dark ? '#DDD6FE' : '#6D28D9',
        circleStrokeWidth: 1.5 * YallaMapStyle.pinScale,
      ),
      filter: [
        'all',
        [
          '!',
          ['has', 'point_count'],
        ],
        ['has', 'recent'],
      ],
      belowLayerId: YallaMapMarkers.pins,
      enableInteraction: false,
    );
    if (current()) _recentInstalled = true;
  }

  Map<String, dynamic> _locationData((LatLng?, double?, bool) data) {
    final (point, accuracy, approximate) = data;
    final ring = [
      if (point != null &&
          accuracy != null &&
          accuracy.isFinite &&
          accuracy > 0 &&
          accuracy <= 5000)
        for (var i = 0; i <= 48; i++)
          const Distance().offset(point, accuracy, (i % 48) * 360 / 48),
    ];
    return {
      'type': 'FeatureCollection',
      'features': [
        if (ring.isNotEmpty &&
            ring.every(
              (p) =>
                  (p.longitude - point!.longitude).abs() < 180 &&
                  p.latitude.abs() <= 85.051129,
            ))
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [
                  for (final p in ring) [p.longitude, p.latitude],
                ],
              ],
            },
            'properties': <String, dynamic>{},
          },
        if (point != null)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [point.longitude, point.latitude],
            },
            'properties': {'approximate': approximate},
          },
      ],
    };
  }

  void _animationFrame() {
    final value = _selectionAnimation.value;
    if (!_ready ||
        !_installed ||
        _animating ||
        value == 0 ||
        (value < 1 &&
            DateTime.now().difference(_lastFrame).inMilliseconds < 30)) {
      return;
    }
    _animating = true;
    final generation = (_epoch, _styleLoads);
    var progress = value;
    _work = _work
        .then((_) async {
          if (mounted &&
              _ready &&
              _installed &&
              generation == (_epoch, _styleLoads)) {
            progress = _selectionAnimation.value;
            _lastFrame = DateTime.now();
            await _markers.selectionFrame(
              _native!,
              AppMotion.settle.transform(progress),
            );
          }
        })
        .catchError((Object _) {})
        .whenComplete(() {
          _animating = false;
          // Always commit the last frame, even if the previous write was busy.
          if (mounted &&
              generation == (_epoch, _styleLoads) &&
              progress < 1 &&
              _selectionAnimation.isCompleted) {
            _animationFrame();
          }
        });
  }

  void _moving(ml.CameraPosition position) {
    _cameraRevision++;
    widget.controller.updateCameraPosition(position);
    _idle?.cancel();
    if (_pointers.isNotEmpty &&
        widget.onMovingBounds != null &&
        !_readingBounds &&
        _movingTimer?.isActive != true) {
      final epoch = _epoch;
      _movingTimer = Timer(const Duration(milliseconds: 160), () async {
        if (!mounted || epoch != _epoch || _pointers.isEmpty || !_active)
          return;
        _readingBounds = true;
        try {
          final box = await _native?.getVisibleRegion();
          if (box == null || !mounted || epoch != _epoch || _pointers.isEmpty)
            return;
          final sw = box.southwest, ne = box.northeast;
          widget.onMovingBounds?.call(
            [sw.longitude, sw.latitude, ne.longitude, ne.latitude].join(','),
          );
        } catch (_) {
          /* Final idle bounds will retry. */
        } finally {
          _readingBounds = false;
        }
      });
    }
    if (_pointers.isNotEmpty && !_userMoving) {
      _userMoving = true;
      widget.onUserMove?.call();
    }
  }

  void _settled() {
    _idle?.cancel();
    _idle = Timer(widget.idleDebounce, () => unawaited(_publishViewport()));
  }

  void _endTouch(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.isNotEmpty) return;
    widget.onMapTouchChanged?.call(false);
    _settled();
  }

  Future<void> _publishViewport() async {
    final native = _native;
    if (!mounted ||
        !_ready ||
        !_active ||
        native == null ||
        _pointers.isNotEmpty) {
      return;
    }
    final epoch = _epoch;
    final revision = _cameraRevision;
    try {
      final size = context.size;
      final box =
          widget.onBoundsChanged == null && widget.onViewportChanged == null
          ? null
          : await native.getVisibleRegion();
      final point = size == null
          ? native.cameraPosition!.target
          : await native.toLatLng(
              math.Point(
                size.width / 2,
                (size.height +
                        widget.controller.selectionTop -
                        widget.controller.selectionBottom) /
                    2,
              ),
            );
      if (!mounted || epoch != _epoch || revision != _cameraRevision) return;
      final location = LatLng(point.latitude, point.longitude);
      widget.controller.selectionPoint = location;
      widget.onSelectionSettled?.call(location);
      if (_userMoving) {
        _userMoving = false;
        widget.onUserIdle?.call(location);
      }
      // Use exact native bounds, including wrapped viewports.
      if (box == null) return;
      double longitude(double value) =>
          value >= -180 && value <= 180 ? value : (value + 180) % 360 - 180;
      final world =
          (box.northeast.longitude - box.southwest.longitude).abs() >= 360;
      final west = world ? -180.0 : longitude(box.southwest.longitude);
      final east = world ? 180.0 : longitude(box.northeast.longitude);
      final south = box.southwest.latitude.clamp(-90, 90);
      final north = box.northeast.latitude.clamp(-90, 90);
      if (west != east && south < north && !(west == 180 && east == -180)) {
        final bounds = [west, south, east, north].join(',');
        widget.onBoundsChanged?.call(bounds);
        if (widget.controller.camera.position ?? native.cameraPosition
            case final position?) {
          widget.onViewportChanged?.call(bounds, position);
        }
      }
    } catch (_) {
      if (mounted && epoch == _epoch) widget.controller.reportFailure(true);
    }
  }

  Future<void> _tap(math.Point<double> screen, ml.LatLng coordinates) async {
    if (!_installed) return;
    final features = _features;
    final native = _native!;
    final generation = (_epoch, _styleLoads);
    bool current() =>
        mounted && _installed && generation == (_epoch, _styleLoads);
    try {
      final layers = [
        if (features.personalLocations &&
            _personalInstalled &&
            widget.personalLocations.isNotEmpty)
          PersonalLocationMapLayer.symbols,
        if (features.places) ...[
          YallaMapMarkers.selectedPins,
          YallaMapMarkers.pins,
          YallaMapMarkers.privatePins,
          YallaMapMarkers.customPoints,
          YallaMapMarkers.customOrder,
          if (features.clustering) YallaMapClusters.pins,
        ],
        if (_atlasInstalled && features.interactive) ...[
          if (features.landmarks) ...[LandmarkLayer.icons, LandmarkLayer.names],
          if (features.regions && widget.onRegion != null) ...[
            if (_nativeLabels) ...['districts', 'cities'],
            for (final kind in LandmarkLayer.levels.keys)
              '${LandmarkLayer.regions}-$kind',
          ],
        ],
      ];
      final tapped = layers.isEmpty
          ? const <dynamic>[]
          : await native.queryRenderedFeatures(screen, layers, null);
      if (!current()) return;
      final hitFeatures = tapped.isNotEmpty || layers.isEmpty
          ? tapped
          : await native.queryRenderedFeaturesInRect(
              Rect.fromCenter(
                center: Offset(screen.x, screen.y),
                width: 48 * _spriteRatio,
                height: 48 * _spriteRatio,
              ),
              layers,
              null,
            );
      if (!current()) return;
      final sites = <String, Landmark>{};
      // A regular cluster can coincide with a tiny illustrated hit target.
      // Prefer the actual artwork while keeping explicit selections first.
      if (features.landmarks && _atlas != null) {
        for (final feature in hitFeatures.whereType<Map>()) {
          final props = feature['properties'];
          if (props is! Map) continue;
          if (_atlas?.landmarks[props['landmark']] case final Landmark site) {
            sites[site.id] = site;
          }
        }
      }
      AtlasRegion? region;
      final atlas = _atlas;
      for (final feature in hitFeatures.whereType<Map>()) {
        final properties = feature['properties'];
        if (properties is! Map) continue;
        if (atlas != null && features.regions) {
          region ??= atlas.regions[properties['region']];
          if (widget.onRegion != null && properties['class'] != null) {
            region ??= atlas.nativeMatch(
              properties,
              LatLng(coordinates.latitude, coordinates.longitude),
            );
          }
        }
        if (properties['personal_key'] case final String key) {
          final marker = widget.personalLocations
              .where((marker) => marker.key == key)
              .firstOrNull;
          if (marker != null) {
            final catalogPlace = marker.catalogPlaceId == null
                ? null
                : [...widget.places, ...widget.selection.selected]
                      .where((place) => place.id == marker.catalogPlaceId)
                      .firstOrNull;
            widget.onPersonalLocationTap?.call(key, catalogPlace);
            return;
          }
          continue;
        }
        if (properties['cluster_id'] case final num clusterId) {
          if (sites.isNotEmpty) continue;
          final geometry = feature['geometry'];
          final center = geometry is Map ? geometry['coordinates'] : null;
          if (center case [final num lng, final num lat, ...]) {
            final revision = _cameraRevision;
            final zoom = await native.getClusterExpansionZoom(
              YallaMapClusters.source,
              clusterId.toInt(),
            );
            if (!current() || revision != _cameraRevision) {
              return;
            }
            if (zoom > 0) {
              widget.controller.focusSelection(
                LatLng(lat.toDouble(), lng.toDouble()),
                zoom: math.max(
                  zoom.toDouble(),
                  widget.controller.camera.position?.zoom ?? 0,
                ),
              );
            }
          }
          return;
        }
        if (properties['custom_index'] case final num index) {
          if (index.toInt() >= 0 &&
              index.toInt() < widget.selection.selected.length) {
            widget.onPlaceTap?.call(widget.selection.selected[index.toInt()]);
          }
          return;
        }
        final id = properties['place_id'];
        if (id == null) continue;
        // A venue beneath the artwork must not steal a landmark tap.
        // Keep unrelated selected destinations and personal markers usable.
        if (widget.onLandmark != null &&
            sites.isNotEmpty &&
            (sites.containsKey(id) ||
                !widget.selection.selected.any((p) => p.id == id))) {
          continue;
        }
        for (final list in [
          widget.privatePlaces,
          widget.places,
          widget.selection.selected,
          [?widget.selection.focusedPlace],
        ]) {
          final place = list.where((p) => p.id == id).firstOrNull;
          if (place != null) {
            widget.onPlaceTap?.call(place);
            return;
          }
        }
      }
      if (mounted && atlas != null && sites.isNotEmpty) {
        final site = sites.length == 1
            ? sites.values.single
            : await chooseLandmark(context, atlas, sites.values);
        if (!current() || site == null || !mounted) return;
        final existing = widget.places
            .where((p) => p.id == site.placeId)
            .firstOrNull;
        if (widget.onLandmark case final open?) {
          open(atlas, site);
        } else if (existing != null && widget.onPlaceTap != null) {
          widget.onPlaceTap!(existing);
        } else {
          unawaited(
            showLandmark(
              context,
              atlas,
              site,
              origin: widget.userLocation ?? _locationFix?.point,
              point: widget.onReferencePoint,
            ),
          );
        }
        return;
      }
      if (atlas != null &&
          region != null &&
          features.regions &&
          widget.onRegion != null) {
        widget.onRegion!(atlas, region);
        return;
      }
      widget.onTap?.call(LatLng(coordinates.latitude, coordinates.longitude));
    } catch (_) {
      if (current()) widget.controller.reportFailure(true);
    }
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    final fix = await const MapLocation().locateFix(requestPermission: true);
    if (!mounted) return;
    setState(() {
      _locating = false;
      _locationFix = fix.point == null ? null : fix;
    });
    _queueLayers();
    if (fix.point case final point?) {
      final onLocationFound = widget.onLocationFound;
      if (onLocationFound != null) {
        onLocationFound(point);
      } else {
        widget.controller.focusSelection(point);
      }
      return;
    }

    final l10n = context.l10n;
    final message = switch (fix.issue) {
      MapLocationIssue.disabled => l10n.locationDisabled,
      MapLocationIssue.denied ||
      MapLocationIssue.deniedForever => l10n.locationPermissionDenied,
      _ => l10n.couldNotGetLocation,
    };
    final settings = switch (fix.issue) {
      MapLocationIssue.disabled => Geolocator.openLocationSettings,
      MapLocationIssue.deniedForever => Geolocator.openAppSettings,
      _ => null,
    };
    AppSnackBar.showError(
      message,
      actionLabel: l10n.settings,
      onAction: settings,
    );
  }

  void _retry() {
    widget.controller.reportFailure(false);
    setState(() => _restartSurface(fallback: false));
  }

  @override
  void dispose() {
    _movingTimer?.cancel();
    unawaited(_locationSubscription?.cancel());
    _locationSubscription = null;
    if (_reachabilityListening) {
      widget.reachability?.removeListener(_queueExploration);
    }
    if (_pinEntranceListening) {
      widget.pinEntrance?.removeListener(_queueEntrance);
    }
    if (_connectionListening) {
      _resources.connection.removeListener(_networkChanged);
    }
    _epoch++;
    _ready = false;
    _idle?.cancel();
    _watchdog?.cancel();
    _selectionAnimation.dispose();
    // MapLibreMap owns/disposes its native controller; never double-dispose it.
    if (identical(widget.controller.camera.native, _native)) {
      widget.controller.detach(this);
    }
    _native = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renderStyle = _renderStyle;
    if (renderStyle == null) {
      return ColoredBox(color: context.palette.surface);
    }
    final epoch = _epoch;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final safeTop = MediaQuery.paddingOf(context).top;
    final attributionTop =
        safeTop + (widget.attributionTop ?? widget.controlsTop + 112);
    final attributionMargins = math.Point(
      12 + widget.controlsEndInset,
      attributionTop,
    );
    final features = _features;
    final gesturesEnabled = features.interactive && features.gestures;
    final compassEnabled =
        gesturesEnabled && features.compass && !features.customControls;
    final key = (
      _style,
      _mapKey,
      safeTop,
      widget.controlsTop,
      attributionMargins,
      Directionality.of(context),
      features.customControls,
      gesturesEnabled,
      compassEnabled,
      widget.embeddedInScrollable,
      features.loadingIndicator,
      widget.minZoom,
      widget.maxZoom,
    );
    if (_surfaceKey != key) {
      _surfaceKey = key;
      // Selection updates GeoJSON layers without rebuilding the platform view.
      _nativeSurface = Listener(
        onPointerDown: (event) {
          if (_pointers.isEmpty) widget.onMapTouchChanged?.call(true);
          _pointers.add(event.pointer);
          _idle?.cancel();
        },
        onPointerUp: (event) => _endTouch(event.pointer),
        onPointerCancel: (event) => _endTouch(event.pointer),
        child: ml.MapLibreMap(
          key: ValueKey((_mapKey, _style)),
          styleString: renderStyle,
          initialCameraPosition:
              widget.controller.camera.position ??
              ml.CameraPosition(
                target: ml.LatLng(
                  widget.center.latitude,
                  widget.center.longitude,
                ),
                zoom: widget.zoom,
              ),
          onMapCreated: (map) {
            if (epoch == _epoch) _created(map);
          },
          onStyleLoadedCallback: () {
            if (epoch == _epoch) _loaded();
          },
          onCameraMove: (position) {
            if (epoch == _epoch) _moving(position);
          },
          onCameraIdle: () {
            if (epoch == _epoch) _settled();
          },
          onMapClick: (screen, point) {
            if (epoch == _epoch) unawaited(_tap(screen, point));
          },
          trackCameraPosition: true,
          gestureRecognizers: widget.embeddedInScrollable && gesturesEnabled
              ? <Factory<OneSequenceGestureRecognizer>>{
                  Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
                }
              : const <Factory<OneSequenceGestureRecognizer>>{},
          featureTapsTriggersMapClick: gesturesEnabled,
          scrollGesturesEnabled: gesturesEnabled,
          zoomGesturesEnabled: gesturesEnabled,
          rotateGesturesEnabled: gesturesEnabled,
          tiltGesturesEnabled: gesturesEnabled,
          doubleClickZoomEnabled: gesturesEnabled,
          dragEnabled: gesturesEnabled,
          myLocationEnabled: false,
          minMaxZoomPreference: ml.MinMaxZoomPreference(
            widget.minZoom,
            widget.maxZoom,
          ),
          compassEnabled: compassEnabled,
          attributionButtonPosition: rtl
              ? ml.AttributionButtonPosition.topLeft
              : ml.AttributionButtonPosition.topRight,
          attributionButtonMargins: attributionMargins,
          compassViewPosition: ml.CompassViewPosition.topRight,
          compassViewMargins: math.Point(
            12,
            MediaQuery.paddingOf(context).top + widget.controlsTop + 56,
          ),
        ),
      );
    }
    widget.controller.selectionBottom = widget.selectionBottom;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(ignoring: !gesturesEnabled, child: _nativeSurface),
        if (features.loadingIndicator || widget.loadingBuilder != null)
          AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              if (!widget.controller.loading) return const SizedBox.shrink();
              if (widget.loadingBuilder case final builder?) {
                return builder(context);
              }
              return const Center(
                child: SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              );
            },
          ),
        if (widget.errorBuilder != null)
          AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) => widget.controller.failed
                ? widget.errorBuilder!(context)
                : const SizedBox.shrink(),
          ),
        if (widget.isEmpty && widget.emptyBuilder != null)
          widget.emptyBuilder!(context),
        if (features.offlineStatusBanner || widget.errorBuilder == null)
          MapBasemapStatus(
            controller: widget.controller,
            offline: () =>
                features.offlineStatusBanner &&
                _resources.connection.value == false,
            top: widget.attributionTop == null
                ? attributionTop
                : attributionTop + 36,
            endInset: widget.controlsEndInset,
          ),
        if (features.zoomControls)
          PositionedDirectional(
            end: 12 + widget.controlsEndInset,
            bottom: math.max(12, widget.selectionBottom + 12),
            child: _MapZoomControls(
              onZoomIn: () => widget.controller.zoomBy(1),
              onZoomOut: () => widget.controller.zoomBy(-1),
            ),
          ),
        if (features.scaleIndicator)
          PositionedDirectional(
            start: 12,
            bottom: math.max(12, widget.selectionBottom + 12),
            child: _MapScaleIndicator(
              position: widget.controller.cameraPosition,
            ),
          ),
        if (features.locationButton)
          PositionedDirectional(
            end: 12 + widget.controlsEndInset,
            top:
                MediaQuery.paddingOf(context).top +
                math.max(8, widget.controlsTop),
            child: MapCurrentLocationButton(
              onPressed: _locate,
              busy: _locating,
            ),
          ),
      ],
    );
  }
}

class _MapZoomControls extends StatelessWidget {
  const _MapZoomControls({required this.onZoomIn, required this.onZoomOut});

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      elevation: 2,
      shadowColor: palette.shadow,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.l10n.setupZoomIn,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            color: palette.brandStrong,
            onPressed: onZoomIn,
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: context.l10n.setupZoomOut,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            color: palette.brandStrong,
            onPressed: onZoomOut,
            icon: const Icon(Icons.remove),
          ),
        ],
      ),
    );
  }
}

class _MapScaleIndicator extends StatelessWidget {
  const _MapScaleIndicator({required this.position});

  final ValueListenable<ml.CameraPosition?> position;

  static String _formatDistance(double meters) {
    if (meters >= 1000) {
      final km = meters / 1000;
      return km >= 10 ? '${km.round()} km' : '${km.toStringAsFixed(1)} km';
    }
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return IgnorePointer(
      child: ValueListenableBuilder<ml.CameraPosition?>(
        valueListenable: position,
        builder: (context, camera, _) {
          if (camera == null) return const SizedBox.shrink();
          final latRad = camera.target.latitude * math.pi / 180;
          final metersPerPixel =
              156543.03392 * math.cos(latRad) / math.pow(2, camera.zoom);
          const barWidth = 64.0;
          final rawMeters = (metersPerPixel * barWidth).clamp(1.0, 5000000.0);
          return DecoratedBox(
            decoration: BoxDecoration(
              color: palette.surface.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatDistance(rawMeters),
                    style: context.texts.labelSmall?.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    width: barWidth,
                    height: 3,
                    decoration: BoxDecoration(
                      color: palette.textPrimary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
