import 'dart:convert';
import 'dart:math' as math;

import '../../domain/entities/place_catalog.dart';
import 'retained_places.dart';

typedef CellPage = ({List<PlaceRow> rows, bool limited});
typedef CompactFetch = Future<PlaceRow> Function(PlaceRow request);

/// One batched fetch at a time. Overlapping views reuse committed cells.
/// A superseded view skips queued work, including the surrounding buffer.
class DiscoveryCells {
  DiscoveryCells(
    this.fetch, {
    this.budget = 15000000,
    this.maxEntries = 192,
    this.ttl = const Duration(seconds: 45),
  });
  final CompactFetch fetch;
  final int budget, maxEntries;
  final Duration ttl;
  final _pages = <String, ({CellPage page, int size, DateTime expires})>{};
  int bytes = 0;
  int get length => _pages.length;
  Future<void> _tail = Future.value();
  String? _revision;
  int _epoch = 0;
  (double, double)? _center;
  void clear() {
    _epoch++;
    _center = null;
    _pages.clear();
    bytes = 0;
  }

  void _put(String key, CellPage page) {
    final size =
        512 +
        page.rows.length * 384 +
        utf8.encode(jsonEncode(page.rows)).length * 3;
    bytes -= _pages.remove(key)?.size ?? 0;
    if (size > budget) return;
    while (bytes + size > budget || _pages.length >= maxEntries) {
      bytes -= _pages.remove(_pages.keys.first)!.size;
    }
    _pages[key] = (page: page, size: size, expires: DateTime.now().add(ttl));
    bytes += size;
  }

  static PlaceRow filters(PlaceFilters f) => {
    if (f.categories.isNotEmpty) 'categories': f.categories.toList()..sort(),
    if (f.categoryGroups.isNotEmpty)
      'groups': f.categoryGroups.toList()..sort(),
    if (f.vibes.isNotEmpty) 'vibes': f.vibes.toList()..sort(),
    'governorate': ?f.geography.governorateId,
    'area': ?f.geography.areaId,
    'brand': ?f.brandId,
  };
  static List<List<int>> cover(List<double> box) {
    final [w, s, e, n] = box;
    if (e < w) return [];
    for (var level = 0; level <= 11; level++) {
      final step = .01 * (1 << level);
      final left = (w / step).floor(),
          right = (e / step).ceil(),
          bottom = (s / step).floor(),
          top = (n / step).ceil();
      if ((right - left) * (top - bottom) > 12) continue;
      final cells = [
        for (int i = left; i < right; i++)
          for (int j = bottom; j < top; j++) [level, i, j],
      ];
      double distance(List<int> c) =>
          math.pow(c[1] + .5 - (e + w) / 2 / step, 2).toDouble() +
          math.pow(c[2] + .5 - (s + n) / 2 / step, 2);
      return cells..sort((a, b) => distance(a).compareTo(distance(b)));
    }
    return [];
  }

  Future<CellPage> read(
    PlaceFilters f,
    bool Function() obsolete, {
    void Function(CellPage)? preview,
  }) {
    final epoch = _epoch;
    final task = _tail.then((_) async {
      const empty = (rows: <PlaceRow>[], limited: true);
      if (obsolete() || epoch != _epoch) return empty;
      final box = f.bounds!.split(',').map(double.parse).toList();
      final cells = cover(box);
      if (cells.isEmpty) return empty;
      final center = ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2);
      final previous = _center;
      _center = center;
      final args = filters(f);
      String key(List<int> cell) => jsonEncode([args, cell]);
      final result = <String, PlaceRow>{};
      bool limited = false;
      void add(CellPage page) {
        limited |= page.limited;
        for (final r in page.rows) {
          final lat = r['latitude'] as num, lng = r['longitude'] as num;
          if (lng >= box[0] && lng <= box[2] && lat >= box[1] && lat <= box[3])
            result[r['id'] as String] = r;
        }
      }

      final missing = <List<int>>[];
      for (final c in cells) {
        final k = key(c), entry = _pages.remove(k);
        if (entry != null && entry.expires.isAfter(DateTime.now())) {
          _pages[k] = entry;
          add(entry.page);
        } else {
          bytes -= entry?.size ?? 0;
          missing.add(c);
        }
      }
      if (missing.isNotEmpty) {
        if (result.isNotEmpty) {
          preview?.call((rows: result.values.toList(), limited: true));
        }
        // Fill spare slots in this batch only. A predicted cell must never
        // change the visible page's density flag or be persisted.
        final visibleCount = missing.length;
        if (previous != null &&
            visibleCount < 12 &&
            maxEntries > cells.length) {
          final dx = center.$1 - previous.$1, dy = center.$2 - previous.$2;
          final step = .01 * (1 << cells.first[0]);
          if (math.max(dx.abs(), dy.abs()) >= step * .1 &&
              math.max(dx.abs(), dy.abs()) <= step * 3) {
            final horizontal = dx.abs() >= dy.abs();
            final used = cells.map(key).toSet();
            for (final [level, x, y] in cells) {
              final next = [
                level,
                x + (horizontal ? dx.sign.toInt() : 0),
                y + (horizontal ? 0 : dy.sign.toInt()),
              ];
              final id = key(next);
              if (used.add(id) &&
                  !_pages.containsKey(id) &&
                  next[1].abs() <= 18000 &&
                  next[2].abs() <= 9000) {
                missing.add(next);
                if (missing.length == 12 || missing.length == visibleCount + 2)
                  break;
              }
            }
          }
        }
        final reply = await fetch({'mode': 'cells', 'cells': missing, ...args});
        if (epoch != _epoch) return empty;
        final pages = reply['pages'] as List;
        if (pages.length != missing.length)
          throw const FormatException('Missing cell');
        if (_revision != null && _revision != reply['revision']) {
          _pages.clear();
          bytes = 0;
          result.clear();
          limited = visibleCount != cells.length;
        }
        _revision = reply['revision'] as String;
        for (var i = 0; i < pages.length; i++) {
          final page = (
            rows: (pages[i]['rows'] as List).cast<PlaceRow>(),
            limited: pages[i]['limited'] == true,
          );
          _put(key(missing[i]), page);
          if (i < visibleCount) add(page);
        }
      }
      return (rows: result.values.toList(), limited: limited);
    });
    _tail = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }
}
