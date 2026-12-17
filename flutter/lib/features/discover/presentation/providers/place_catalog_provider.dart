import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

class PlaceCatalogProvider extends ChangeNotifier {
  PlaceCatalogProvider(
    this.repository, {
    this.searchAcrossBounds = false,
    this.maxPlaces,
    this.retainCatalogOnChange = false,
  }) {
    _changes = repository.catalogChanges.listen((_) {
      if (!retainCatalogOnChange) {
        places = places
            .where((place) => place.id.startsWith('private:'))
            .toList();
      }
      catalogDidChange();
      hasMore = false;
      _nextOffset = 0;
      _nextRatingCursor = null;
      if (searchDebouncing) {
        unawaited(loadDefinitions(force: true));
        return;
      }
      cancelPending();
      if (_paused) {
        _refreshPending = true;
        notifyListeners();
        return;
      }
      loadDefinitions(force: true);
      if (_hasLoaded) {
        unawaited(load());
      }
    });
  }
  final DiscoverRepository repository;
  bool get supportsGeography => repository is PlaceGeographyCatalog;

  Future<CatalogGeography?> loadGeography({bool force = false}) async {
    final source = repository;
    if (source is! PlaceGeographyCatalog) return null;
    final result = await (source as PlaceGeographyCatalog).getGeography(
      forceRefresh: force,
    );
    return result.fold((_) => null, (geography) => geography);
  }

  final bool searchAcrossBounds;
  final int? maxPlaces;
  final bool retainCatalogOnChange;
  void catalogDidChange() {}
  final mapController = YallaMapController();
  final searchController = TextEditingController();
  PlaceFilters filters = const PlaceFilters();
  List<CatalogDefinition> categories = const [], vibes = const [];
  List<SuggestedPlace> places = const [];
  String? privateOwner;
  bool privateOnly = false;
  bool loading = false, hasMore = false;
  bool? ratingRankingAvailable;
  String? error;
  bool taxonomyFailed = false;
  bool definitionsLoaded = false;
  int _revision = 0;
  bool _disposed = false;
  bool _paused = false;
  Timer? _debounce;
  Completer<void>? _request;
  int _nextOffset = 0;
  String? _nextRatingCursor;
  String? _viewport;
  bool _hasLoaded = false, _refreshPending = false;
  bool _viewportNeedsLoad = false;
  @protected
  bool get searchDebouncing => _debounce?.isActive == true;

  void search(String value) {
    if (value == filters.search) return;
    unawaited(update(filters.copyWith(search: value), debounce: true));
  }

  void pauseBrowsing() {
    _paused = true;
    _viewportNeedsLoad = _viewportNeedsLoad || loading;
    cancelPending();
  }

  void resumeBrowsing() {
    if (!_paused || _disposed) return;
    _paused = false;
    if (_refreshPending) loadDefinitions(force: true);
    if (_hasLoaded
        ? _refreshPending || _viewportNeedsLoad || filters.hasRatingCriteria
        : filters.search.trim().isNotEmpty) {
      unawaited(load());
    }
  }

  void cameraMoving() {
    if (searchDebouncing || !loading) return;
    _viewportNeedsLoad = true;
    cancelPending();
    notifyListeners();
  }

  void cancelPending() {
    _revision++;
    _request?.complete();
    _request = null;
    _debounce?.cancel();
    loading = false;
  }

  void setBounds(String value, {double? zoom}) {
    final pageSize = zoom == null
        ? 50
        : zoom < 11
        ? 64
        : zoom < 15
        ? 48
        : 32;
    if (searchAcrossBounds && filters.search.trim().isNotEmpty) {
      _viewport = value;
      return;
    }
    if (_viewport == value &&
        filters.bounds == value &&
        filters.pageSize == pageSize &&
        !_viewportNeedsLoad) {
      return;
    }
    _viewport = value;
    if (searchDebouncing) {
      filters = filters.copyWith(bounds: value, pageSize: pageSize);
      return;
    }
    update(
      filters.copyWith(bounds: value, pageSize: pageSize),
      retainPlaces: true,
    );
  }

  void clearBounds() {
    cancelPending();
    _viewport = null;
    update(filters.copyWith(clearBounds: true));
  }

  late final StreamSubscription<void> _changes;
  Future<void>? _definitions;
  Future<void> loadDefinitions({bool force = false}) =>
      _definitions ??= _loadDefinitions(force)
          .whenComplete(() => _definitions = null);
  Future<void> _loadDefinitions(bool force) async {
    if (!force && categories.isNotEmpty && vibes.isNotEmpty) return;
    final results = await Future.wait([
      repository.getDefinitions('categories', forceRefresh: force),
      repository.getDefinitions('vibes', forceRefresh: force),
    ]);
    if (_disposed) return;
    taxonomyFailed = false;
    definitionsLoaded = true;
    results[0].fold((_) => taxonomyFailed = true, (v) => categories = v);
    results[1].fold((_) => taxonomyFailed = true, (v) => vibes = v);
    notifyListeners();
  }

  Future<void> update(
    PlaceFilters value, {
    bool debounce = false,
    bool retainPlaces = false,
  }) async {
    if (_disposed) return;
    final ratingChanged =
        filters.topRated != value.topRated ||
        filters.minRating != value.minRating;
    filters = value;
    // Clearing chips must not silently discard the map's geographic constraint.
    if (searchAcrossBounds && value.search.trim().isNotEmpty) {
      filters = value.copyWith(clearBounds: true);
    } else if (_viewport != null && value.bounds == null) {
      filters = value.copyWith(bounds: _viewport);
    }
    if (searchController.text != value.search) {
      searchController.value = TextEditingValue(
        text: value.search,
        selection: TextSelection.collapsed(offset: value.search.length),
      );
    }
    cancelPending();
    // Hide non-matching old markers immediately while the new request is pending.
    if (ratingChanged || (!retainPlaces && filters.hasRatingCriteria)) {
      places = const [];
      hasMore = false;
      ratingRankingAvailable = null;
    } else if (!retainPlaces && places.isNotEmpty) {
      places = places.where((p) => filters.matches(p.toOutingPlace())).toList();
    }
    loading = debounce;
    if (debounce) {
      _debounce = Timer(const Duration(milliseconds: 350), () => load());
      notifyListeners();
    } else {
      notifyListeners();
      await load();
    }
  }

  Future<void> load({bool more = false, bool force = false}) async {
    if (_disposed || _paused || searchDebouncing) return;
    if (loading && _request != null && !force) return;
    if (more && (loading || !hasMore)) return;
    cancelPending();
    final revision = ++_revision;
    final request = _request = Completer<void>();
    final offset = more ? _nextOffset : 0;
    final requestedFilters = filters;
    _hasLoaded = true;
    loading = true;
    _viewportNeedsLoad = false;
    _refreshPending = false;
    error = null;
    notifyListeners();
    if (!requestedFilters.hasRatingCriteria &&
        requestedFilters.bounds != null &&
        repository is ViewportCatalog) {
      try {
        await for (final items in (repository as ViewportCatalog).viewport(
          requestedFilters,
          cancelled: request.future,
          owner: privateOwner,
          privateOnly: privateOnly,
        )) {
          if (_disposed || revision != _revision) return;
          final ordered = orderResults(items);
          if (!listEquals(places, ordered)) places = ordered;
          hasMore = false;
          notifyListeners();
        }
      } catch (_) {
        if (!_disposed && revision == _revision) error = 'catalog_load_failed';
      }
      if (_disposed || revision != _revision) return;
      loading = false;
      _request = null;
      if (!request.isCompleted) request.complete();
      notifyListeners();
      if (_refreshPending) unawaited(load());
      return;
    }
    final privateMatches =
        !requestedFilters.hasRatingCriteria &&
            searchAcrossBounds &&
            privateOwner != null &&
            requestedFilters.search.trim().isNotEmpty &&
            offset == 0
        ? _findPrivatePlaces(requestedFilters, request.future)
        : Future.value(const <SuggestedPlace>[]);
    final result = requestedFilters.hasRatingCriteria
        ? await repository.queryRatingPage(
            requestedFilters,
            cursor: more ? _nextRatingCursor : null,
            cancelled: request.future,
          )
        : (await repository.queryPlaces(
            requestedFilters,
            offset: offset,
            forceRefresh: force,
            cancelled: request.future,
          )).map<RatingPlacePage>(
            (items) =>
                (places: items, nextCursor: null, rankingAvailable: null),
          );
    final matchingPrivate = await privateMatches;
    if (_disposed || revision != _revision) return;
    var restartRanking = false;
    result.fold(
      (failure) {
        if (requestedFilters.hasRatingCriteria) {
          restartRanking = more && failure.statusCode == 409;
          if (!more || restartRanking) {
            places = const [];
            hasMore = false;
            ratingRankingAvailable = null;
          }
          if (restartRanking) return;
        }
        error = 'catalog_load_failed';
        if (matchingPrivate.isNotEmpty) {
          places = [
            ...matchingPrivate,
            ...places.where((place) => !place.id.startsWith('private:')),
          ];
        }
      },
      (page) {
        final items = page.places;
        final next = {
          if (more)
            for (final p in places) p.id: p,
          for (final p in matchingPrivate) p.id: p,
          for (final p in items) p.id: p,
        }.values.toList(growable: false);
        final cap = maxPlaces ?? next.length;
        final ordered = orderResults(next.take(cap).toList(growable: false));
        if (!listEquals(places, ordered)) places = ordered;
        _nextOffset = offset + items.length;
        _nextRatingCursor = page.nextCursor;
        ratingRankingAvailable = page.rankingAvailable;
        hasMore =
            (maxPlaces == null || places.length < maxPlaces!) &&
            (requestedFilters.hasRatingCriteria
                ? page.nextCursor != null
                : items.length >= requestedFilters.pageSize.clamp(1, 100));
      },
    );
    _request = null;
    loading = false;
    if (!request.isCompleted) request.complete();
    notifyListeners();
    if (_refreshPending || restartRanking) unawaited(load());
  }

  Future<List<SuggestedPlace>> _findPrivatePlaces(
    PlaceFilters filters,
    Future<void> cancelled,
  ) async {
    final catalog = repository;
    if (catalog is! ViewportCatalog) return const [];
    try {
      final matches = await (catalog as ViewportCatalog)
          .viewport(
            filters.copyWith(bounds: '-180,-85,180,85'),
            owner: privateOwner,
            privateOnly: true,
            cancelled: cancelled,
          )
          .first;
      return matches.take(filters.pageSize).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  List<SuggestedPlace> orderResults(List<SuggestedPlace> results) => results;

  @override
  void dispose() {
    _disposed = true;
    cancelPending();
    _changes.cancel();
    _debounce?.cancel();
    searchController.dispose();
    mapController.dispose();
    super.dispose();
  }
}
