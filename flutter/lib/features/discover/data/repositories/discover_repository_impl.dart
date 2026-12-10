import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode, kIsWeb, debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/cache/cache_policy.dart';
import 'package:yalla_5roga/core/cache/cached_remote.dart';
import 'package:yalla_5roga/core/cache/ttl_cache.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/network/remote_guard.dart';
import 'package:yalla_5roga/core/network/request_deduper.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_scope.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot_download.dart'
    if (dart.library.io) 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot_download_io.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/data/datasources/local_catalog_search.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_rating_statistics.dart';

part 'discover_catalog_sync.dart';

class DiscoverRepositoryImpl
    implements
        DiscoverRepository,
        CatalogInstallationControl,
        DiscoverLocalCatalog,
        DiscoverViewportCatalog,
        PlaceGeographyCatalog,
        ViewportCatalog {
  DiscoverRepositoryImpl({
    required this.remote,
    required this.networkInfo,
    this.local,
    this.catalogPreferences,
    this.catalogFreshness = const Duration(
      minutes: int.fromEnvironment(
        'DISCOVER_CATALOG_CHECK_MINUTES',
        defaultValue: 15,
      ),
    ),
    this.allowReplayBootstrap = const bool.fromEnvironment(
      'DISCOVER_ALLOW_CATALOG_REPLAY',
    ),
  });

  final DiscoverRemoteDataSource remote;
  final NetworkInfo networkInfo;
  final PlacesLocalStore? local;
  final SharedPreferences? catalogPreferences;
  final Duration catalogFreshness;
  final bool allowReplayBootstrap;
  final _reads = RequestDeduper();
  final _changes = StreamController<void>.broadcast();
  final _installation =
      StreamController<CatalogInstallationProgress?>.broadcast();

  @override
  Stream<CatalogInstallationProgress?> get catalogInstallation =>
      _installation.stream;
  @override
  CatalogInstallationProgress? get currentCatalogInstallation => _progress;
  CatalogInstallationProgress? _progress;
  DateTime? _progressPublished;

  void _reportInstallation(CatalogInstallationProgress? progress) {
    final previous = _progress;
    if (progress != null &&
        progress.initial == previous?.initial &&
        progress.replacement == previous?.replacement &&
        progress.downloadedBytes == null &&
        previous?.downloadedBytes != null) {
      progress = CatalogInstallationProgress(
        phase: progress.phase,
        fraction: progress.fraction,
        downloadedBytes: previous!.downloadedBytes,
        totalBytes: previous.totalBytes,
        eta: progress.eta,
        initial: progress.initial,
        replacement: progress.replacement,
      );
    }
    _progress = progress;
    if (progress == null && previous == null) return;
    final now = DateTime.now();
    if (progress != null &&
        progress.phase == previous?.phase &&
        _progressPublished != null &&
        now.difference(_progressPublished!) <
            const Duration(milliseconds: 350)) {
      return;
    }
    _progressPublished = now;
    _installation.add(progress);
  }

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
    if ((await catalogCoverage()).complete) {
      return _localRecommendationSample(
        _homeKey,
        const PlaceFilters(),
        forceRefresh: forceRefresh,
      );
    }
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
    final lat = latitude.toStringAsFixed(2);
    final lng = longitude.toStringAsFixed(2);
    final key = '$_homeKey:$lat,$lng';
    if ((await catalogCoverage()).complete) {
      return _localRecommendationSample(
        key,
        PlaceFilters(latitude: latitude, longitude: longitude, radiusKm: 5),
      );
    }
    final epoch = _catalogEpoch;
    return cachedRemote(
      networkInfo: networkInfo,
      cache: _recommendations,
      key: key,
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

  Future<Either<Failure, List<SuggestedPlace>>> _localRecommendationSample(
    String key,
    PlaceFilters filters, {
    bool forceRefresh = false,
  }) async {
    final cached = _recommendations.get(key);
    if (cached != null && !forceRefresh) return Right(cached);
    final result = await _query(filters, limit: 96);
    return result.map((places) {
      final candidates = List<SuggestedPlace>.of(places)..shuffle();
      final sample = candidates.take(24).toList(growable: false);
      _recommendations.set(key, sample);
      return sample;
    });
  }

  void invalidatePlaceRatings(
    String placeId,
    PlaceRatingStatistics statistics,
  ) {
    final epoch = _catalogEpoch;
    unawaited(
      _writeCatalog(
        epoch,
        () async => local?.updateRatings(placeId, statistics),
      ).catchError((_) {}).whenComplete(() {
        if (epoch == _catalogEpoch) _changes.add(null);
      }),
    );
    _placeCache.invalidate(placeId);
    _placesCache.invalidate();
    _viewportCache.invalidate();
    _recommendations.invalidate();
    _savedCache.invalidate();
    _knownPlaces.remove(placeId);
  }

  CatalogSyncState? _catalogState;
  int _catalogEpoch = 0;
  Future<void> _catalogWrites = Future.value();
  Future<void> _catalogReady = Future.value();
  DateTime? _nextVersionCheck;
  DateTime? _catalogRetryAt;
  int _catalogFailures = 0;
  Future<void>? _checkingVersion;
  bool _catalogNoticePending = false;
  bool _versionRequestStarted = false;
  bool _catalogForeground = true;
  bool _catalogPollingEnabled = false;
  bool _catalogWakePending = false;
  bool _initialCatalog = false;
  bool _replacementCatalog = false;
  bool get _showCatalogDeltaProgress =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  Timer? _catalogRefresh;
  Timer? _catalogRetry;
  Completer<void>? _catalogCancellation;
  Future<void>? get _catalogDownloadCancellation =>
      _catalogCancellation?.future;
  String get _pauseKey => 'catalog.pause.${local?.catalogStorageScope}';
  String get _retryKey => 'catalog.retry.${local?.catalogStorageScope}';
  bool _manualPause = false;
  bool _controlRestored = false;
  Future<void>? _retryingCatalog;
  Future<void>? _pausePersistence;

  @override
  Stream<void> get catalogChanges => _changes.stream;

  @override
  Future<void> checkCatalogVersion({bool force = false}) {
    final current = _checkingVersion;
    if (current != null) {
      _catalogNoticePending |= force && _versionRequestStarted;
      return current;
    }
    _catalogNoticePending = force;
    return _checkingVersion = _checkCatalogUpdates().whenComplete(() {
      _versionRequestStarted = false;
      _checkingVersion = null;
      _scheduleCatalogRefresh();
    });
  }

  void catalogForegroundChanged(bool foreground) {
    _catalogForeground = foreground;
    _catalogPollingEnabled = true;
    if (foreground) {
      final wake = _catalogWakePending;
      _catalogWakePending = false;
      unawaited(checkCatalogVersion(force: wake));
    } else {
      _catalogRefresh?.cancel();
      _catalogRetry?.cancel();
    }
  }

  void catalogUpdateReceived() {
    if (_catalogForeground) {
      unawaited(checkCatalogVersion(force: true));
    } else {
      _catalogWakePending = true;
    }
  }

  void _scheduleCatalogRefresh() {
    _catalogRefresh?.cancel();
    if (!_catalogPollingEnabled || !_catalogForeground || _manualPause) return;
    if (catalogFreshness <= Duration.zero) return;
    final now = DateTime.now();
    if (_catalogRetryAt?.isAfter(now) ?? false) return;
    final remaining = _nextVersionCheck?.difference(now);
    final delay = remaining != null && remaining > Duration.zero
        ? remaining
        : catalogFreshness;
    _catalogRefresh = Timer(delay, () => unawaited(checkCatalogVersion()));
  }

  void _restoreCatalogControl() {
    if (_controlRestored) return;
    _controlRestored = true;
    _manualPause = catalogPreferences?.getBool(_pauseKey) ?? false;
    final next = catalogPreferences?.getInt(_retryKey);
    if (next != null)
      _catalogRetryAt = DateTime.fromMillisecondsSinceEpoch(next);
  }

  @override
  Future<void> pauseCatalog() async {
    final phase = _progress?.phase;
    if (phase?.transferring != true &&
        phase != CatalogInstallationPhase.waiting) {
      return;
    }
    _restoreCatalogControl();
    _manualPause = true;
    final saved = _pausePersistence = _persistCatalogPreference(
      catalogPreferences?.setBool(_pauseKey, true),
    );
    suspendCatalogTransfer();
    await saved;
    await _checkingVersion;
    if (_manualPause) _reportCatalogStatus(CatalogInstallationPhase.paused);
  }

  @override
  void suspendCatalogTransfer() {
    _catalogRefresh?.cancel();
    _catalogRetry?.cancel();
    final cancellation = _catalogCancellation;
    if (cancellation != null && !cancellation.isCompleted)
      cancellation.complete();
  }

  @override
  Future<void> retryCatalog() => _retryingCatalog ??= _retryInitialCatalog()
      .whenComplete(() => _retryingCatalog = null);

  Future<void> _retryInitialCatalog() async {
    _restoreCatalogControl();
    final wasPaused = _manualPause;
    _manualPause = false;
    _catalogRetry?.cancel();
    _catalogRetryAt = null;
    _nextVersionCheck = null;
    if (wasPaused)
      await _persistCatalogPreference(catalogPreferences?.remove(_pauseKey));
    await _persistCatalogPreference(catalogPreferences?.remove(_retryKey));
    final running = _checkingVersion;
    if (running != null) await running;
    await checkCatalogVersion();
  }

  Future<void> _persistCatalogPreference(Future<bool>? operation) async {
    try {
      await operation;
    } catch (_) {
      // Allow the current operation to proceed if preferences cannot be written.
    }
  }

  void _reportCatalogStatus(CatalogInstallationPhase phase) {
    final previous = _progress;
    _reportInstallation(
      CatalogInstallationProgress(
        phase: phase,
        initial: _initialCatalog,
        replacement: _replacementCatalog,
        downloadedBytes: previous?.downloadedBytes,
        totalBytes: previous?.totalBytes,
      ),
    );
  }

  void _scheduleCatalogRetry() {
    _catalogRetry?.cancel();
    final at = _catalogRetryAt;
    if (at == null || !_catalogForeground || _manualPause) return;
    _catalogRetry = Timer(at.difference(DateTime.now()), () {
      unawaited(checkCatalogVersion());
    });
  }

  Future<void> _checkCatalogUpdates() async {
    _restoreCatalogControl();
    do {
      final force = _catalogNoticePending;
      _catalogNoticePending = false;
      _versionRequestStarted = false;
      _catalogCancellation = Completer<void>();
      try {
        if (local case final store?) {
          final coverage = await catalogCoverage();
          _initialCatalog = !coverage.complete;
          if (_progress == null) {
            final resumed = await readCatalogTransferCheckpoint(
              store.catalogStorageScope,
              includeDeltas: _showCatalogDeltaProgress,
            );
            if (resumed != null &&
                (_initialCatalog ||
                    resumed.generation != coverage.generation ||
                    BigInt.parse(resumed.revision) >
                        BigInt.parse(coverage.revision!))) {
              _replacementCatalog = !_initialCatalog;
              _progress = CatalogInstallationProgress(
                phase: CatalogInstallationPhase.manifest,
                downloadedBytes: resumed.bytes,
                totalBytes: resumed.total,
                initial: _initialCatalog,
                replacement: _replacementCatalog,
              );
            } else if (!_initialCatalog) {
              _reportCatalogStatus(CatalogInstallationPhase.ready);
            }
          }
        }
        if (_manualPause) {
          if (_initialCatalog || _replacementCatalog) {
            _reportCatalogStatus(CatalogInstallationPhase.paused);
          }
          return;
        }
        if (!_catalogForeground) return;
        await _checkVersion(force: force);
      } on CatalogTransferCancelled {
        _nextVersionCheck = null;
        await _pausePersistence;
        if (_initialCatalog || _replacementCatalog) {
          _reportCatalogStatus(
            _manualPause
                ? CatalogInstallationPhase.paused
                : CatalogInstallationPhase.waiting,
          );
        }
        if (!_manualPause && _catalogForeground) {
          _catalogRetryAt = DateTime.now().add(const Duration(seconds: 1));
          _scheduleCatalogRetry();
        }
        return;
      } catch (error, stackTrace) {
        _nextVersionCheck = null;
        if (_catalogCancellation?.isCompleted ?? false) return;
        final failure = ++_catalogFailures;
        _catalogRetryAt = DateTime.now().add(
          Duration(seconds: 5 * (1 << (failure - 1).clamp(0, 7))),
        );
        _scheduleCatalogRetry();
        if (_initialCatalog || _replacementCatalog) {
          final complete =
              _initialCatalog &&
              await catalogCoverage().then(
                (value) => value.complete,
                onError: (Object _) => false,
              );
          final connected =
              complete ||
              await networkInfo.isConnected.catchError((Object _) => true);
          _reportCatalogStatus(
            complete
                ? CatalogInstallationPhase.ready
                : error is CatalogStorageFull
                ? CatalogInstallationPhase.insufficientStorage
                : connected
                ? CatalogInstallationPhase.failed
                : CatalogInstallationPhase.waiting,
          );
        } else {
          _reportCatalogStatus(CatalogInstallationPhase.ready);
        }
        unawaited(_recordCatalogFailure(error, stackTrace, failure));
      } finally {
        _catalogCancellation = null;
      }
    } while (_catalogNoticePending);
  }

  Future<void> _recordCatalogFailure(
    Object error,
    StackTrace stack,
    int attempt,
  ) async {
    try {
      final retryAt = _catalogRetryAt;
      if (retryAt != null) {
        await catalogPreferences?.setInt(
          _retryKey,
          retryAt.millisecondsSinceEpoch,
        );
      }
      if (attempt == 1) {
        await CrashlyticsService.instance.recordError(
          StateError('Public catalog synchronization ${error.runtimeType}'),
          stack,
          reason: 'discover_catalog_sync',
        );
      }
    } catch (_) {
      // A storage or telemetry failure must not interrupt future attempts.
    }
  }

  Future<void> _checkVersion({required bool force}) async {
    final now = DateTime.now();
    if (_catalogRetryAt?.isAfter(now) ?? false) {
      if (_initialCatalog && _progress == null) {
        _reportCatalogStatus(CatalogInstallationPhase.failed);
      }
      _scheduleCatalogRetry();
      return;
    }
    if (!force && (_nextVersionCheck?.isAfter(now) ?? false)) return;
    if (!await networkInfo.isConnected) {
      if (_initialCatalog || _replacementCatalog) {
        _reportCatalogStatus(CatalogInstallationPhase.waiting);
      }
      return;
    }
    _ensureCatalogRunning();
    if (_initialCatalog)
      _reportCatalogStatus(CatalogInstallationPhase.manifest);
    _nextVersionCheck = DateTime.now().add(catalogFreshness);
    _versionRequestStarted = true;
    var head = await remote.catalogVersion();
    _ensureCatalogRunning();
    final store = local;
    if (head.compactSchemaVersion == 1 &&
        head.revision != null &&
        store != null) {
      await _syncCompactCatalog(store, head);
      if (_initialCatalog && !(await catalogCoverage()).complete) {
        throw const FormatException('A complete public catalog is unavailable');
      }
      _catalogFailures = 0;
      _catalogRetryAt = null;
      await _persistCatalogPreference(catalogPreferences?.remove(_retryKey));
      if (_initialCatalog ||
          _replacementCatalog ||
          _progress?.phase != CatalogInstallationPhase.ready) {
        _reportCatalogStatus(CatalogInstallationPhase.ready);
      }
      _replacementCatalog = false;
      return;
    }
    if (await local?.compactState() != null) return;
    _catalogFailures = 0;
    _catalogRetryAt = null;
    await _persistCatalogPreference(catalogPreferences?.remove(_retryKey));
    if (_initialCatalog) _reportCatalogStatus(CatalogInstallationPhase.failed);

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

  void _ensureCatalogRunning() {
    if (_catalogCancellation?.isCompleted ?? false) {
      throw const CatalogTransferCancelled();
    }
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
  Future<CatalogCoverage> catalogCoverage() async =>
      await local?.catalogCoverage() ??
      (complete: false, hasCatalog: false, generation: null, revision: null);

  @override
  Future<DiscoverCardPage> browseCards(
    PlaceFilters filters, {
    required bool Function() cancelled,
    DiscoverViewport? viewport,
    DiscoverViewport? excluding,
    DiscoverCardCursor? after,
    int limit = 20,
    bool preferRating = false,
  }) async {
    final store = local;
    const empty = (
      places: <SuggestedPlace>[],
      next: null,
      rankingAvailable: null,
    );
    if (store == null) return empty;
    final epoch = _catalogEpoch;
    bool obsolete() => cancelled() || epoch != _catalogEpoch;
    final page = await store.browsePage(
      filters,
      viewport: viewport,
      excluding: excluding,
      after: after,
      limit: limit,
      preferRating: preferRating,
      cancelled: obsolete,
    );
    final state = filters.topRated ? await store.compactState() : null;
    if (obsolete()) return empty;
    return (
      places: page.rows.map(remote.parsePlace).toList(),
      next: page.next,
      rankingAvailable: state == null ? null : state.priorCount > 0,
    );
  }

  @override
  Future<List<SuggestedPlace>> browseMarkers(
    PlaceFilters filters, {
    required bool Function() cancelled,
    required DiscoverViewport viewport,
    required int grid,
    required int limit,
    String? owner,
  }) async {
    final store = local;
    if (store == null) return [];
    final epoch = _catalogEpoch;
    bool superseded() => cancelled() || epoch != _catalogEpoch;
    final results = await store.browseMarkerRows(
      filters,
      viewport: viewport,
      grid: grid,
      limit: limit,
      cancelled: superseded,
    );
    if (superseded()) return [];
    final personal = owner == null
        ? const <SuggestedPlace>[]
        : await _localPersonal(
            store,
            owner,
            filters.copyWith(bounds: viewport.key),
          );
    if (superseded()) return [];
    return [...results.map(remote.parsePlace), ...personal];
  }

  @override
  Future<SuggestedPlace?> browseCard(String id) async {
    final row = await local?.browseCardRow(id);
    return row == null ? null : remote.parsePlace(row);
  }

  @override
  Future<RatingPlacePage> localPlaces(
    PlaceFilters filters, {
    String? owner,
    int offset = 0,
    int limit = 100,
    Future<void>? cancelled,
  }) async {
    final store = local;
    if (store == null) {
      return (
        places: const <SuggestedPlace>[],
        nextCursor: null,
        rankingAvailable: null,
      );
    }
    final epoch = _catalogEpoch;
    var obsolete = false;
    if (cancelled != null) unawaited(cancelled.then((_) => obsolete = true));
    bool superseded() => obsolete || epoch != _catalogEpoch;
    final cap = limit.clamp(1, 499);
    final rows = await store.places(
      filters,
      skip: offset,
      limit: cap + 1,
      cancelled: superseded,
    );
    final state = await store.compactState();
    final available = filters.topRated
        ? (state == null ? null : state.priorCount > 0)
        : null;
    if (superseded()) {
      return (
        places: const <SuggestedPlace>[],
        nextCursor: null,
        rankingAvailable: available,
      );
    }
    final personal = owner != null && offset == 0
        ? await _localPersonal(store, owner, filters)
        : const <SuggestedPlace>[];
    if (superseded()) {
      return (
        places: const <SuggestedPlace>[],
        nextCursor: null,
        rankingAvailable: available,
      );
    }
    return (
      places: [...rows.take(cap).map(remote.parsePlace), ...personal],
      nextCursor: rows.length > cap ? (offset + cap).toString() : null,
      rankingAvailable: available,
    );
  }

  Future<List<SuggestedPlace>> _localPersonal(
    PlacesLocalStore store,
    String owner,
    PlaceFilters filters,
  ) async {
    if (filters.budgets.isEmpty &&
        filters.categoryGroups.isEmpty &&
        !filters.hasGeography &&
        filters.brandId == null &&
        !filters.hasRatingCriteria &&
        filters.vibes.isEmpty) {
      try {
        final private = await store.privatePlaces(owner, filters);
        final name = filters.search.trim();
        final query = name.isEmpty ? null : CatalogSearchQuery(name);
        return private
            .where(
              (row) =>
                  query == null ||
                  query.score(CatalogSearchDocument.fromRecord(row)) > 0,
            )
            .map(remote.parsePlace)
            .where(
              (place) =>
                  filters.copyWith(search: '').matches(place.toOutingPlace()),
            )
            .toList();
      } catch (_) {
        // Public results remain usable if private storage cannot open.
      }
    }
    return [];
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
  static const _maxViewportPages = 6;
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
      final download = await _regionRecords(
        bounds,
        superseded,
        cancelled,
        _maxViewportPages,
      );
      if (!superseded()) {
        yield download.rows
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
          : await store.places(filters, limit: 500, cancelled: superseded);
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
    if ((await store.catalogCoverage()).complete) {
      if (cached.isEmpty && !superseded()) yield cached;
      return;
    }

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
      var remaining = _maxViewportPages;
      for (final region in missing) {
        if (remaining == 0) break;
        if (superseded() || !await networkInfo.isConnected) return;
        final download = await _regionRecords(
          region.key,
          superseded,
          cancelled,
          remaining,
        );
        remaining -= download.pages;
        final timer = kDebugMode ? (Stopwatch()..start()) : null;
        if (superseded()) return;
        if (download.complete) {
          await store.completeRegion(region, download.rows);
        } else {
          await store.seed('place', download.rows);
        }
        if (kDebugMode) {
          debugPrint(
            'Map SQLite bulk upsert ${timer!.elapsedMilliseconds} ms rows=${download.rows.length}',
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

  Future<({List<Map<String, dynamic>> rows, bool complete, int pages})>
  _regionRecords(
    String bounds,
    bool Function() obsolete,
    Future<void> cancelled,
    int limit,
  ) async {
    final records = <String, Map<String, dynamic>>{};
    final cursors = <String>{};
    String? cursor;
    var pages = 0;
    do {
      if (obsolete()) throw const NetworkException();
      final page = await remote.areaPage(
        bounds,
        cursor,
        compact: true,
        cancelled: cancelled,
      );
      pages++;
      for (final row in page.rows) {
        records[row['id'] as String] = row;
      }
      cursor = page.cursor;
      if (cursor != null && !cursors.add(cursor)) {
        throw const FormatException('Repeated viewport cursor');
      }
    } while (cursor != null && pages < limit);
    return (
      rows: records.values.toList(),
      complete: cursor == null,
      pages: pages,
    );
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
      final store = local;
      if (store != null && await store.compactState() != null) {
        return Right(
          CatalogGeography.fromJson({
            'countries': await store.definitions('country'),
            'governorates': await store.definitions('governorate'),
            'areas': await store.definitions('area'),
          }),
        );
      }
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
    final singular = switch (kind) {
      'vibes' => 'vibe',
      'brands' => 'brand',
      'category_groups' => 'category_group',
      _ => 'category',
    };
    final records = await local?.definitions(singular) ?? [];
    if (epoch != _catalogEpoch) {
      return const Left(NetworkFailure('Catalog changed'));
    }
    if ((!forceRefresh && records.isNotEmpty) ||
        kind == 'brands' ||
        kind == 'category_groups' ||
        await local?.compactState() != null) {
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
  }) async {
    if (filters.compact && await local?.compactState() != null) {
      final page = await localPlaces(
        filters,
        offset: offset,
        limit: filters.pageSize,
        cancelled: cancelled,
      );
      return Right(page.places);
    }
    return filters.compact
        ? _viewport(filters, offset, forceRefresh, cancelled)
        : _query(
            filters,
            offset: offset,
            limit: filters.pageSize,
            forceRefresh: forceRefresh,
            cancelled: cancelled,
          );
  }

  @override
  Future<Either<Failure, RatingPlacePage>> queryRatingPage(
    PlaceFilters filters, {
    String? cursor,
    Future<void>? cancelled,
  }) async {
    await _catalogReady;
    if (await local?.compactState() != null) {
      return Right(
        await localPlaces(
          filters,
          offset: int.tryParse(cursor ?? '') ?? 0,
          limit: filters.pageSize,
          cancelled: cancelled,
        ),
      );
    }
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
    if ((await catalogCoverage()).complete ||
        localOnly && (records.isNotEmpty || await local?.open() != null)) {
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
    if (!forceRefresh &&
        (await catalogCoverage()).complete &&
        epoch == _catalogEpoch) {
      return record == null
          ? const Left(ServerFailure('Public place unavailable', null, 404))
          : Right(cached!);
    }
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
  List<Place> catalogPlaces() => [
    for (final place in _knownPlaces.values)
      if (place.status == 'active') place.toOutingPlace(),
  ];

  @override
  void clearCache() => _savedCache.invalidate();
}
