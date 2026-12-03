import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/cache/cache_policy.dart';
import 'package:yalla_5roga/core/cache/cached_remote.dart';
import 'package:yalla_5roga/core/cache/ttl_cache.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/network/remote_guard.dart';
import 'package:yalla_5roga/core/network/request_deduper.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_scope.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_rating_statistics.dart';

class DiscoverRepositoryImpl
    implements
        DiscoverRepository,
        OfflinePlaceCatalog,
        PlaceGeographyCatalog,
        ViewportCatalog {
  DiscoverRepositoryImpl({
    required this.remote,
    required this.networkInfo,
    this.local,
  });

  final DiscoverRemoteDataSource remote;
  final NetworkInfo networkInfo;
  final PlacesLocalStore? local;
  final _reads = RequestDeduper();
  final _changes = StreamController<void>.broadcast();
  final _knownPlaces = <String, SuggestedPlace>{};
  static const _interval = Duration(hours: 24);
  final _recommendations = TtlCache<List<SuggestedPlace>>(
    ttl: CachePolicy.placeRecommendations,
    maxEntries: 12,
  );
  static const _homeKey = 'placeRecommendations';

  @override
  List<SuggestedPlace>? cachedRecommendations() =>
      _recommendations.getStale(_homeKey);

  @override
  Future<List<SuggestedPlace>?> restoreRecommendations() async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    try {
      final snapshot = await local?.recommendations();
      if (epoch == _catalogEpoch &&
          snapshot != null &&
          cachedRecommendations() == null) {
        _recommendations.set(
          _homeKey,
          snapshot.places.map(remote.parsePlace).toList(growable: false),
          fetchedAt: snapshot.fetchedAt,
        );
      }
    } catch (_) {
      // A disk cache failure should leave the normal HTTPS read available.
    }
    final cached = cachedRecommendations();
    if (cached != null) return cached;
    try {
      final rows = await local?.places(const PlaceFilters(), limit: 8) ?? [];
      return epoch != _catalogEpoch || rows.isEmpty
          ? null
          : rows.map(remote.parsePlace).toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getRecommendations({
    bool forceRefresh = false,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _recommendations,
      key: _homeKey,
      deduper: _reads,
      forceRefresh: forceRefresh,
      offlineRead: true,
      fetch: () async {
        final rows = await remote.recommendations();
        _requireCurrentCatalog(epoch);
        unawaited(
          _writeCatalog(
            epoch,
            () async => local?.storeRecommendations(rows),
          ).catchError((_) {}),
        );
        return rows.map(remote.parsePlace).toList(growable: false);
      },
    );
  }

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getNearbyRecommendations({
    required double latitude,
    required double longitude,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    final lat = latitude.toStringAsFixed(2);
    final lng = longitude.toStringAsFixed(2);
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _recommendations,
      key: '$_homeKey:$lat,$lng',
      deduper: _reads,
      offlineRead: true,
      fetch: () async {
        final rows = await remote.recommendations(
          latitude: lat,
          longitude: lng,
        );
        _requireCurrentCatalog(epoch);
        return rows.map(remote.parsePlace).toList(growable: false);
      },
    );
  }

  void invalidatePlaceRatings(
    String placeId,
    PlaceRatingStatistics statistics,
  ) {
    unawaited(
      _writeCatalog(
        _catalogEpoch,
        () async => local?.updateRatings(placeId, statistics),
      ).catchError((_) {}),
    );
    _placeCache.invalidate(placeId);
    _placesCache.invalidate();
    _viewportCache.invalidate();
    _recommendations.invalidate();
    _savedCache.invalidate();
    _knownPlaces.remove(placeId);
    _changes.add(null);
  }

  CatalogSyncState? _catalogState;
  int _catalogEpoch = 0;
  Future<void> _catalogWrites = Future.value();
  Future<void> _catalogReady = Future.value();
  DateTime? _nextVersionCheck;
  Future<void>? _checkingVersion;
  bool _catalogNoticePending = false;

  @override
  Stream<void> get catalogChanges => _changes.stream;

  @override
  Future<void> checkCatalogVersion({bool force = false}) {
    _catalogNoticePending = _catalogNoticePending || force;
    return _checkingVersion ??= _checkCatalogUpdates().whenComplete(
      () => _checkingVersion = null,
    );
  }

  Future<void> _checkCatalogUpdates() async {
    do {
      final force = _catalogNoticePending;
      _catalogNoticePending = false;
      try {
        await _checkVersion(force: force);
      } catch (_) {
        _nextVersionCheck = null;
      }
    } while (_catalogNoticePending);
  }

  Future<void> _checkVersion({required bool force}) async {
    final now = DateTime.now();
    if (!force && (_nextVersionCheck?.isAfter(now) ?? false)) return;
    if (!await networkInfo.isConnected) return;
    _nextVersionCheck = now.add(const Duration(minutes: 15));
    CatalogVersion head;
    try {
      head = await remote.catalogVersion();
    } catch (_) {
      _nextVersionCheck = null;
      return;
    }

    final previous = _catalogState ?? await local?.state();
    if (previous?.generation == head.generation &&
        previous?.version == head.version) {
      return;
    }

    var cursor = previous?.cursor;
    var reset = previous?.generation != head.generation || cursor == null;
    final changes = <Map<String, dynamic>>[];
    if (!reset) {
      try {
        // The device holds a bounded viewport cache. A large backlog is cheaper
        // to rebuild from the current viewport than to replay in full.
        for (var page = 0; page < 6; page++) {
          final feed = await remote.catalogChanges(cursor);
          if (feed['generation'] != head.generation) {
            reset = true;
            head = await remote.catalogVersion();
            break;
          }
          if (feed['reset_required'] == true) {
            reset = true;
            break;
          }
          final next = feed['cursor'] as String;
          final more = feed['has_more'] as bool;
          if (next.isEmpty) throw const ParseException();
          changes.addAll(
            (feed['changes'] as List).cast<Map<String, dynamic>>(),
          );
          if (!more) {
            cursor = next;
            break;
          }
          if (next == cursor || page == 5) {
            reset = true;
            break;
          }
          cursor = next;
        }
      } catch (_) {
        reset = true;
      }
    }

    final state = (
      generation: head.generation,
      version: head.version,
      cursor: reset ? head.cursor : cursor,
    );
    _catalogEpoch++;
    _invalidatePublicCaches();
    final snapshots = remote.invalidateCachedCatalog().catchError((_) {});
    final operation = Future.wait([_catalogWrites, _regionQueue])
        .then((_) async {
          await local?.reconcile(
            state,
            changes: reset ? const [] : changes,
            reset: reset,
          );
          await snapshots;
          _catalogState = state;
        });
    _catalogReady = _catalogWrites = _regionQueue = operation.catchError((_) {
      _nextVersionCheck = null;
    });
    await _catalogReady;
    _changes.add(null);
  }

  void _invalidatePublicCaches() {
    _viewportCache.invalidate();
    _definitionsCache.invalidate();
    _geographyCache.invalidate();
    _placeCache.invalidate();
    _placesCache.invalidate();
    _recommendations.invalidate();
    _savedCache.invalidate();
    _knownPlaces.clear();
    _demandRetryAfter = null;
  }

  Future<void> _writeCatalog(int epoch, Future<void> Function() action) {
    final operation = _catalogWrites.then((_) async {
      if (epoch == _catalogEpoch) await action();
    });
    _catalogWrites = operation.catchError((_) {});
    return operation;
  }

  void _requireCurrentCatalog(int epoch) {
    if (epoch != _catalogEpoch) throw const NetworkException('Catalog changed');
  }

  @override
  Future<({double lat, double lng, double? accuracy})?> previousFix(
    String owner,
  ) async {
    final row = await local?.previousFix(owner);
    if (row == null) return null;
    return (
      lat: row['lat'] as double,
      lng: row['lng'] as double,
      accuracy: row['accuracy'] as double?,
    );
  }

  @override
  Future<void> rememberFix(
    String owner,
    double lat,
    double lng,
    double? accuracy,
    DateTime measured,
  ) async {
    await local?.rememberFix(owner, lat, lng, accuracy, measured);
  }

  int _regionRevision = 0;
  Future<void> _regionQueue = Future.value();

  @override
  Future<void> savePrivate(String owner, SuggestedPlace p) =>
      local!.savePrivate(
        owner,
        p.id,
        p.name,
        p.latitude!,
        p.longitude!,
        p.categoryId,
        p.address,
      );
  @override
  Future<void> deletePrivate(String owner, String id) =>
      local!.deletePrivate(owner, id);

  @override
  Stream<List<SuggestedPlace>> viewport(
    PlaceFilters filters, {
    required Future<void> cancelled,
    String? owner,
    bool privateOnly = false,
  }) async* {
    await _catalogReady;
    final epoch = _catalogEpoch;
    var obsolete = false;
    unawaited(cancelled.then((_) => obsolete = true));
    bool superseded() => obsolete || epoch != _catalogEpoch;
    final store = local;
    final bounds = filters.bounds!;
    if (store == null || await store.open() == null) {
      if (privateOnly) {
        yield [];
        return;
      }
      if (!await networkInfo.isConnected) {
        yield [];
        return;
      }
      final rows = await _regionRecords(bounds, superseded, cancelled);
      if (!superseded()) {
        yield rows
            .map(remote.parsePlace)
            .where((p) => filters.matches(p.toOutingPlace()))
            .toList();
      }
      return;
    }
    Future<List<SuggestedPlace>> snapshot() async {
      final timer = kDebugMode ? (Stopwatch()..start()) : null;
      final rows = privateOnly
          ? <Map<String, dynamic>>[]
          : await store.places(filters, limit: -1);
      var private = <Map<String, dynamic>>[];
      if (owner != null) {
        try {
          private = await store.privatePlaces(owner, filters);
        } catch (_) {
          if (privateOnly) rethrow;
        }
      }
      if (kDebugMode) {
        debugPrint(
          'Map SQLite viewport ${timer!.elapsedMilliseconds} ms rows=${rows.length + private.length}',
        );
      }
      return [
        ...rows.map(remote.parsePlace),
        ...private
            .map(remote.parsePlace)
            .where((p) => filters.matches(p.toOutingPlace())),
      ];
    }

    final before = _regionRevision;
    final cached = await snapshot();
    if (superseded()) return;
    if (cached.isNotEmpty || privateOnly) yield cached;
    if (privateOnly) return;

    // Serialize overlapping geographic reads, then subtract coverage inside the lock.
    final operation = _regionQueue.then((_) async {
      if (superseded()) return;
      final missing = await store.missing(bounds);
      RequestDiagnostics.instance.recordLocal(
        method: 'GET',
        endpoint: '/api/places',
        feature: 'Discover',
        source: 'PlacesLocalStore',
        outcome: missing.isEmpty
            ? RequestOutcome.cache
            : RequestOutcome.cacheMiss,
      );
      for (final region in missing) {
        if (superseded() || !await networkInfo.isConnected) return;
        final rows = await _regionRecords(region.key, superseded, cancelled);
        final timer = kDebugMode ? (Stopwatch()..start()) : null;
        if (superseded()) return;
        await store.completeRegion(region, rows);
        if (kDebugMode) {
          debugPrint(
            'Map SQLite bulk upsert ${timer!.elapsedMilliseconds} ms rows=${rows.length}',
          );
        }
        _regionRevision++;
      }
      if (missing.isNotEmpty && !superseded()) await store.evictOutside(bounds);
    });
    _regionQueue = operation.catchError((_) {});
    await operation;
    if (!superseded() && (before != _regionRevision || cached.isEmpty)) {
      final refreshed = await snapshot();
      if (!superseded()) yield refreshed;
    }
  }

  Future<List<Map<String, dynamic>>> _regionRecords(
    String bounds,
    bool Function() obsolete,
    Future<void> cancelled,
  ) async {
    final records = <String, Map<String, dynamic>>{};
    final cursors = <String>{};
    String? cursor;
    do {
      if (obsolete()) throw const NetworkException();
      final page = await remote.areaPage(
        bounds,
        cursor,
        compact: true,
        cancelled: cancelled,
      );
      for (final row in page.rows) {
        records[row['id'] as String] = row;
      }
      cursor = page.cursor;
      if (cursor != null && !cursors.add(cursor)) {
        throw const FormatException('Repeated viewport cursor');
      }
    } while (cursor != null);
    return records.values.toList();
  }

  final _savedCache = TtlCache<List<SuggestedPlace>>(ttl: CachePolicy.discover);
  @override
  Future<Either<Failure, List<SuggestedPlace>>> getSavedPlaces({
    bool forceRefresh = false,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    final owner = remote.savedPlacesOwner;
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _savedCache,
      key: 'discoverSavedPlaces:$owner',
      forceRefresh: forceRefresh,
      offlineRead: true,
      fetch: () async {
        final places = await remote.savedPlaces();
        _requireCurrentCatalog(epoch);
        if (owner != remote.savedPlacesOwner) throw const AuthException();
        return places;
      },
    );
  }

  @override
  Future<Either<Failure, void>> setPlaceSaved(String id, bool saved) async {
    if (id.startsWith('private:')) {
      return const Left(NetworkFailure('Device-local place'));
    }
    final owner = remote.savedPlacesOwner;
    if (owner == null) return const Left(AuthFailure());
    final result = await guardRemote(
      networkInfo,
      () => remote.setSaved(id, saved, owner: owner),
      reason: 'savePlace',
    );
    if (result.isRight() && remote.savedPlacesOwner == owner) {
      _savedCache.invalidate();
    }
    return result;
  }

  final _definitionsCache = TtlCache<List<CatalogDefinition>>(ttl: _interval);
  final _geographyCache = TtlCache<CatalogGeography>(ttl: _interval);

  @override
  Future<Either<Failure, CatalogGeography>> getGeography({
    bool forceRefresh = false,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    try {
      final record = (await local?.definitions('geography'))?.firstOrNull;
      if (record != null && epoch == _catalogEpoch && !forceRefresh) {
        return Right(CatalogGeography.fromJson(record));
      }
    } catch (_) {
      // An incomplete disk cache can be rebuilt from the public hierarchy.
    }
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _geographyCache,
      key: 'placeGeography',
      deduper: _reads,
      forceRefresh: forceRefresh,
      offlineRead: true,
      fetch: () async {
        _requireCurrentCatalog(epoch);
        final data = await remote.geography();
        final geography = CatalogGeography.fromJson(data);
        _requireCurrentCatalog(epoch);
        await _writeCatalog(
          epoch,
          () async => local?.seed('geography', [
            {...data, 'id': 'hierarchy'},
          ]),
        );
        _requireCurrentCatalog(epoch);
        return geography;
      },
    );
  }

  @override
  Future<Either<Failure, List<CatalogDefinition>>> getDefinitions(
    String kind, {
    bool forceRefresh = false,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    final singular = kind == 'vibes' ? 'vibe' : 'category';
    final records = await local?.definitions(singular) ?? [];
    if (epoch != _catalogEpoch) {
      return const Left(NetworkFailure('Catalog changed'));
    }
    if (!forceRefresh && records.isNotEmpty) {
      return Right(records.map(CatalogDefinition.fromJson).toList());
    }
    final result = await cachedRemote(
      networkInfo: networkInfo,
      cache: _definitionsCache,
      key: 'placeDefinitions:$kind',
      deduper: _reads,
      forceRefresh: forceRefresh,
      offlineRead: true,
      fetch: () async {
        final rows = await remote.definitionRecords(kind);
        _requireCurrentCatalog(epoch);
        await _writeCatalog(epoch, () async => local?.seed(singular, rows));
        _requireCurrentCatalog(epoch);
        return rows.map(CatalogDefinition.fromJson).toList();
      },
    );
    return records.isEmpty || epoch != _catalogEpoch
        ? result
        : result.fold(
            (_) => Right(records.map(CatalogDefinition.fromJson).toList()),
            Right.new,
          );
  }

  @override
  Future<Either<Failure, List<SuggestedPlace>>> queryPlaces(
    PlaceFilters filters, {
    int offset = 0,
    bool forceRefresh = false,
    Future<void>? cancelled,
  }) => filters.compact
      ? _viewport(filters, offset, forceRefresh, cancelled)
      : _query(
          filters,
          offset: offset,
          limit: filters.pageSize,
          forceRefresh: forceRefresh,
          cancelled: cancelled,
        );

  @override
  Future<Either<Failure, RatingPlacePage>> queryRatingPage(
    PlaceFilters filters, {
    String? cursor,
    Future<void>? cancelled,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    return guardRemote(
      networkInfo,
      () async {
        final result = await remote.ratingPage(
          filters.query(cursor: cursor),
          cancelled: cancelled,
        );
        _requireCurrentCatalog(epoch);
        return result;
      },
      reason: 'discoverRatingPage',
      offlineRead: true,
    );
  }

  final _viewportCache = TtlCache<List<SuggestedPlace>>(
    ttl: const Duration(minutes: 5),
    maxEntries: 32,
  );

  Future<Either<Failure, List<SuggestedPlace>>> _viewport(
    PlaceFilters filters,
    int offset,
    bool forceRefresh,
    Future<void>? cancelled,
  ) async {
    await _catalogReady;
    final key = filters.key(offset);
    final fresh = _viewportCache.get(key);
    if (!forceRefresh && fresh != null) return Right(fresh);

    final epoch = _catalogEpoch;
    var obsolete = false;
    if (cancelled != null) unawaited(cancelled.then((_) => obsolete = true));
    final result = await guardRemote(
      networkInfo,
      () async {
        final rows = await remote.queryRecords(
          filters.query(offset: offset),
          useSnapshots: false,
          cancelled: cancelled,
        );
        return rows.map(remote.parsePlace).toList(growable: false);
      },
      reason: 'discoverViewport',
      offlineRead: true,
    );
    if (obsolete || epoch != _catalogEpoch) {
      return const Left(NetworkFailure('Viewport superseded'));
    }
    return result.fold(
      (failure) async {
        final stale = _viewportCache.getStale(key);
        if (stale != null) return Right(stale);
        try {
          final rows = await local?.places(
            filters,
            skip: offset,
            limit: filters.pageSize,
          );
          if (rows != null && rows.isNotEmpty) {
            if (epoch != _catalogEpoch) {
              return const Left(NetworkFailure('Catalog changed'));
            }
            return Right(rows.map(remote.parsePlace).toList(growable: false));
          }
        } catch (_) {
          // A failed disk fallback must still complete the viewport request.
        }
        return Left(failure);
      },
      (places) async {
        _viewportCache.set(key, places);
        _remember(places);
        return Right(places);
      },
    );
  }

  Future<Either<Failure, List<SuggestedPlace>>> _query(
    PlaceFilters filters, {
    int offset = 0,
    required int limit,
    bool featured = false,
    OutingVibe? vibe,
    bool localOnly = false,
    bool forceRefresh = false,
    Future<void>? cancelled,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    var obsolete = false;
    if (cancelled != null) unawaited(cancelled.then((_) => obsolete = true));
    final records =
        await local?.places(
          filters,
          skip: offset,
          limit: limit,
          featured: featured,
          vibe: vibe,
        ) ??
        [];
    List<SuggestedPlace> convert(List<Map<String, dynamic>> rows) {
      final places = rows.map(remote.parsePlace).toList(growable: false);
      _remember(places);
      return places;
    }

    if (epoch != _catalogEpoch) {
      return const Left(NetworkFailure('Catalog changed'));
    }
    if (localOnly && (records.isNotEmpty || await local?.open() != null)) {
      if (epoch != _catalogEpoch) {
        return const Left(NetworkFailure('Catalog changed'));
      }
      return Right(convert(records));
    }

    final params = {
      ...filters.query(offset: offset),
      'limit': limit.clamp(1, 100),
      if (featured) 'featured': 'true',
      if (vibe != null) 'vibe': vibe.name,
    };
    final key = RequestDeduper.keyFor(
      method: 'GET',
      path: 'places',
      query: params,
    );
    final result = await cachedRemote(
      networkInfo: networkInfo,
      cache: _placesCache,
      key: key,
      deduper: _reads,
      forceRefresh: forceRefresh,
      offlineRead: true,
      reason: 'discoverQuery',
      fetch: () async {
        if (obsolete) throw const NetworkException();
        _requireDemandAvailable();
        try {
          final hasLocalStore = await local?.open() != null;
          final rows = await RequestScope.run(
            () => remote.queryRecords(
              params,
              useSnapshots: !hasLocalStore,
              cancelled: cancelled,
            ),
            origin: 'DiscoverRepositoryImpl',
            trigger: offset > 0
                ? 'pagination'
                : filters.search.trim().isNotEmpty
                ? 'search'
                : null,
          );
          if (obsolete) throw const NetworkException();
          _requireCurrentCatalog(epoch);
          await _writeCatalog(epoch, () async => local?.seed('place', rows));
          _requireCurrentCatalog(epoch);
          return convert(rows);
        } catch (error) {
          if (error is NetworkException &&
              !obsolete &&
              epoch == _catalogEpoch) {
            _holdFailedDemand();
          }
          rethrow;
        }
      },
    );
    return records.isEmpty || epoch != _catalogEpoch
        ? result
        : result.fold((_) => Right(convert(records)), Right.new);
  }

  static const _demandBackoff = Duration(seconds: 15);
  DateTime? _demandRetryAfter;
  void _requireDemandAvailable() {
    if (_demandRetryAfter?.isAfter(DateTime.now()) ?? false) {
      throw const NetworkException();
    }
  }

  void _holdFailedDemand() {
    _demandRetryAfter = DateTime.now().add(_demandBackoff);
  }

  void _remember(Iterable<SuggestedPlace> items) {
    for (final place in items) {
      _knownPlaces[place.id] = place;
    }
    while (_knownPlaces.length > 160) {
      _knownPlaces.remove(_knownPlaces.keys.first);
    }
  }

  final _placesCache = TtlCache<List<SuggestedPlace>>(
    ttl: _interval,
    maxEntries: 48,
  );
  final _placeCache = TtlCache<SuggestedPlace>(ttl: _interval, maxEntries: 96);

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getNearbyPlaces({
    required double latitude,
    required double longitude,
    OutingVibe? vibe,
  }) => _query(
    PlaceFilters(latitude: latitude, longitude: longitude, radiusKm: 5),
    limit: 6,
    vibe: vibe,
    localOnly: true,
  );

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getPlaces({
    OutingVibe? vibe,
    bool forceRefresh = false,
  }) => _query(
    const PlaceFilters(),
    limit: 12,
    vibe: vibe,
    forceRefresh: forceRefresh,
  );

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getFeaturedPlaces({
    bool forceRefresh = false,
  }) => _query(const PlaceFilters(), limit: 6, featured: true, localOnly: true);

  @override
  Future<Either<Failure, SuggestedPlace>> getPlace(
    String placeId, {
    bool forceRefresh = false,
  }) async {
    await _catalogReady;
    final epoch = _catalogEpoch;
    final record = await local?.place(placeId);
    final cached = record == null
        ? _knownPlaces[placeId]
        : remote.parsePlace(record);
    final online = await networkInfo.isConnected;
    if (epoch != _catalogEpoch) {
      return const Left(NetworkFailure('Catalog changed'));
    }
    if (cached != null &&
        (!online ||
            !forceRefresh && record?.containsKey('place_images') == true)) {
      return Right(cached);
    }

    final result = await cachedRemote(
      networkInfo: networkInfo,
      cache: _placeCache,
      key: placeId,
      forceRefresh: forceRefresh,
      deduper: _reads,
      offlineRead: true,
      fetch: () async {
        try {
          if (!forceRefresh) _requireDemandAvailable();
          final row = await remote.placeRecord(
            placeId,
            useSnapshots: await local?.open() == null,
          );
          _requireCurrentCatalog(epoch);
          final place = remote.parsePlace(row);
          if (place.status == 'active') {
            await _writeCatalog(
              epoch,
              () async => local?.seed('place', [row], detailed: true),
            );
          } else {
            await _writeCatalog(epoch, () async => local?.removePlace(placeId));
            _knownPlaces.remove(placeId);
          }
          _requireCurrentCatalog(epoch);
          return place;
        } on NetworkException {
          if (epoch == _catalogEpoch) _holdFailedDemand();
          rethrow;
        }
      },
    );
    if (epoch != _catalogEpoch) {
      return const Left(NetworkFailure('Catalog changed'));
    }
    return result.fold((failure) async {
      if (failure.statusCode == 404 || failure.statusCode == 410) {
        _invalidatePublicCaches();
        await _writeCatalog(epoch, () async => local?.removePlace(placeId));
        await remote.invalidateCachedCatalog().catchError((_) {});
      } else if (cached != null &&
          (failure is NetworkFailure || (failure.statusCode ?? 0) >= 500)) {
        return Right(cached);
      }
      return Left(failure);
    }, (place) async => Right(place));
  }

  @override
  Stream<List<SuggestedPlace>> placesForOfflineRegion(String bounds) async* {
    await _catalogReady;
    final epoch = _catalogEpoch;
    final store = local;
    if (store == null || await store.open() == null) {
      throw StateError('Offline catalog storage unavailable');
    }
    String? cursor;
    do {
      if (!await networkInfo.isConnected) throw const NetworkException();
      final page = await remote.areaPage(bounds, cursor);
      _requireCurrentCatalog(epoch);
      await _writeCatalog(
        epoch,
        () => store.seed('place', page.rows, detailed: true),
      );
      _requireCurrentCatalog(epoch);
      yield page.rows.map(remote.parsePlace).toList();
      cursor = page.cursor;
    } while (cursor != null);
  }

  @override
  List<Place> catalogPlaces() => [
    for (final place in _knownPlaces.values)
      if (place.status == 'active') place.toOutingPlace(),
  ];

  @override
  void clearCache() => _savedCache.invalidate();
}
