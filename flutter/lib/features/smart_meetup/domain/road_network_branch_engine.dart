import 'dart:math' as math;

import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';

import 'entities/meetup_road_network.dart';

/// Preprocessed real-street segment with cumulative distances precomputed once
/// per fetch so animation frames avoid `sqrt` recalculation and orphan checks.
class _PreparedSegment {
  _PreparedSegment({
    required this.id,
    required this.originKey,
    required this.tier,
    required this.shared,
    required this.startProgress,
    required this.endProgress,
    required this.points,
    required this.cumulative,
  });

  final String id;
  final String originKey;
  final RoadBranchTier tier;
  final bool shared;
  final double startProgress;
  final double endProgress;
  final List<List<double>> points;
  final List<double> cumulative;

  double get totalLength => cumulative.last;

  /// Returns a progressive prefix of the real road polyline for [fraction] in (0, 1].
  List<List<double>>? slice(double fraction) {
    if (fraction <= 0 || points.length < 2) return null;
    if (fraction >= 1 || totalLength <= 0) return points;
    final target = fraction * totalLength;
    final nextIndex = cumulative.indexWhere((d) => d >= target, 1);
    if (nextIndex < 0) return points;
    final prevDist = cumulative[nextIndex - 1];
    final segLen = cumulative[nextIndex] - prevDist;
    final ratio = segLen <= 0
        ? 1.0
        : ((target - prevDist) / segLen).clamp(0.0, 1.0);
    final prev = points[nextIndex - 1];
    final next = points[nextIndex];
    return [
      ...points.take(nextIndex),
      [
        prev[0] + (next[0] - prev[0]) * ratio,
        prev[1] + (next[1] - prev[1]) * ratio,
      ],
    ];
  }

  /// Short bright wavefront slice near the advancing tip.
  List<List<double>>? leadingTip(double fraction) {
    if (fraction <= 0 ||
        fraction >= 1 ||
        points.length < 2 ||
        totalLength <= 0) {
      return null;
    }
    final head = fraction * totalLength;
    final tail = math.max(0.0, (fraction - 0.34) * totalLength);
    final start = _interpolateAt(tail);
    final end = _interpolateAt(head);
    final result = <List<double>>[start];
    for (var i = 1; i < points.length - 1; i++) {
      final d = cumulative[i];
      if (d > tail && d < head) result.add(points[i]);
    }
    result.add(end);
    return result.length >= 2 ? result : null;
  }

  List<double> _interpolateAt(double dist) {
    if (dist <= 0) return points.first;
    if (dist >= totalLength) return points.last;
    final nextIndex = cumulative.indexWhere((d) => d >= dist, 1);
    if (nextIndex < 0) return points.last;
    final prevDist = cumulative[nextIndex - 1];
    final segLen = cumulative[nextIndex] - prevDist;
    final ratio = segLen <= 0
        ? 1.0
        : ((dist - prevDist) / segLen).clamp(0.0, 1.0);
    final prev = points[nextIndex - 1];
    final next = points[nextIndex];
    return [
      prev[0] + (next[0] - prev[0]) * ratio,
      prev[1] + (next[1] - prev[1]) * ratio,
    ];
  }
}

/// Pure, testable engine that validates connectivity, deduplicates overlapping
/// street segments across origins, sequences primary trunks and secondary
/// intersection branches, and produces MapLibre frames without fabricating roads.
class RoadNetworkBranchEngine {
  RoadNetworkBranchEngine(MeetupRoadNetwork network)
    : _available = network.available,
      _segments = _prepare(network);

  final bool _available;
  final List<_PreparedSegment> _segments;

  static const defaultColor = '#9460F2';
  static const selfColorKey = 'self';

  bool get hasRoads => _available && _segments.isNotEmpty;
  int get segmentCount => _segments.length;

  /// Canonical undirected coordinate key (~1.1 m grid precision).
  static String canonicalKey(List<List<double>> coords) {
    final first = coords.first;
    final last = coords.last;
    final a = '${first[0].toStringAsFixed(5)},${first[1].toStringAsFixed(5)}';
    final b = '${last[0].toStringAsFixed(5)},${last[1].toStringAsFixed(5)}';
    return a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';
  }

  static bool _validCoord(List<double> c) =>
      c.length >= 2 &&
      c[0].isFinite &&
      c[1].isFinite &&
      c[1].abs() <= 85.051129 &&
      c[0].abs() <= 180;

  static List<_PreparedSegment> _prepare(MeetupRoadNetwork network) {
    if (!network.available || network.segments.isEmpty) return const [];

    // 1. Keep only valid segments with >= 2 valid coordinates.
    final validById = <String, RoadNetworkSegment>{};
    for (final segment in network.segments) {
      if (segment.coordinates.length < 2) continue;
      if (!segment.coordinates.every(_validCoord)) continue;
      validById.putIfAbsent(segment.id, () => segment);
    }
    if (validById.isEmpty) return const [];

    // 2. Enforce intersection connectivity: keep only roots and segments whose
    //    parentId chain reaches a valid root (same originKey or cross-origin merge).
    final connectedMemo = <String, bool>{};
    final visiting = <String>{};
    bool isConnected(String id) {
      if (connectedMemo[id] case final cached?) return cached;
      if (!visiting.add(id)) return false; // cycle guard
      final seg = validById[id];
      final result = switch (seg) {
        null => false,
        RoadNetworkSegment(parentId: null) => true,
        RoadNetworkSegment(:final parentId?) =>
          validById.containsKey(parentId) && isConnected(parentId),
      };
      visiting.remove(id);
      connectedMemo[id] = result;
      return result;
    }

    // 3. Deduplicate overlapping segments while marking shared roads across origins.
    final deduped = <String, ({RoadNetworkSegment seg, Set<String> origins})>{};
    final order = <String>[];
    for (final seg in validById.values) {
      if (!isConnected(seg.id)) continue;
      final key = canonicalKey(seg.coordinates);
      final existing = deduped[key];
      if (existing == null) {
        deduped[key] = (seg: seg, origins: {seg.originKey});
        order.add(key);
      } else {
        existing.origins.add(seg.originKey);
        final upgradedShared =
            existing.seg.shared || seg.shared || existing.origins.length > 1;
        final upgradedTier =
            existing.seg.tier == RoadBranchTier.primary ||
                seg.tier == RoadBranchTier.primary
            ? RoadBranchTier.primary
            : RoadBranchTier.secondary;
        final pickEarlier = seg.startProgress < existing.seg.startProgress;
        deduped[key] = (
          seg: RoadNetworkSegment(
            id: existing.seg.id,
            originKey: pickEarlier ? seg.originKey : existing.seg.originKey,
            parentId: existing.seg.parentId,
            tier: upgradedTier,
            depth: math.min(existing.seg.depth, seg.depth),
            shared: upgradedShared,
            startProgress: pickEarlier
                ? seg.startProgress
                : existing.seg.startProgress,
            endProgress: math.max(existing.seg.endProgress, seg.endProgress),
            coordinates: existing.seg.coordinates,
          ),
          origins: existing.origins,
        );
      }
    }

    // 4. Precompute cumulative distances once for O(n) frame slicing.
    final prepared = <_PreparedSegment>[];
    for (final key in order) {
      final seg = deduped[key]!.seg;
      final pts = seg.coordinates;
      final cumulative = <double>[0];
      for (var i = 1; i < pts.length; i++) {
        final dx = pts[i][0] - pts[i - 1][0];
        final dy = pts[i][1] - pts[i - 1][1];
        cumulative.add(cumulative.last + math.sqrt(dx * dx + dy * dy));
      }
      if (cumulative.last <= 0) continue;
      final start = seg.startProgress.clamp(0.0, 0.96);
      final end = seg.endProgress.clamp(start + 0.04, 1.0);
      prepared.add(
        _PreparedSegment(
          id: seg.id,
          originKey: seg.originKey,
          tier: seg.tier,
          shared: seg.shared,
          startProgress: start,
          endProgress: end,
          points: pts,
          cumulative: cumulative,
        ),
      );
    }
    return List.unmodifiable(prepared);
  }

  /// Resolves the marker-matching hex color for a given [originKey].
  static String colorForOrigin(
    String originKey,
    Map<String, String> originColors, {
    String? account,
  }) {
    if (originKey == selfColorKey && account != null) {
      if (originColors[account] case final color?) return color;
    }
    return originColors[originKey] ?? originColors[account] ?? defaultColor;
  }

  /// Builds the exact MapLibre road features for normalized animation [progress].
  /// When [settled] is true, leading wavefront tips are omitted and all real
  /// segments remain cleanly illuminated with zero ongoing animation work.
  List<ReachableMapRoad> buildFrame(
    double progress,
    Map<String, String> originColors, {
    String? account,
    bool settled = false,
  }) {
    if (!hasRoads) return const [];
    final p = settled ? 1.0 : progress.clamp(0.0, 1.0);
    if (p <= 0) return const [];

    final roads = <ReachableMapRoad>[];
    for (final seg in _segments) {
      if (!settled && p <= seg.startProgress) continue;
      final span = seg.endProgress - seg.startProgress;
      final local = settled
          ? 1.0
          : (span <= 0
                ? 1.0
                : ((p - seg.startProgress) / span).clamp(0.0, 1.0));
      final coords = seg.slice(local);
      if (coords == null || coords.length < 2) continue;

      final color = colorForOrigin(
        seg.originKey,
        originColors,
        account: account,
      );
      final isPrimary = seg.tier == RoadBranchTier.primary;
      // Fade branches gently when settled so venue pins stay the focal point.
      final baseOpacity = settled
          ? (seg.shared ? 0.90 : (isPrimary ? 0.82 : 0.56))
          : (seg.shared ? 0.96 : (isPrimary ? 0.94 : (0.58 + 0.30 * local)));

      roads.add((
        coordinates: coords,
        color: color,
        shared: seg.shared,
        primary: isPrimary,
        leading: false,
        opacity: baseOpacity,
      ));

      if (!settled && local > 0 && local < 1) {
        final tip = seg.leadingTip(local);
        if (tip != null && tip.length >= 2) {
          roads.add((
            coordinates: tip,
            color: color,
            shared: seg.shared,
            primary: isPrimary,
            leading: true,
            opacity: 0.96,
          ));
        }
      }
    }
    return roads;
  }
}
