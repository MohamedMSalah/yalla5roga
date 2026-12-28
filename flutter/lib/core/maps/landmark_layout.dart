import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:latlong2/latlong.dart';

/// Only change which part of a sprite touches the surveyed point. Never
/// translate features or change coordinates for search, taps or routing.
abstract final class LandmarkLayout {
  static const first = 4, last = 14;
  static const anchors = {
    'center': Offset.zero,
    'left': Offset(.5, 0),
    'right': Offset(-.5, 0),
    'top': Offset(0, .5),
    'bottom': Offset(0, -.5),
    'top-left': Offset(.5, .5),
    'top-right': Offset(-.5, .5),
    'bottom-left': Offset(.5, -.5),
    'bottom-right': Offset(-.5, -.5),
  };

  static Offset project(LatLng p) {
    final lat = p.latitude * math.pi / 180;
    return Offset(
          p.longitude / 360,
          -math.log(math.tan(math.pi / 4 + lat / 2)) / (2 * math.pi),
        ) *
        512;
  }

  static double size(int z) => z <= 12
      ? (14 + (z - 6) * 1.5).clamp(14, 23).toDouble()
      : 23 + (z - 12) * 3.5;

  static Map<String, Map<String, String>> solve(Map<String, LatLng> sites) {
    final points = sites.values.map(project).toList();
    final ids = sites.keys.toList();
    final result = {for (final id in ids) id: <String, String>{}};
    // Solve in sprite widths, once per dataset. Exclude pairs that cannot
    // touch even with both icons anchored at opposing corners.
    for (var z = first; z <= last; z++) {
      final scale = (1 << z) / size(z);
      final centers = [for (final p in points) p * scale];
      final nearby = List.generate(sites.length, (_) => <int>[]);
      for (var i = 0; i < sites.length; i++) {
        for (var j = 0; j < i; j++) {
          final delta = centers[i] - centers[j];
          if (delta.dx.abs() >= 2.4 || delta.dy.abs() >= 2.4) continue;
          nearby[i].add(j);
          nearby[j].add(i);
        }
      }
      final placed = centers.toList();
      for (var pass = 0; pass < 3; pass++) {
        for (var i = 0; i < sites.length; i++) {
          if (nearby[i].isEmpty) continue;
          var best = double.infinity;
          for (final option in anchors.entries) {
            final candidate = centers[i] + option.value;
            var cost = option.value.distanceSquared * .04;
            for (final j in nearby[i]) {
              final delta = candidate - placed[j];
              final w = 1.03 - delta.dx.abs();
              final h = 1.03 - delta.dy.abs();
              // Penalize even thin intersections when there is a free
              // anchor. In a crowded view, minimize the covered area.
              if (w > 0 && h > 0) cost += w * h + .06;
              if (cost >= best) break;
            }
            if (cost < best) {
              best = cost;
              placed[i] = candidate;
              result[ids[i]]!['a$z'] = option.key;
            }
            if (cost == 0) break;
          }
        }
      }
    }
    for (final row in result.values) {
      row.removeWhere((_, value) => value == 'center');
    }
    return result;
  }
}
