import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

class DiscoverPagingConfig {
  const DiscoverPagingConfig({
    this.pageSize = 20,
    this.prefetch = 5,
    this.cachePages = 5,
    this.viewportBuffer = .2,
    this.expansionKm = 30,
    this.centralFraction = .35,
    this.cameraDebounce = const Duration(milliseconds: 400),
  }) : assert(pageSize > 0 && pageSize < 499),
       assert(prefetch > 0 && prefetch < pageSize),
       assert(cachePages >= 3),
       assert(viewportBuffer > 0 && viewportBuffer < 1),
       assert(centralFraction > 0 && centralFraction < 1),
       assert(expansionKm >= 0);

  final int pageSize, prefetch, cachePages;
  final double viewportBuffer, expansionKm, centralFraction;
  final Duration cameraDebounce;

  DiscoverViewport firstScope(
    DiscoverViewport visible, {
    required bool ranked,
  }) => !ranked && visible.width * visible.height > .025
      ? visible.centered(centralFraction)
      : visible;
}

typedef _Scope = ({DiscoverViewport? bounds, DiscoverViewport? excluding});
typedef _Position = ({int scope, DiscoverCardCursor? after});

class _CardFeed {
  _CardFeed(this.scopes, this.filters, this.preferRating);

  final List<_Scope> scopes;
  final PlaceFilters filters;
  final bool preferRating;
  // One small resume cursor per logical page. Eviction never changes indices.
  final starts = <_Position>[];
  final cache = <int, List<SuggestedPlace>>{};
  _Position next = (scope: 0, after: null);
  int length = 0;
  bool? rankingAvailable;
  bool get hasMore => next.scope < scopes.length;
}

/// Route-local cache over SQLite cursor pages. Indexed widgets only hold the
/// cards they display. The selected card can be held separately by the route.
class DiscoverCardPager extends ChangeNotifier {
  DiscoverCardPager(this.config);
  final DiscoverPagingConfig config;
  _CardFeed? _feed;
  Future<void>? _work;
  Completer<void> _cancel = Completer<void>();
  bool _ready = false;
  bool _dead = false;
  int _center = 0;
  bool failed = false;
  int generation = 0;

  int get length => _feed?.length ?? 0;
  bool get hasMore => _ready && (_feed?.hasMore ?? false);
  bool get busy => _work != null;
  bool? get rankingAvailable => _feed?.rankingAvailable;
  int get cachedCards =>
      _feed?.cache.values.fold<int>(0, (sum, page) => sum + page.length) ?? 0;

  SuggestedPlace? at(int index) {
    if (index < 0 || index >= length) return null;
    return _feed?.cache[index ~/ config.pageSize]?[index % config.pageSize];
  }

  int indexOf(String? id) {
    final feed = _feed;
    if (feed == null || id == null) return -1;
    for (final page in feed.cache.entries) {
      final index = page.value.indexWhere((place) => place.id == id);
      if (index >= 0) return page.key * config.pageSize + index;
    }
    return -1;
  }

  void invalidate({bool discard = false}) {
    _cancel.complete();
    _cancel = Completer<void>();
    _ready = false;
    failed = false;
    if (discard) {
      _feed = null;
      generation++;
    }
  }

  Future<bool> replace(
    DiscoverViewportCatalog source,
    PlaceFilters filters,
    DiscoverViewport visible, {
    required bool preferRating,
  }) async {
    invalidate();
    final token = _cancel;
    final first = config.firstScope(
      visible,
      ranked: preferRating || filters.topRated,
    );
    final scopes = <_Scope>[(bounds: first, excluding: null)];
    if (!identical(first, visible)) {
      scopes.add((bounds: visible, excluding: first));
    }
    var previous = visible;
    for (final multiplier in [1, 3, 8]) {
      final bounds = visible.expanded(
        config.viewportBuffer * multiplier,
        maxKm: config.expansionKm,
      );
      if (bounds.key == previous.key) continue;
      scopes.add((bounds: bounds, excluding: previous));
      previous = bounds;
    }
    if (filters.geography.governorateId != null ||
        filters.geography.areaId != null ||
        filters.brandId != null) {
      // An explicitly chosen locality/brand remains searchable even if the
      // map is in another city. Nearby expansion itself stays bounded.
      scopes.add((bounds: null, excluding: previous));
    }
    final fresh = _CardFeed(scopes, filters, preferRating);
    while (_work != null && !token.isCompleted) {
      await _work;
    }
    if (_dead || token.isCompleted) return false;
    await _run(() async {
      try {
        await _append(source, fresh, token);
        if (_dead || token.isCompleted) return;
        _feed = fresh;
        _center = 0;
        _ready = true;
        generation++;
      } catch (error, stack) {
        if (!token.isCompleted) Error.throwWithStackTrace(error, stack);
      }
    }, notify: false);
    return _ready && !token.isCompleted;
  }

  Future<void> _run(
    Future<void> Function() operation, {
    bool notify = true,
  }) async {
    final future = operation();
    // The tracked future absorbs the error for queued replacement readers.
    // The caller still receives the operation error for its own status.
    _work = future.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    try {
      await future;
    } finally {
      _work = null;
      if (!_dead && notify) notifyListeners();
    }
  }

  Future<void> ensure(
    DiscoverViewportCatalog source,
    int index, {
    bool retry = false,
    bool more = false,
  }) async {
    _center = index.clamp(0, length > 0 ? length - 1 : 0);
    final feed = _feed;
    if (!_ready || _dead || feed == null || busy || failed && !retry) return;
    final center = _center;
    final page = center ~/ config.pageSize;
    final before = (_center - 2).clamp(0, _center) ~/ config.pageSize;
    final after =
        (_center + 2).clamp(_center, length > 0 ? length - 1 : 0) ~/
        config.pageSize;
    final missing = [page, before, after]
        .where(
          (key) => key < feed.starts.length && !feed.cache.containsKey(key),
        )
        .firstOrNull;
    final append =
        feed.hasMore && (more || _center >= length - config.prefetch);
    if (missing == null && !append) return;
    final token = _cancel;
    failed = false;
    await _run(() async {
      try {
        if (missing != null) {
          final (cards, _) = await _read(
            source,
            feed,
            feed.starts[missing],
            token,
          );
          if (!token.isCompleted) {
            if (cards.isEmpty) throw StateError('Catalog page changed');
            feed.cache[missing] = cards;
            _trim(feed);
          }
        } else {
          await _append(source, feed, token);
        }
      } catch (_) {
        if (!token.isCompleted) failed = true;
      }
    });
    // Recheck demand if the user moved during the read or a neighbor needs
    // restoring before forward prefetch.
    if (!_dead &&
        !token.isCompleted &&
        !failed &&
        (missing != null || center != _center)) {
      await ensure(source, _center, more: more);
    }
  }

  Future<void> _append(
    DiscoverViewportCatalog source,
    _CardFeed feed,
    Completer<void> token,
  ) async {
    final start = feed.next;
    final (cards, next) = await _read(source, feed, start, token);
    if (token.isCompleted) return;
    feed.next = next;
    if (cards.isEmpty) return;
    final page = feed.starts.length;
    feed.starts.add(start);
    feed.cache[page] = cards;
    feed.length += cards.length;
    _trim(feed);
  }

  Future<(List<SuggestedPlace>, _Position)> _read(
    DiscoverViewportCatalog source,
    _CardFeed feed,
    _Position start,
    Completer<void> token,
  ) async {
    final cards = <SuggestedPlace>[];
    var position = start;
    while (cards.length < config.pageSize &&
        position.scope < feed.scopes.length &&
        !token.isCompleted) {
      final scope = feed.scopes[position.scope];
      final result = await source.browseCards(
        feed.filters,
        viewport: scope.bounds,
        excluding: scope.excluding,
        after: position.after,
        limit: config.pageSize - cards.length,
        preferRating: position.scope == 0 && feed.preferRating,
        cancelled: () => token.isCompleted,
      );
      feed.rankingAvailable = result.rankingAvailable;
      cards.addAll(result.places);
      position = result.next == null
          ? (scope: position.scope + 1, after: null)
          : (scope: position.scope, after: result.next);
    }
    return (cards, position);
  }

  void _trim(_CardFeed feed) {
    final center = _center ~/ config.pageSize;
    while (feed.cache.length > config.cachePages) {
      final farthest = feed.cache.keys.reduce(
        (a, b) => (a - center).abs() > (b - center).abs() ? a : b,
      );
      feed.cache.remove(farthest);
    }
  }

  @override
  void dispose() {
    _dead = true;
    invalidate();
    super.dispose();
  }
}
