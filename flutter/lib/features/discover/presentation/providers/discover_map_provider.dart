import 'dart:async';
import 'dart:math' as math;

import 'package:yalla_5roga/core/maps/discovery_atlas.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_card_pager.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_results_state.dart';

/// Maintains Discover state while the shell keeps the map mounted.
class DiscoverMapProvider extends PlaceCatalogProvider {
  DiscoverMapProvider(
    super.repository, {
    required this.location,
    this.preferences,
    this.preferenceKey = 'discover.map',
    this.paging = const DiscoverPagingConfig(),
  }) : _pager = DiscoverCardPager(paging),
       super(
         searchAcrossBounds: true,
         maxPlaces: 160,
         retainCatalogOnChange: true,
       ) {
    filters = const PlaceFilters(compact: true);
    mapController.addListener(_mapStateChanged);
    catalogInstallation = installationControl?.currentCatalogInstallation;
    _installationListener = _local?.catalogInstallation.listen((progress) {
      if (!_alive) return;
      final phaseChanged = catalogInstallation?.phase != progress?.phase;
      catalogInstallation = progress;
      if (phaseChanged) notifyListeners();
    });
  }

  void _mapStateChanged() {
    // A basemap failure must not prevent cached database cards from loading.
    if (!mapController.failed || hasQueried) return;
    _seedBounds();
  }

  void _seedBounds() {
    setBounds(_initialBounds(), zoom: mapController.camera.position?.zoom);
  }

  String _initialBounds() {
    final camera = mapController.camera.position;
    final lat =
        (camera?.target.latitude ??
                userLocation?.latitude ??
                cairoMapCenter.latitude)
            .clamp(-85, 85);
    final lng =
        camera?.target.longitude ??
        userLocation?.longitude ??
        cairoMapCenter.longitude;
    double wrap(double value) => (value + 180) % 360 - 180;
    return [
      wrap(lng - .15),
      (lat - .15).clamp(-85, 85),
      wrap(lng + .15),
      (lat + .15).clamp(-85, 85),
    ].map((coordinate) => coordinate.toStringAsFixed(4)).join(',');
  }

  DiscoverLocalCatalog? get _local => repository is DiscoverLocalCatalog
      ? repository as DiscoverLocalCatalog
      : null;
  DiscoverViewportCatalog? get _browse => repository is DiscoverViewportCatalog
      ? repository as DiscoverViewportCatalog
      : null;
  CatalogInstallationControl? get installationControl =>
      repository is CatalogInstallationControl
      ? repository as CatalogInstallationControl
      : null;

  final _diagnostics = RequestDiagnostics.instance;
  CatalogCoverage? _coverage;
  StreamSubscription<CatalogInstallationProgress?>? _installationListener;
  CatalogInstallationProgress? catalogInstallation;
  Future<void>? _synchronization;
  Timer? _scheduledQuery;
  Completer<void>? _localCancellation;
  PlaceFilters? _runningFilters;
  int _queryEpoch = 0;
  bool _measuringFrames = false;
  Stopwatch? _startup;
  DiscoverViewport? _queriedViewport;
  int? _queriedLimit;
  bool _limited = false, _savedOnly = false;
  NearbyDiscovery? get _nearby {
    final source = repository;
    return source is NearbyDiscovery &&
            (source as NearbyDiscovery).nearbyEnabled
        ? source as NearbyDiscovery
        : null;
  }

  bool get canListSaved => _nearby != null && !privateOnly;
  bool get savedOnly => _savedOnly;

  Future<List<SuggestedPlace>> savedPage(int offset) async {
    final source = _local;
    if (source == null || !canListSaved) return [];
    final result = await source.localPlaces(
      PlaceFilters(search: filters.search),
      offset: offset,
      limit: 51,
    );
    return result.places;
  }

  void movingViewport(String bounds) {
    if (_nearby == null ||
        privateOnly ||
        filters.search.isNotEmpty ||
        filters.hasGeography) {
      return;
    }
    _setBounds(
      bounds,
      zoom: mapController.camera.position?.zoom,
      debounced: true,
    );
  }

  int _markerLimit = 192;
  double _zoom = 13;
  int? _framedSearchEpoch;
  int _regionMoveSnapshot = 0;
  List<SuggestedPlace>? _localPage;
  final DiscoverPagingConfig paging;
  final DiscoverCardPager _pager;
  bool _usingPager = false;
  int _centeredIndex = 0;
  int selectionRequest = 0;
  SuggestedPlace? _selectedCard, _externalCard;
  int? _externalIndex;
  // Keep an explicit Home selection visible through filtered catalog refreshes.
  SuggestedPlace? _homePlace;
  Listenable get cardChanges => _pager;
  int get cardGeneration => _pager.generation;
  int get cardStartIndex => _centeredIndex;
  int get cachedCardCount => _usingPager ? _pager.cachedCards : cardCount;
  bool get cardPageFailed => _usingPager && _pager.failed;
  int get cardCount => _usingPager
      ? (_pager.length == 0 && _externalCard != null ? 1 : _pager.length)
      : _legacyCards.length;
  List<SuggestedPlace> get _legacyCards => _withHomePlace(places);
  SuggestedPlace? cardAt(int index) {
    if (index < 0 || index >= cardCount) return null;
    if (!_usingPager) return _legacyCards[index];
    if (_externalIndex == index) return _externalCard;
    final place = _pager.at(index);
    final externalIndex = _externalIndex;
    // Once the pinned venue is paginated, keep the two displayed slots unique.
    return place != null &&
            place.id == _externalCard?.id &&
            externalIndex != null
        ? _pager.at(externalIndex)
        : place;
  }

  int cardIndexOf(String? id) {
    if (id == null) return -1;
    if (!_usingPager) return _legacyCards.indexWhere((item) => item.id == id);
    final external = _externalIndex;
    if (external == null) return _pager.indexOf(id);
    if (_externalCard?.id == id) return external;
    if (_pager.at(external)?.id == id) return _pager.indexOf(_externalCard?.id);
    return _pager.indexOf(id);
  }

  void ensureCards(int index, {bool retry = false}) {
    if (!_alive) return;
    _centeredIndex = index;
    final source = _browse;
    if (_usingPager && source != null) {
      unawaited(_pager.ensure(source, index, retry: retry));
    } else if (hasMore && index >= cardCount - paging.prefetch && !loading) {
      unawaited(load(more: true));
    }
  }

  bool isOutsideViewport(SuggestedPlace place) {
    final visible = DiscoverViewport.parse(_visibleBounds ?? '');
    return visible != null &&
        place.latitude != null &&
        place.longitude != null &&
        !visible.containsPoint(place.latitude, place.longitude);
  }

  List<SuggestedPlace> get markerPlaces => _withHomePlace(_localPage ?? places);
  bool get catalogComplete => _coverage?.complete ?? false;
  bool get catalogSynchronizing => _synchronization != null;
  bool get hasLocalCatalog => _coverage?.hasCatalog ?? false;
  double? get activeDistanceKm =>
      filters.latitude == null ? null : filters.radiusKm;
  List<CatalogDefinition> categoryGroups = const [], brands = const [];
  Future<void>? _facets;

  Future<void> activate() async {
    _startup ??= Stopwatch()..start();
    if (RequestDiagnostics.enabled && !_measuringFrames) {
      _measuringFrames = true;
      SchedulerBinding.instance.addTimingsCallback(_recordFrames);
    }
    final previous = _coverage;
    await _readCoverage();
    if (!_alive) return;
    if (_local != null && installationControl == null) unawaited(_sync());
    if (_visibleBounds == null) _seedBounds();
    if ((_visibleBounds != null ||
            filters.search.trim().isNotEmpty ||
            filters.hasGeography) &&
        (!hasQueried || previous?.revision != _coverage?.revision)) {
      unawaited(load());
    } else if (cardCount > 0) {
      _recordStartup();
    }
    unawaited(loadDefinitions());
  }

  void deactivate() {
    if (_measuringFrames) {
      SchedulerBinding.instance.removeTimingsCallback(_recordFrames);
      _measuringFrames = false;
    }
  }

  void _recordFrames(List<FrameTiming> frames) {
    for (final frame in frames) {
      _diagnostics.recordDiscoverOperation(
        DiscoverOperation.frame,
        frame.totalSpan,
      );
    }
  }

  void _recordStartup() {
    final timer = _startup;
    if (timer == null) return;
    _startup = null;
    _diagnostics.recordDiscoverOperation(
      hasLocalCatalog
          ? DiscoverOperation.warmStartup
          : DiscoverOperation.coldStartup,
      timer.elapsed,
      items: cardCount,
      usedLocalCatalog: hasLocalCatalog,
    );
  }

  Future<void> _readCoverage() async {
    try {
      final coverage = await _local?.catalogCoverage();
      if (_alive) _coverage = coverage;
    } catch (_) {
      // The existing bounded repository remains available if the store fails.
    }
  }

  Future<void> _sync({bool force = false}) {
    final running = _synchronization;
    if (running != null) return running;
    final pending = _synchronization = _synchronize(force);
    if (_alive) notifyListeners();
    return pending;
  }

  Future<void> _synchronize(bool force) async {
    try {
      await repository.checkCatalogVersion(force: force);
      await _readCoverage();
    } catch (_) {
      // The catalog and the map can continue from the committed local data.
    } finally {
      _synchronization = null;
      if (_alive) notifyListeners();
    }
  }

  DiscoverResultsStatus? resultsStatus({required bool offline}) {
    final empty = cardCount == 0;
    final progress = catalogInstallation;
    if (offline || _savedOnly && !privateOnly) {
      if (!hasLocalCatalog && !privateOnly && empty) {
        return DiscoverResultsStatus.offlineUnavailable;
      }
      if (!catalogComplete && !privateOnly) {
        return DiscoverResultsStatus.offlinePartial;
      }
      if (error != null && empty) return DiscoverResultsStatus.failed;
      if (!loading && ratingRankingAvailable == false) {
        return DiscoverResultsStatus.offlineRatingUnavailable;
      }
      if (empty && hasQueried && !loading) {
        return DiscoverResultsStatus.offlineEmpty;
      }
      return DiscoverResultsStatus.offline;
    }
    if (!privateOnly &&
        !catalogComplete &&
        progress?.initial == true &&
        progress?.phase != CatalogInstallationPhase.ready) {
      return DiscoverResultsStatus.updating;
    }
    if (catalogSynchronizing && !privateOnly) {
      return DiscoverResultsStatus.updating;
    }
    if (error != null && empty) return DiscoverResultsStatus.failed;
    if (empty && (loading || !hasQueried)) {
      return DiscoverResultsStatus.loading;
    }
    if (!catalogComplete && !privateOnly && (_nearby == null || _limited)) {
      return DiscoverResultsStatus.partial;
    }
    if (!loading && ratingRankingAvailable == false) {
      return DiscoverResultsStatus.ratingUnavailable;
    }
    if (empty) {
      return filters.minRating == null
          ? DiscoverResultsStatus.empty
          : DiscoverResultsStatus.ratingEmpty;
    }
    return null;
  }

  @override
  void catalogDidChange() {
    _queriedViewport = null;
    unawaited(_catalogCommitted());
  }

  Future<void> _catalogCommitted() async {
    await _readCoverage();
    if (!_alive) return;
    if (_visibleBounds == null && hasLocalCatalog) _seedBounds();
    if (_browse != null &&
        !privateOnly &&
        (catalogComplete || repository is RegionalCatalog) &&
        _visibleBounds != null) {
      unawaited(load());
    }
    notifyListeners();
  }

  @override
  Future<void> loadDefinitions({bool force = false}) {
    final running = _facets;
    if (running != null) {
      return force
          ? running.then((_) => loadDefinitions(force: true))
          : running;
    }
    if (!_alive) return Future.value();
    return _facets = _loadFacets(force).whenComplete(() => _facets = null);
  }

  Future<void> _loadFacets(bool force) async {
    await super.loadDefinitions(force: force);
    if (!_alive || _local == null || !force && !hasLocalCatalog) return;
    final results = await Future.wait([
      repository.getDefinitions('category_groups', forceRefresh: force),
      repository.getDefinitions('brands', forceRefresh: force),
    ]);
    if (!_alive) return;
    results[0].fold((_) {}, (values) => categoryGroups = values);
    results[1].fold((_) {}, (values) => brands = values);
    notifyListeners();
  }

  final MapLocation location;
  final SharedPreferences? preferences;
  final String preferenceKey;
  String? _persisted;
  bool get hasSavedCamera => mapController.camera.position != null;

  void restore() {
    final raw = preferences?.getString(preferenceKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final zoom = (data['zoom'] as num).toDouble();
      final lat = (data['lat'] as num).toDouble();
      final lng = (data['lng'] as num).toDouble();
      if (zoom < 3 || zoom > 20 || lat.abs() > 85 || lng.abs() > 180) return;
      mapController.camera.position = ml.CameraPosition(
        target: ml.LatLng(lat, lng),
        zoom: zoom,
        bearing: (data['bearing'] as num).toDouble(),
      );
      // Restore only camera/bounds. Never silently restore stale filters or
      // region locks that can hide places across the visible map on launch.
      filters = const PlaceFilters(compact: true);
      searchController.clear();
      mapRegion = null;
      final bounds = data['bounds'] as String?;
      _persisted = raw;
      if (bounds != null) {
        _visibleBounds = bounds;
        _setZoomLimits(zoom);
      }
    } on FormatException {
      // Ignore malformed preferences from interrupted or older installations.
    } on TypeError {
      // A previously installed preference schema may have different fields.
    }
  }

  void viewportChanged(String bounds, ml.CameraPosition position) {
    final region = mapRegion;
    if (region != null &&
        filters.hasGeography &&
        _manualMoves > _regionMoveSnapshot) {
      final parsed = DiscoverViewport.parse(bounds);
      if (parsed != null && !_viewportOverlapsRegion(parsed, region)) {
        mapRegion = null;
        filters = filters.copyWith(geography: allCatalogGeography);
        _queriedViewport = null;
      }
    }
    // YallaMapView publishes camera idle after its own 400 ms debounce.
    _setBounds(bounds, zoom: position.zoom, debounced: true);
    _savePreferences();
  }

  bool _viewportOverlapsRegion(DiscoverViewport view, AtlasRegion region) {
    final corners = region.corners;
    if (corners.isEmpty) return false;
    var minLat = corners.first.latitude;
    var maxLat = corners.first.latitude;
    var minLng = corners.first.longitude;
    var maxLng = corners.first.longitude;
    for (final c in corners.skip(1)) {
      if (c.latitude < minLat) minLat = c.latitude;
      if (c.latitude > maxLat) maxLat = c.latitude;
      if (c.longitude < minLng) minLng = c.longitude;
      if (c.longitude > maxLng) maxLng = c.longitude;
    }
    final lat = view.centerLatitude;
    final lng = view.centerLongitude;
    return lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;
  }

  void _savePreferences() {
    final prefs = preferences;
    final camera = mapController.camera.position;
    if (prefs == null || camera == null) return;
    final raw = jsonEncode({
      'lat': camera.target.latitude,
      'lng': camera.target.longitude,
      'zoom': camera.zoom,
      'bearing': camera.bearing,
      'bounds': _visibleBounds,
    });
    if (raw == _persisted) return;
    _persisted = raw;
    unawaited(prefs.setString(preferenceKey, raw));
  }

  String? selectedPlaceId;
  LatLng? userLocation;
  double? locationAccuracy;
  bool locationApproximate = true;
  Timer? _locationExpiry;
  MapLocationIssue? locationIssue;
  int _locationEpoch = 0;
  bool locating = false;
  bool hasQueried = false;
  int _manualMoves = 0;
  bool _alive = true;
  String? _visibleBounds;

  SuggestedPlace? get selectedPlace => selectedPlaceId == null
      ? null
      : _selectedCard ??
            places.where((p) => p.id == selectedPlaceId).firstOrNull ??
            _homePlace;

  SuggestedPlace? get focusedMapPlace => selectedPlace;

  List<SuggestedPlace> _withHomePlace(List<SuggestedPlace> results) {
    final place = _homePlace;
    if (place == null || results.any((item) => item.id == place.id)) {
      return results;
    }
    return [place, ...results];
  }

  AtlasRegion? mapRegion;
  void explore(DiscoveryAtlas atlas, AtlasRegion area) {
    final governorate = area.governorate ? area : atlas.regions[area.parent];
    if (governorate == null) return;
    _manualMoves++;
    _regionMoveSnapshot = _manualMoves;
    mapRegion = area;
    privateOnly = false;
    mapController.fit(
      area.corners,
      padding: EdgeInsets.fromLTRB(
        28,
        mapController.selectionTop + 20,
        28,
        mapController.selectionBottom + 20,
      ),
    );
    unawaited(
      update(
        filters.copyWith(
          search: '',
          clearBrand: true,
          clearLocation: true,
          geography: (
            countryId: governorate.parent,
            governorateId: governorate.id,
            areaId: area.governorate ? null : area.id,
          ),
        ),
      ),
    );
  }

  void revealHomePlace(SuggestedPlace place) {
    // A location fix started on an earlier visit must not override this focus.
    _manualMoves++;
    _homePlace = place;
    _focusPlace(place, moveCamera: true);
  }

  void revealPlace(SuggestedPlace place) {
    _homePlace = place;
    _focusPlace(place, moveCamera: isOutsideViewport(place));
  }

  void revealBranch(SuggestedPlace place) => revealPlace(place);

  Future<void> toggleMarker(SuggestedPlace place) async {
    if (selectedPlaceId == place.id) {
      clearSelection();
      return;
    }
    final query = _queryEpoch;
    final request = ++selectionRequest;
    final index = cardIndexOf(place.id);
    var card = cardAt(index);
    final source = catalogComplete ? _browse : null;
    if (card == null && source != null && !place.id.startsWith('private:')) {
      try {
        card = await source.browseCard(place.id);
      } catch (_) {
        // The pin still carries enough data to display a selectable card.
      }
    }
    if (!_alive || query != _queryEpoch || request != selectionRequest) return;
    final selected = card ?? place;
    if (!_usingPager && index < 0) {
      places = [selected, ...places];
    }
    _homePlace = !_usingPager && source != null ? selected : null;
    _focusPlace(selected);
  }

  void clearSelection() {
    selectionRequest++;
    if (selectedPlaceId == null) return;
    _homePlace = null;
    _selectedCard = _externalCard = null;
    _externalIndex = null;
    selectedPlaceId = null;
    notifyListeners();
  }

  void select(SuggestedPlace place) {
    _homePlace = place;
    _focusPlace(place, moveCamera: true, preserveSearch: true);
  }

  void selectFromScroll(int index) {
    final place = _usingPager && index != _externalIndex
        ? _pager.at(index)
        : cardAt(index);
    if (place == null || selectedPlaceId == place.id) return;
    selectionRequest++;
    _homePlace = null;
    _externalCard = null;
    _externalIndex = null;
    _selectedCard = place;
    selectedPlaceId = place.id;
    notifyListeners();
  }

  void _focusPlace(
    SuggestedPlace place, {
    bool moveCamera = false,
    bool preserveSearch = false,
  }) {
    selectionRequest++;
    if (_usingPager) {
      _externalCard = null;
      _externalIndex = null;
      if (_pager.indexOf(place.id) < 0) {
        _externalCard = place;
        _externalIndex = _centeredIndex.clamp(
          0,
          _pager.length > 0 ? _pager.length - 1 : 0,
        );
      }
    }
    _selectedCard = place;
    selectedPlaceId = place.id;
    notifyListeners();
    if (moveCamera && place.latitude != null && place.longitude != null) {
      _manualMoves++;
      if (!preserveSearch &&
          _nearby != null &&
          filters.search.trim().isNotEmpty) {
        _homePlace = place;
        filters = filters.copyWith(search: '');
        searchController.clear();
        _queriedViewport = null;
      }
      mapController.focusSelection(
        LatLng(place.latitude!, place.longitude!),
        zoom: math.max(_zoom, 15.5).clamp(15.5, 17.5).toDouble(),
      );
    }
  }

  @override
  void cameraMoving() {
    _manualMoves++;
    if (_scheduledViewport) {
      _scheduledQuery?.cancel();
      _scheduledViewport = false;
    }
  }

  bool _scheduledViewport = false;

  @override
  bool get searchDebouncing =>
      !_scheduledViewport && _scheduledQuery?.isActive == true;

  @override
  void setBounds(String value, {double? zoom}) {
    _setBounds(value, zoom: zoom, debounced: false);
  }

  void _setBounds(String value, {double? zoom, required bool debounced}) {
    final bounds = DiscoverViewport.parse(value);
    if (bounds == null) return;
    _visibleBounds = value;
    _setZoomLimits(zoom ?? 13);
    if (searchDebouncing) return;
    final previous = _queriedViewport;
    if (error == null &&
        _queriedLimit == _markerLimit &&
        previous != null &&
        previous.sameBrowsingArea(bounds, paging.viewportBuffer)) {
      return;
    }
    if (debounced) {
      unawaited(load());
      return;
    }
    cancelPending();
    _scheduledViewport = true;
    _scheduledQuery = Timer(paging.cameraDebounce, () {
      _scheduledViewport = false;
      unawaited(load());
    });
  }

  void _setZoomLimits(double zoom) {
    _zoom = zoom;
    _markerLimit = zoom < 10
        ? 384
        : zoom < 14
        ? 256
        : 128;
  }

  @override
  Future<void> update(
    PlaceFilters value, {
    bool debounce = false,
    bool retainPlaces = false,
  }) async {
    if (!_alive) return;
    cancelPending();
    _pager.invalidate(discard: true);
    _homePlace = _selectedCard = _externalCard = null;
    _externalIndex = null;
    selectedPlaceId = null;
    selectionRequest++;
    _centeredIndex = 0;
    places = const [];
    _localPage = null;
    ratingRankingAvailable = null;
    _framedSearchEpoch = null;
    if (!value.hasGeography) mapRegion = null;
    filters = value.copyWith(compact: true, clearBounds: true);
    _queriedViewport = null;
    hasMore = false;
    if (searchController.text != value.search) {
      searchController.value = TextEditingValue(
        text: value.search,
        selection: TextSelection.collapsed(offset: value.search.length),
      );
    }
    if (debounce) {
      loading = true;
      _scheduledQuery = Timer(const Duration(milliseconds: 350), () {
        _savePreferences();
        unawaited(load());
      });
      notifyListeners();
    } else {
      _savePreferences();
      await load();
    }
  }

  @override
  void cancelPending() {
    super.cancelPending();
    _pager.invalidate();
    _queryEpoch++;
    _scheduledQuery?.cancel();
    _scheduledViewport = false;
    final cancelled = _localCancellation;
    if (cancelled != null && !cancelled.isCompleted) cancelled.complete();
    _localCancellation = null;
  }

  Future<void> setDistance(double? radius) async {
    if (radius == null) {
      await update(filters.copyWith(clearLocation: true));
      return;
    }
    if (userLocation == null || locationApproximate) {
      await locate(recenter: false);
    }
    final point = userLocation;
    if (!_alive || point == null || locationApproximate) return;
    await update(
      filters.copyWith(
        latitude: point.latitude,
        longitude: point.longitude,
        radiusKm: radius,
      ),
    );
  }

  double? distanceKm(SuggestedPlace place) {
    final origin = userLocation;
    if (origin == null ||
        locationApproximate ||
        place.latitude?.isFinite != true ||
        place.longitude?.isFinite != true) {
      return null;
    }
    return const Distance().as(
      LengthUnit.Kilometer,
      origin,
      LatLng(place.latitude!, place.longitude!),
    );
  }

  @override
  Future<void> load({bool more = false, bool force = false}) async {
    if (!_alive || searchDebouncing) return;
    final browse = _browse;
    if (more && _usingPager && browse != null) {
      await _pager.ensure(browse, _centeredIndex, retry: true, more: true);
      return;
    }
    final available = _localPage;
    if (more && available != null) {
      if (loading) return;
      if (places.length < available.length) {
        if (!hasMore) return;
        _publishPage(available, count: places.length + paging.pageSize);
        notifyListeners();
        return;
      }
      return;
    }
    final currentFilters = filters;
    final searching = currentFilters.search.trim().isNotEmpty;
    final catalogWide = searching || currentFilters.hasGeography;
    final visible = DiscoverViewport.parse(_visibleBounds ?? '');
    if (visible == null && !catalogWide) {
      if (loading) {
        loading = false;
        notifyListeners();
      }
      return;
    }
    if (more) {
      await super.load(more: true, force: force);
      return;
    }
    if (!force &&
        _localCancellation != null &&
        identical(_runningFilters, currentFilters) &&
        _queriedViewport?.key == visible?.key &&
        _queriedLimit == _markerLimit) {
      return;
    }
    cancelPending();
    final epoch = _queryEpoch;
    final cancelled = _localCancellation = Completer<void>();
    _runningFilters = currentFilters;
    bool current() => _alive && epoch == _queryEpoch;
    final timer = Stopwatch()..start();
    final wasLocal = hasLocalCatalog;
    final buffered = catalogWide
        ? null
        : visible?.buffered(paging.viewportBuffer);
    final local = _local;
    final selected = userLocation;
    final anchor = selected != null && !locationApproximate ? selected : null;
    final query = currentFilters.copyWith(
      bounds: buffered?.key,
      clearBounds: catalogWide,
      pageSize: paging.pageSize,
      rankingLatitude: searching
          ? anchor?.latitude ?? visible?.centerLatitude
          : visible?.centerLatitude,
      rankingLongitude: searching
          ? anchor?.longitude ?? visible?.centerLongitude
          : visible?.centerLongitude,
    );
    hasQueried = true;
    _queriedViewport = visible;
    _queriedLimit = _markerLimit;
    loading = true;
    error = null;
    if (force && local != null && installationControl == null) {
      unawaited(_sync(force: true));
    }
    notifyListeners();
    try {
      final source = repository;
      if (privateOnly) {
        final hasPublicCriteria =
            currentFilters.hasRatingCriteria ||
            currentFilters.budgets.isNotEmpty ||
            currentFilters.categoryGroups.isNotEmpty;
        final rows = !hasPublicCriteria && source is ViewportCatalog
            ? await (source as ViewportCatalog)
                  .viewport(
                    query.copyWith(bounds: buffered?.key ?? '-180,-85,180,85'),
                    owner: privateOwner,
                    privateOnly: true,
                    cancelled: cancelled.future,
                  )
                  .first
            : const <SuggestedPlace>[];
        if (!current()) return;
        ratingRankingAvailable = null;
        _usingPager = false;
        _publishPage(rows, count: paging.pageSize);
        return;
      }
      final nearby = _nearby;
      if (nearby != null &&
          !query.hasRatingCriteria &&
          query.budgets.isEmpty &&
          query.latitude == null) {
        if (force) unawaited(_sync(force: true));
        _usingPager = false;
        await for (final page in nearby.nearbyPages(
          query,
          cancelled.future,
          privateOwner,
        )) {
          if (!current()) return;
          _limited = page.limited;
          _savedOnly = page.offline;
          ratingRankingAvailable = null;
          _publishPage(page.places, count: paging.pageSize);
          if (searching && !page.offline) {
            _maybeFrameSearchResults(epoch, page.places);
          }
          notifyListeners();
        }
        return;
      }
      if (local != null) {
        await _readCoverage();
        if (!current()) return;
        final covered =
            catalogComplete ||
            (source is RegionalCatalog &&
                await (source as RegionalCatalog).coversQuery(query));
        if (!current()) return;
        if (browse != null && covered) {
          final installedViewport =
              visible ?? DiscoverViewport.parse(_initialBounds())!;
          _visibleBounds ??= installedViewport.key;
          _queriedViewport = installedViewport;
          await _loadInstalled(
            browse,
            currentFilters,
            installedViewport,
            cancelled,
            current,
            timer,
          );
          return;
        }
        _usingPager = false;
        final page = await local.localPlaces(
          query,
          owner: privateOwner,
          limit: catalogWide ? 384 : _markerLimit,
          cancelled: cancelled.future,
        );
        if (!current()) return;
        final items = page.places;
        if (covered ||
            items.isNotEmpty &&
                (source is! RegionalCatalog ||
                    _coverage?.revision == null ||
                    currentFilters.budgets.isNotEmpty ||
                    currentFilters.categoryGroups.isNotEmpty)) {
          ratingRankingAvailable = page.rankingAvailable;
          _publishPage(items, count: paging.pageSize);
          if (searching) _maybeFrameSearchResults(epoch, items);
          _diagnostics.recordDiscoverOperation(
            searching
                ? DiscoverOperation.search
                : _hasFilters
                ? DiscoverOperation.filter
                : DiscoverOperation.viewport,
            timer.elapsed,
            items: items.length,
            usedLocalCatalog: true,
          );
          return;
        }
      }
      // These criteria require fields and combinations unavailable on the
      // legacy viewport endpoint. The panel can explain incomplete coverage.
      if (currentFilters.budgets.isNotEmpty ||
          currentFilters.categoryGroups.isNotEmpty ||
          currentFilters.brandId != null && currentFilters.latitude != null) {
        ratingRankingAvailable = null;
        _publishPage(const [], count: 0);
        return;
      }
      _localPage = null;
      _usingPager = false;
      filters = query;
      // Incomplete coverage keeps the existing, cancellable API fallback.
      await super.load(force: force);
      if (_alive && filters == query) {
        filters = currentFilters;
        _queriedViewport = visible;
        _queriedLimit = _markerLimit;
        _recordStartup();
      }
    } catch (_) {
      if (current()) error = 'catalog_load_failed';
    } finally {
      if (current()) {
        _localCancellation = null;
        if (!cancelled.isCompleted) cancelled.complete();
        loading = false;
        if (!wasLocal && _startup != null) {
          _diagnostics.recordDiscoverOperation(
            DiscoverOperation.coldStartup,
            _startup!.elapsed,
            items: cardCount,
            usedLocalCatalog: hasLocalCatalog,
          );
          _startup = null;
        } else {
          _recordStartup();
        }
        notifyListeners();
      }
    }
  }

  void _maybeFrameSearchResults(int epoch, List<SuggestedPlace> items) {
    if (_framedSearchEpoch == epoch || items.isEmpty) return;
    final points = <LatLng>[];
    for (final place in items) {
      final lat = place.latitude;
      final lng = place.longitude;
      if (lat != null &&
          lng != null &&
          lat.isFinite &&
          lng.isFinite &&
          lat.abs() <= 85.051129 &&
          lng.abs() <= 180) {
        points.add(LatLng(lat, lng));
        if (points.length >= 12) break;
      }
    }
    if (points.isEmpty) return;
    _framedSearchEpoch = epoch;
    final visible = DiscoverViewport.parse(_visibleBounds ?? '');
    if (visible != null &&
        points.any((pt) => visible.containsPoint(pt.latitude, pt.longitude))) {
      return;
    }
    _manualMoves++;
    if (points.length == 1) {
      mapController.focusSelection(points.first, zoom: 14);
    } else {
      mapController.fit(
        points,
        padding: EdgeInsets.fromLTRB(
          32,
          mapController.selectionTop + 28,
          32,
          mapController.selectionBottom + 28,
        ),
      );
    }
  }

  Future<void> _loadInstalled(
    DiscoverViewportCatalog source,
    PlaceFilters criteria,
    DiscoverViewport visible,
    Completer<void> cancelled,
    bool Function() current,
    Stopwatch timer,
  ) async {
    final query = criteria.copyWith(
      rankingLatitude: visible.centerLatitude,
      rankingLongitude: visible.centerLongitude,
    );
    final previousCenter = cardAt(_centeredIndex)?.id;
    final zoom = _zoom;
    final cards = _pager.replace(
      source,
      query,
      visible,
      preferRating: zoom < 10,
    );
    final markers = _refreshMarkers(
      source,
      query,
      visible,
      zoom,
      cancelled,
      current,
    );
    try {
      if (!await cards || !current()) return;
      _usingPager = true;
      places = const [];
      hasMore = false;
      ratingRankingAvailable = _pager.rankingAvailable;
      _centeredIndex = _pager.indexOf(previousCenter);
      if (_centeredIndex < 0) _centeredIndex = 0;
      _externalCard = _pager.indexOf(_homePlace?.id) < 0 ? _homePlace : null;
      _externalIndex = _externalCard == null ? null : _centeredIndex;
      if (_homePlace == null && _pager.indexOf(selectedPlaceId) < 0) {
        selectedPlaceId = null;
        _selectedCard = null;
      }
      loading = false;
      _diagnostics.recordDiscoverOperation(
        criteria.search.trim().isNotEmpty
            ? DiscoverOperation.search
            : _hasFilters
            ? DiscoverOperation.filter
            : DiscoverOperation.viewport,
        timer.elapsed,
        items: cardCount,
        usedLocalCatalog: true,
      );
      _recordStartup();
      notifyListeners();
    } finally {
      await markers;
    }
  }

  Future<void> _refreshMarkers(
    DiscoverViewportCatalog source,
    PlaceFilters query,
    DiscoverViewport visible,
    double zoom,
    Completer<void> cancelled,
    bool Function() current,
  ) async {
    try {
      final rows = await source.browseMarkers(
        query,
        viewport: visible.buffered(paging.viewportBuffer),
        grid: zoom < 10 ? 12 : (zoom < 14 ? 15 : 0),
        limit: _markerLimit,
        owner: privateOwner,
        cancelled: () => cancelled.isCompleted,
      );
      if (!current()) return;
      _localPage = rows;
      notifyListeners();
    } catch (_) {
      // A marker-source failure must not discard the current card feed.
    }
  }

  bool get _hasFilters =>
      filters.categories.isNotEmpty ||
      filters.categoryGroups.isNotEmpty ||
      filters.vibes.isNotEmpty ||
      filters.budgets.isNotEmpty ||
      filters.hasRatingCriteria ||
      filters.hasGeography ||
      filters.brandId != null ||
      activeDistanceKm != null;

  void _publishPage(List<SuggestedPlace> items, {required int count}) {
    final ordered = _prioritizeViewport(items);
    if (_homePlace == null &&
        selectedPlaceId != null &&
        !ordered.any((place) => place.id == selectedPlaceId)) {
      selectedPlaceId = null;
    }
    if (!listEquals(_localPage, ordered)) _localPage = ordered;
    final visible = ordered.take(count.clamp(0, 160)).toList(growable: false);
    final selected = ordered
        .where((place) => place.id == selectedPlaceId)
        .firstOrNull;
    final cards = selected != null && !visible.contains(selected)
        ? [selected, ...visible.take(159)]
        : visible;
    if (!listEquals(places, cards)) places = cards;
    hasMore = places.length < ordered.length && places.length < 160;
  }

  List<SuggestedPlace> _prioritizeViewport(List<SuggestedPlace> items) {
    if (items.length < 2 ||
        filters.search.trim().isNotEmpty ||
        filters.hasGeography) {
      return items;
    }
    final visible = DiscoverViewport.parse(_visibleBounds ?? '');
    if (visible == null) return items;
    final inside = <SuggestedPlace>[];
    final outside = <SuggestedPlace>[];
    for (final place in items) {
      if (place.latitude != null &&
          place.longitude != null &&
          visible.containsPoint(place.latitude, place.longitude)) {
        inside.add(place);
      } else {
        outside.add(place);
      }
    }
    if (inside.isEmpty || outside.isEmpty) return items;
    return [...inside, ...outside];
  }

  bool get hasMoreCards => _usingPager ? _pager.hasMore : hasMore;

  @override
  List<SuggestedPlace> orderResults(List<SuggestedPlace> results) {
    if (_homePlace == null &&
        !results.any((place) => place.id == selectedPlaceId)) {
      selectedPlaceId = null;
    }
    return results;
  }

  Future<void> refreshLocationAccess({bool recenter = false}) async {
    if (locating || !_alive) return;
    if (userLocation != null && locationIssue == null) {
      final epoch = _locationEpoch;
      try {
        if (await location.permitted) return;
      } catch (_) {
        // Let locateFix classify the failure.
      }
      if (!_alive || epoch != _locationEpoch) return;
    }
    await locate(requestPermission: false, recenter: recenter);
  }

  void locationDisabled() {
    if (!_alive) return;
    ++_locationEpoch;
    locating = false;
    locationIssue = MapLocationIssue.disabled;
    _clearFix();
    notifyListeners();
  }

  void _clearFix() {
    _locationExpiry?.cancel();
    userLocation = null;
    locationAccuracy = null;
    locationApproximate = true;
  }

  Future<void> locate({
    bool requestPermission = true,
    bool recenter = true,
  }) async {
    if (locating) return;
    final epoch = ++_locationEpoch;
    locating = true;
    locationIssue = null;
    notifyListeners();
    final moves = _manualMoves;
    var freshDone = false;
    final owner = privateOwner;
    final repo = repository;
    if (userLocation == null) {
      unawaited(() async {
        try {
          LatLng? point;
          double? accuracy;
          if (owner != null &&
              repo is ViewportCatalog &&
              await location.permitted) {
            final saved = await (repo as ViewportCatalog).previousFix(owner);
            if (saved != null) {
              point = LatLng(saved.lat, saved.lng);
              accuracy = saved.accuracy;
            }
          }
          if (point == null) {
            final old = await location.previous();
            point = old?.point;
            accuracy = old?.accuracy;
          }
          if (!_alive ||
              epoch != _locationEpoch ||
              freshDone ||
              point == null) {
            return;
          }
          userLocation = point;
          locationAccuracy = accuracy;
          locationApproximate = true;
          notifyListeners();
        } catch (_) {
          /* Previous fixes are optional. */
        }
      }());
    }
    final result = await location.locateFix(
      requestPermission: requestPermission,
    );
    if (!_alive || epoch != _locationEpoch) return;
    final blocked =
        result.issue == MapLocationIssue.disabled ||
        result.issue == MapLocationIssue.denied ||
        result.issue == MapLocationIssue.deniedForever;
    freshDone = result.point != null || blocked;
    if (blocked) {
      _clearFix();
      unawaited(_nearby?.actualPosition(null, null));
    }
    locating = false;
    locationIssue = result.issue;
    if (result.point case final point?) {
      if (owner != null &&
          repo is ViewportCatalog &&
          result.timestamp != null) {
        unawaited(
          (repo as ViewportCatalog)
              .rememberFix(
                owner,
                point.latitude,
                point.longitude,
                result.accuracy,
                result.timestamp!,
              )
              .catchError((_) {}),
        );
      }
      userLocation = point;
      locationAccuracy = result.accuracy;
      _locationExpiry?.cancel();
      final timestamp = result.timestamp;
      final remaining = timestamp
          ?.add(const Duration(minutes: 2))
          .difference(DateTime.now());
      locationApproximate =
          remaining == null ||
          remaining <= Duration.zero ||
          !(locationAccuracy?.isFinite ?? false) ||
          locationAccuracy! <= 0 ||
          locationAccuracy! > 100;
      if (remaining != null && !locationApproximate) {
        unawaited(_nearby?.actualPosition(point.latitude, point.longitude));
        _locationExpiry = Timer(remaining, () {
          locationApproximate = true;
          notifyListeners();
        });
      }
      if (recenter && moves == _manualMoves) {
        if (filters.hasGeography) {
          mapRegion = null;
          filters = filters.copyWith(geography: allCatalogGeography);
          _queriedViewport = null;
        }
        mapController.focusSelection(point, zoom: 13);
      }
      // Native idle supplies the new bounds. Distance is computed from the
      // actual user, so exploring elsewhere never remains radius-restricted.
    } else if (userLocation != null) {
      locationApproximate = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _alive = false;
    unawaited(_installationListener?.cancel());
    deactivate();
    _locationExpiry?.cancel();
    _pager.dispose();
    mapController.removeListener(_mapStateChanged);
    super.dispose();
  }
}
