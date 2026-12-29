part of 'discover_repository_impl.dart';

class _NearbyCatalog {
  _NearbyCatalog(this.repo);
  final DiscoverRepositoryImpl repo;
  static final movementMeters = const int.fromEnvironment(
    'DISCOVER_MOVEMENT_METERS',
    defaultValue: 800,
  ).clamp(150, 5000);
  static final radius = const int.fromEnvironment(
    'DISCOVER_NEARBY_RADIUS_METERS',
    defaultValue: 5000,
  ).clamp(250, 15000);
  static final limit = const int.fromEnvironment(
    'DISCOVER_NEARBY_LIMIT',
    defaultValue: 5000,
  ).clamp(1, 5000);
  late final store = RetainedPlaces(
    repo.local!,
    limit: limit,
    target: const int.fromEnvironment(
      'DISCOVER_CACHE_BYTES',
      defaultValue: 100000000,
    ).clamp(10000000, 500000000),
  );
  Duration get nextCheck {
    final due = _retry ?? _last?.add(repo.catalogFreshness);
    if (due == null) return repo.catalogFreshness;
    final remaining = due.difference(DateTime.now());
    return remaining < const Duration(seconds: 1)
        ? const Duration(seconds: 1)
        : remaining;
  }

  late final cells = DiscoveryCells((q) => repo.remote.compact(q));
  String? get uid => repo.accountId?.call();
  List<double>? _fix;
  DateTime? _last, _retry;
  String? _lastOwner;
  Future<void> _pending = Future.value();
  int _failures = 0;

  Future<void> sync({
    bool force = false,
    List<double>? fix,
    bool forget = false,
  }) {
    if (forget) {
      _fix = null;
      _last = null;
      cells.clear();
    }
    if (fix != null) {
      final point = fix.map((v) => (v * 1000).round() / 1000).toList();
      final old = _fix;
      if (old == null ||
          ((old[0] - point[0]).abs() * 111000 > movementMeters ||
              (old[1] - point[1]).abs() * 96000 > movementMeters)) {
        _fix = point;
        force = true;
      }
    }
    if (force) cells.clear();
    final owner = uid;
    return _pending = _pending
        .then((_) async {
          if (uid != owner) return;
          final now = DateTime.now();
          final local = await store.ready();
          if (local == null) return;
          if (forget || _lastOwner != owner) {
            _lastOwner = owner;
            _last = null;
            _retry = null;
            await store.switchAccount(owner);
          }
          if (!force &&
              (_last != null &&
                      now.difference(_last!) < repo.catalogFreshness ||
                  _retry?.isAfter(now) == true))
            return;
          if (!await repo.networkInfo.isConnected) {
            _retry = now.add(const Duration(minutes: 1));
            return;
          }
          final point = _fix;
          final prior = await store.state(owner);
          var historyFailed = false;
          if (owner != null) {
            try {
              final historyCursor = prior?['history_cursor'] as String?;
              final history = await repo.remote.compact({
                'cursor': ?historyCursor,
              }, history: true);
              if (uid != owner) return;
              await store.apply(
                owner,
                history,
                history: true,
                cursor: historyCursor,
              );
            } catch (_) {
              // A temporary account API failure must not prevent public refresh.
              if (uid != owner || point == null) rethrow;
              historyFailed = true;
            }
          }
          if (point != null && identical(point, _fix)) {
            final anchor = store.scope(jsonEncode([point, radius, limit]));
            final cursor = prior?['anchor'] == anchor
                ? (prior?['cursor'] as String?)
                : null;
            final page = await repo.remote.compact({
              'mode': 'nearby',
              'radius': radius,
              'limit': limit,
              'center': point,
              'cursor': ?cursor,
            });
            if (uid != owner || !identical(point, _fix)) return;
            await store.apply(
              owner,
              page,
              history: false,
              cursor: cursor,
              anchor: anchor,
            );
            if (prior?['revision'] != page['revision']) {
              cells.clear();
              repo._catalogEpoch++;
              repo._invalidatePublicCaches();
            }
          }
          if (uid != owner) return;
          if (historyFailed) {
            repo._changes.add(null);
            throw StateError('History sync pending');
          }
          _last = now;
          _retry = null;
          _failures = 0;
          repo._changes.add(null);
        })
        .catchError((Object error) {
          _retry = DateTime.now().add(
            Duration(seconds: 15 << (_failures++).clamp(0, 5)),
          );
          if (kDebugMode)
            debugPrint(
              'Local discovery refresh deferred (${error.runtimeType})',
            );
        });
  }

  Stream<NearbyPage> browse(
    PlaceFilters f,
    Future<void> cancelled,
    String? privateOwner,
  ) async* {
    var obsolete = false;
    unawaited(cancelled.then((_) => obsolete = true));
    final account = uid;
    bool stopped() => obsolete || uid != account;
    final private = privateOwner == null
        ? <SuggestedPlace>[]
        : await repo._localPersonal(repo.local!, privateOwner, f);
    final offline = !await repo.networkInfo.isConnected;
    final query = offline && f.search.isEmpty
        ? f.copyWith(clearBounds: true)
        : f;
    List<PlaceRow> local = [];
    try {
      local = await store.query(account, query, cap: 161);
    } catch (_) {
      // A failed local upgrade must not block a connected lookup.
    }
    if (stopped()) return;
    if (local.isNotEmpty || private.isNotEmpty || offline) {
      yield (
        places: [...private, ...local.take(160).map(repo.remote.parsePlace)],
        limited: true,
        offline: offline,
      );
    }
    if (offline || stopped()) return;
    final CellPage page;
    try {
      if (f.search.trim().isNotEmpty || f.bounds == null) {
        final response = await repo.remote.compact({
          'mode': 'search',
          'text': f.search.trim(),
          if (f.rankingLatitude != null && f.rankingLongitude != null)
            'center': [f.rankingLatitude, f.rankingLongitude],
          if (f.bounds != null)
            'bounds': f.bounds!.split(',').map(double.parse).toList(),
          ...DiscoveryCells.filters(f),
        }, cancelled: cancelled);
        page = (
          rows: (response['rows'] as List).cast<PlaceRow>(),
          limited: response['limited'] == true,
        );
      } else {
        final preview = Completer<CellPage?>();
        final current = cells.read(f, stopped, preview: preview.complete);
        unawaited(
          current.then<void>(
            (_) {
              if (!preview.isCompleted) preview.complete(null);
            },
            onError: (Object _) {
              if (!preview.isCompleted) preview.complete(null);
            },
          ),
        );
        final partial = await preview.future;
        if (partial != null && !stopped()) {
          yield (
            places: [
              ...private,
              ...partial.rows.take(160).map(repo.remote.parsePlace),
            ],
            limited: true,
            offline: false,
          );
        }
        page = await current;
      }
    } catch (_) {
      if (!stopped())
        yield (
          places: [...private, ...local.take(160).map(repo.remote.parsePlace)],
          limited: true,
          offline: true,
        );
      return;
    }
    if (stopped()) return;
    final orderedRows = _prioritizeCenter(page.rows, f);
    final map = {
      for (final p in private) p.id: p,
      for (final row in orderedRows.take(320))
        row['id'] as String: repo.remote.parsePlace(row),
    };
    if (page.limited && f.search.isNotEmpty) {
      for (final row in local) {
        map.putIfAbsent(row['id'] as String, () => repo.remote.parsePlace(row));
      }
    }
    // A complete server page is authoritative, including removals.
    yield (
      places: map.values.toList(),
      limited: page.limited || map.length > 160 || page.rows.length > 320,
      offline: false,
    );
  }

  List<PlaceRow> _prioritizeCenter(List<PlaceRow> rows, PlaceFilters f) {
    final centerLat = f.rankingLatitude;
    final centerLng = f.rankingLongitude;
    if (rows.length <= 320 || centerLat == null || centerLng == null) {
      return rows;
    }
    double squaredDistance(PlaceRow row) {
      final lat = (row['latitude'] as num?)?.toDouble();
      final lng = (row['longitude'] as num?)?.toDouble();
      if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
        return double.infinity;
      }
      final dLat = lat - centerLat;
      final dLng = lng - centerLng;
      return dLat * dLat + dLng * dLng;
    }

    return List<PlaceRow>.of(rows)
      ..sort((a, b) => squaredDistance(a).compareTo(squaredDistance(b)));
  }
}
