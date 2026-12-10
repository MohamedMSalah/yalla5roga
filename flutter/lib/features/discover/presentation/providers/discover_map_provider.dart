import 'dart:async';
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
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';

/// Maintains Discover state while the shell keeps the map mounted.
class DiscoverMapProvider extends PlaceCatalogProvider {
  DiscoverMapProvider(
    super.repository, {
    required this.location,
    this.preferences,
    this.preferenceKey = 'discover.map',
  }) : super(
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
    setBounds(
      [
        wrap(lng - .15),
        (lat - .15).clamp(-85, 85),
        wrap(lng + .15),
        (lat + .15).clamp(-85, 85),
      ].map((coordinate) => coordinate.toStringAsFixed(4)).join(','),
      zoom: camera?.zoom,
    );
  }

  DiscoverLocalCatalog? get _local => repository is DiscoverLocalCatalog
      ? repository as DiscoverLocalCatalog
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
  int _queryEpoch = 0;
  bool _measuringFrames = false;
  Stopwatch? _startup;
  DiscoverViewport? _loadedViewport;
  DiscoverViewport? _queriedViewport;
  int? _queriedLimit;
  int _cardPageSize = 40;
  int _markerLimit = 192;
  List<SuggestedPlace>? _localPage;
  int _cardOffset = 0;
  bool _cardsExhausted = false;
  // Keep an explicit Home selection visible through filtered catalog refreshes.
  SuggestedPlace? _homePlace;
  List<SuggestedPlace> get cardPlaces => _withHomePlace(places);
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
    if (_visibleBounds == null && hasLocalCatalog) _seedBounds();
    if ((_visibleBounds != null ||
            filters.search.trim().isNotEmpty ||
            filters.hasGeography) &&
        (!hasQueried || previous?.revision != _coverage?.revision)) {
      unawaited(load());
    } else if (places.isNotEmpty) {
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
      items: places.length,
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

  @override
  void catalogDidChange() {
    _loadedViewport = null;
    unawaited(_catalogCommitted());
  }

  Future<void> _catalogCommitted() async {
    await _readCoverage();
    if (!_alive) return;
    if (_visibleBounds == null && hasLocalCatalog) _seedBounds();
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
      filters = PlaceFilters(
        compact: true,
        categories: (data['categories'] as List).cast<String>().toSet(),
        vibes: (data['vibes'] as List).cast<String>().toSet(),
        categoryGroups:
            (data['categoryGroups'] as List?)?.cast<String>().toSet() ?? {},
        budgets: (data['budgets'] as List?)?.cast<String>().toSet() ?? {},
        brandId: data['brandId'] as String?,
        topRated: data['topRated'] == true,
        minRating: (data['minRating'] as num?)?.toDouble(),
        geography: (
          countryId: data['countryId'] as String?,
          governorateId: data['governorateId'] as String?,
          areaId: data['areaId'] as String?,
        ),
        search: data['search'] as String? ?? '',
      );
      searchController.text = filters.search;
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
    setBounds(bounds, zoom: position.zoom);
    _savePreferences();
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
      'categories': filters.categories.toList(),
      'vibes': filters.vibes.toList(),
      'categoryGroups': filters.categoryGroups.toList(),
      'budgets': filters.budgets.toList(),
      'brandId': filters.brandId,
      'topRated': filters.topRated,
      'minRating': filters.minRating,
      'countryId': filters.geography.countryId,
      'governorateId': filters.geography.governorateId,
      'areaId': filters.geography.areaId,
      'search': filters.search,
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
  bool locating = false;
  bool hasQueried = false;
  int _manualMoves = 0;
  bool _alive = true;
  String? _visibleBounds;

  SuggestedPlace? get selectedPlace =>
      places.where((p) => p.id == selectedPlaceId).firstOrNull ?? _homePlace;

  List<SuggestedPlace> _withHomePlace(List<SuggestedPlace> results) {
    final place = _homePlace;
    if (place == null || results.any((item) => item.id == place.id)) {
      return results;
    }
    return [place, ...results];
  }

  void revealHomePlace(SuggestedPlace place) {
    // A location fix started on an earlier visit must not override this focus.
    _manualMoves++;
    _homePlace = place;
    _focusPlace(place);
  }

  void revealBranch(SuggestedPlace place) {
    cancelPending();
    final available = _localPage;
    if (available != null && !available.any((item) => item.id == place.id)) {
      _localPage = [place, ...available];
    }
    if (!places.any((p) => p.id == place.id)) {
      places = [place, ...places];
    }
    select(place);
  }

  void toggleMarker(SuggestedPlace place) {
    if (selectedPlaceId != place.id) {
      if (!places.any((item) => item.id == place.id)) {
        places = [place, ...places];
      }
      select(place);
      return;
    }
    clearSelection();
  }

  void clearSelection() {
    if (selectedPlaceId == null) return;
    _homePlace = null;
    selectedPlaceId = null;
    notifyListeners();
  }

  void select(SuggestedPlace place) {
    if (place.id == selectedPlaceId) return;
    _homePlace = null;
    _focusPlace(place);
  }

  void _focusPlace(SuggestedPlace place) {
    selectedPlaceId = place.id;
    notifyListeners();
    if (place.latitude != null && place.longitude != null) {
      mapController.focusSelection(LatLng(place.latitude!, place.longitude!));
    }
  }

  @override
  void cameraMoving() {
    _manualMoves++;
    if (filters.search.trim().isEmpty && !filters.hasGeography) cancelPending();
  }

  @override
  void setBounds(String value, {double? zoom}) {
    final bounds = DiscoverViewport.parse(value);
    if (bounds == null) return;
    _visibleBounds = value;
    if (filters.search.trim().isNotEmpty || filters.hasGeography) return;
    _setZoomLimits(zoom ?? 13);
    final previous = _queriedViewport;
    if (_loadedViewport?.contains(bounds) == true &&
        _queriedLimit == _markerLimit &&
        previous != null &&
        bounds.width >= previous.width * .55 &&
        bounds.height >= previous.height * .55) {
      return;
    }
    cancelPending();
    _scheduledQuery = Timer(const Duration(milliseconds: 120), load);
  }

  void _setZoomLimits(double zoom) {
    _markerLimit = zoom < 10
        ? 384
        : zoom < 14
        ? 256
        : 128;
    _cardPageSize = zoom < 10 ? 48 : 32;
  }

  void search(String value) {
    if (value == filters.search) return;
    update(filters.copyWith(search: value), debounce: true);
  }

  @override
  Future<void> update(
    PlaceFilters value, {
    bool debounce = false,
    bool retainPlaces = false,
  }) async {
    if (!_alive) return;
    cancelPending();
    if (_homePlace != null) {
      _homePlace = null;
      selectedPlaceId = null;
    }
    filters = value.copyWith(compact: true, clearBounds: true);
    _loadedViewport = null;
    hasMore = false;
    if (searchController.text != value.search) {
      searchController.value = TextEditingValue(
        text: value.search,
        selection: TextSelection.collapsed(offset: value.search.length),
      );
    }
    _savePreferences();
    if (debounce) {
      loading = true;
      notifyListeners();
      _scheduledQuery = Timer(const Duration(milliseconds: 220), load);
    } else {
      await load();
    }
  }

  @override
  void cancelPending() {
    super.cancelPending();
    _queryEpoch++;
    _scheduledQuery?.cancel();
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
    if (!_alive) return;
    if (!more) {
      _cardOffset = 0;
      _cardsExhausted = false;
    }
    final available = _localPage;
    if (more && available != null) {
      if (loading) return;
      if (places.length < available.length) {
        if (!hasMore) return;
        _publishPage(available, count: places.length + _cardPageSize);
        notifyListeners();
        return;
      }
      if (_cardsMayContinue) await _loadCardsBeyondViewport();
      return;
    }
    final currentFilters = filters;
    final searching = currentFilters.search.trim().isNotEmpty;
    final catalogWide = searching || currentFilters.hasGeography;
    final visible = DiscoverViewport.parse(_visibleBounds ?? '');
    if (visible == null && !catalogWide) return;
    if (more) {
      await super.load(more: true, force: force);
      return;
    }
    cancelPending();
    final epoch = _queryEpoch;
    final cancelled = _localCancellation = Completer<void>();
    bool current() => _alive && epoch == _queryEpoch;
    final timer = Stopwatch()..start();
    final wasLocal = hasLocalCatalog;
    final buffered = catalogWide ? null : visible?.buffered(.28);
    final local = _local;
    final selected = userLocation;
    final anchor = selected != null && !locationApproximate ? selected : null;
    final query = currentFilters.copyWith(
      bounds: buffered?.key,
      clearBounds: catalogWide,
      pageSize: _cardPageSize,
      rankingLatitude: searching
          ? anchor?.latitude ?? visible?.centerLatitude
          : visible?.centerLatitude,
      rankingLongitude: searching
          ? anchor?.longitude ?? visible?.centerLongitude
          : visible?.centerLongitude,
    );
    hasQueried = true;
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
        _loadedViewport = buffered;
        _queriedViewport = visible;
        _queriedLimit = _markerLimit;
        _publishPage(rows, count: _cardPageSize);
        return;
      }
      if (local != null) {
        await _readCoverage();
        if (!current()) return;
        final page = await local.localPlaces(
          query,
          owner: privateOwner,
          limit: catalogWide ? 384 : _markerLimit,
          cancelled: cancelled.future,
        );
        if (!current()) return;
        final items = page.places;
        if (catalogComplete || items.isNotEmpty) {
          ratingRankingAvailable = page.rankingAvailable;
          _loadedViewport = buffered;
          _queriedViewport = visible;
          _queriedLimit = _markerLimit;
          _publishPage(items, count: _cardPageSize);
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
      filters = query;
      // Incomplete coverage keeps the existing, cancellable API fallback.
      await super.load(force: force);
      if (_alive && filters == query) {
        _loadedViewport = buffered;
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
            items: places.length,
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
    if (_homePlace == null &&
        selectedPlaceId != null &&
        !items.any((place) => place.id == selectedPlaceId)) {
      selectedPlaceId = null;
    }
    if (!listEquals(_localPage, items)) _localPage = items;
    final visible = items.take(count.clamp(0, 160)).toList(growable: false);
    final selected = items
        .where((place) => place.id == selectedPlaceId)
        .firstOrNull;
    final cards = selected != null && !visible.contains(selected)
        ? [selected, ...visible.take(159)]
        : visible;
    if (!listEquals(places, cards)) places = cards;
    hasMore = places.length < items.length && places.length < 160;
  }

  int get _cardCap => (maxPlaces ?? 160).clamp(1, 160);

  /// Viewport results feed the markers. Once their cards are exhausted, keep
  /// paging the wider local catalog so the carousel can reach places outside
  /// the current camera view.
  bool get _cardsMayContinue =>
      !privateOnly &&
      filters.search.trim().isEmpty &&
      !filters.hasGeography &&
      _localPage != null &&
      _local != null &&
      !_cardsExhausted &&
      places.length < _cardCap;

  /// The carousel offers one more page while viewport cards remain or the
  /// wider local catalog may still have places to append.
  bool get hasMoreCards => hasMore || _cardsMayContinue;

  Future<void> _loadCardsBeyondViewport() async {
    final local = _local;
    if (local == null || privateOnly) return;
    if (_cardsExhausted || places.length >= _cardCap) return;
    final viewport = _queriedViewport;
    final query = filters.copyWith(
      clearBounds: true,
      pageSize: _cardPageSize,
      rankingLatitude: viewport?.centerLatitude,
      rankingLongitude: viewport?.centerLongitude,
    );
    cancelPending();
    final epoch = _queryEpoch;
    final cancelled = _localCancellation = Completer<void>();
    bool current() => _alive && epoch == _queryEpoch;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final known = {for (final place in places) place.id};
      final appended = <SuggestedPlace>[];
      // The first request skips the whole rendered prefix so viewport rows do
      // not consume several small pages before reaching unseen places.
      for (var attempt = 0; attempt < 4 && !_cardsExhausted; attempt++) {
        final first = _cardOffset == 0 && attempt == 0;
        final page = await local.localPlaces(
          query,
          owner: privateOwner,
          offset: _cardOffset,
          limit: first ? places.length + _cardPageSize : _cardPageSize,
          cancelled: cancelled.future,
        );
        if (!current()) return;
        for (final place in page.places) {
          if (known.add(place.id)) appended.add(place);
        }
        _cardOffset =
            int.tryParse(page.nextCursor ?? '') ??
            _cardOffset + page.places.length;
        _cardsExhausted = page.nextCursor == null;
        if (appended.isNotEmpty || _cardsExhausted) break;
      }
      final ordered = [
        ...places,
        ...appended,
      ].take(_cardCap).toList(growable: false);
      if (!listEquals(places, ordered)) places = ordered;
    } catch (_) {
      if (current()) error = 'catalog_load_failed';
    } finally {
      if (current()) {
        _localCancellation = null;
        if (!cancelled.isCompleted) cancelled.complete();
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  List<SuggestedPlace> orderResults(List<SuggestedPlace> results) {
    if (_homePlace == null &&
        !results.any((place) => place.id == selectedPlaceId)) {
      selectedPlaceId = null;
    }
    return results;
  }

  Future<void> locate({
    bool requestPermission = true,
    bool recenter = true,
  }) async {
    if (locating) return;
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
          if (!_alive || freshDone || point == null) return;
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
    if (!_alive) return;
    freshDone = result.point != null;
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
        _locationExpiry = Timer(remaining, () {
          locationApproximate = true;
          notifyListeners();
        });
      }
      if (recenter && moves == _manualMoves) {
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
    mapController.removeListener(_mapStateChanged);
    super.dispose();
  }
}
