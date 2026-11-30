import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/road_exploration_map_layer.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_road_network.dart';
import 'meetup_search_provider.dart';

class MeetupRoadExploration extends ValueNotifier<RoadExplorationFrame?> {
  MeetupRoadExploration() : super(null);

  static const _interval = Duration(milliseconds: 110);
  static const colors = [
    '#9460F2',
    '#168CC5',
    '#00A37A',
    '#DF7740',
    '#E45893',
    '#647BDE',
  ];

  final _roads = <int, (int, MeetupRoadEdge)>{};
  final _shared = <int>{};
  Timer? _timer;
  Completer<void>? _cancel;
  (String, String)? _batch;
  bool _reduced = false;
  bool _fading = false;
  bool _completed = false;

  void setReducedMotion(bool reduced, MeetupSearchProvider search) {
    if (_reduced == reduced) return;
    _reduced = reduced;
    synchronize(search);
  }

  void synchronize(MeetupSearchProvider search) {
    final current = search.search;
    final account = search.account;
    if (_reduced ||
        !search.active ||
        !search.inputsVerified ||
        search.offline ||
        search.staleSearch ||
        search.failure != null ||
        current == null ||
        account == null) {
      clear();
      return;
    }
    final batch = (current.id, current.latestBatchId);
    if (!search.running || search.busy) {
      if (_batch != batch) return;
      switch (current.status) {
        case MeetupSearchStatus.completed:
        case MeetupSearchStatus.partial:
        case MeetupSearchStatus.exhausted:
        case MeetupSearchStatus.limitReached:
          if (_completed) return;
          _completed = true;
          if (_cancel != null) {
            // Results are already usable. A response in flight may briefly
            // overlap their pin entrance, including on very fast searches.
            _timer = Timer(const Duration(milliseconds: 1250), () {
              clear(keepBatch: true);
            });
          } else {
            _fade();
          }
        default:
          clear(keepBatch: true);
      }
      return;
    }
    if (_batch == batch) return;
    clear();
    _batch = batch;
    final pending = _cancel = Completer<void>();
    unawaited(_load(search, account, batch, pending));
  }

  Future<void> _load(
    MeetupSearchProvider search,
    String account,
    (String, String) batch,
    Completer<void> pending,
  ) async {
    final response = await search.repository.roadExpansion(
      account,
      search.id,
      batch.$1,
      batch.$2,
      cancelled: pending.future,
    );
    if (!identical(_cancel, pending)) return;
    _stopRequest();
    _timer?.cancel();
    _timer = null;
    final networks = response.fold<List<MeetupRoadNetwork>>(
      (_) => const [],
      (value) => value,
    );
    if (networks.isEmpty) return;
    final availableStages = networks.fold(
      0,
      (count, network) =>
          network.batches.length > count ? network.batches.length : count,
    );
    final stages = _completed ? availableStages.clamp(0, 3) : availableStages;
    if (stages == 0) return;
    final strength = (search.search?.batchSequence ?? 1) > 1 ? .65 : 1.0;
    var step = 0;
    void advance() {
      final index = step ~/ 2;
      final leading = <int>{};
      final tips = <RoadExplorationTip>[];
      if (index < stages) {
        for (final network in networks) {
          if (index >= network.batches.length) continue;
          final edges = network.batches[index];
          for (final edge in edges) {
            final found = _roads.putIfAbsent(
              edge.id,
              () => (network.slot, edge),
            );
            if (found.$1 != network.slot) _shared.add(edge.id);
            leading.add(edge.id);
          }
          for (final edge in edges.take(2)) {
            tips.add((
              point: _along(edge.points, step.isEven ? .48 : .94),
              color: colors[network.slot],
            ));
          }
        }
      } else {
        _timer?.cancel();
        _timer = null;
        if (_completed) {
          _fade();
          return;
        }
      }
      value = (
        lines: [
          for (final MapEntry(:key, :value) in _roads.entries)
            (
              points: value.$2.points,
              color: colors[value.$1],
              kind: _shared.contains(key)
                  ? 'shared'
                  : leading.contains(key)
                  ? 'front'
                  : 'visited',
            ),
        ],
        tips: tips,
        opacity: strength,
      );
      step++;
    }

    _timer = Timer.periodic(_interval, (_) => advance());
    advance();
  }

  static LatLng _along(List<LatLng> points, double fraction) {
    double distance(LatLng a, LatLng b) =>
        (a.latitude - b.latitude).abs() + (a.longitude - b.longitude).abs();
    var length = 0.0;
    for (var i = 1; i < points.length; i++) {
      length += distance(points[i - 1], points[i]);
    }
    var remaining = length * fraction;
    for (var i = 1; i < points.length; i++) {
      final from = points[i - 1], to = points[i];
      final segment = distance(from, to);
      if (segment > 0 && remaining <= segment) {
        final t = remaining / segment;
        return LatLng(
          from.latitude + (to.latitude - from.latitude) * t,
          from.longitude + (to.longitude - from.longitude) * t,
        );
      }
      remaining -= segment;
    }
    return points.last;
  }

  void _stopRequest() {
    _cancel?.complete();
    _cancel = null;
  }

  void _fade() {
    if (_fading) return;
    _stopRequest();
    _timer?.cancel();
    _timer = null;
    final frame = value;
    if (frame == null) return;
    _fading = true;
    _timer = Timer.periodic(_interval, (timer) {
      if (timer.tick == 4) {
        clear(keepBatch: true);
        return;
      }
      value = (
        lines: frame.lines,
        tips: const [],
        opacity: frame.opacity * (1 - timer.tick / 4),
      );
    });
  }

  void clear({bool keepBatch = false}) {
    if (!keepBatch) _batch = null;
    _stopRequest();
    _timer?.cancel();
    _timer = null;
    _fading = false;
    _completed = false;
    _roads.clear();
    _shared.clear();
    value = null;
  }

  @override
  void dispose() {
    _stopRequest();
    _timer?.cancel();
    super.dispose();
  }
}
