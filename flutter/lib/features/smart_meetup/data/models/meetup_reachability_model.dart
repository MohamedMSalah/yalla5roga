import '../../domain/entities/meetup_reachability.dart';

abstract final class MeetupReachabilityModel {
  static ReachableGeometry? readGeometry(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final coordinates = value['coordinates'];
    if (coordinates is! List || coordinates.isEmpty) return null;
    final polygons = switch (value['type']) {
      'Polygon' => [coordinates],
      'MultiPolygon' => coordinates,
      _ => const [],
    };
    if (polygons.isEmpty) return null;
    final geometry = <List<List<List<double>>>>[];
    for (final polygon in polygons) {
      if (polygon is! List || polygon.isEmpty) return null;
      final rings = <List<List<double>>>[];
      for (final ring in polygon) {
        if (ring is! List || ring.length < 4) return null;
        final points = _positions(ring);
        if (points == null) return null;
        if (points.first[0] != points.last[0] ||
            points.first[1] != points.last[1]) {
          return null;
        }
        rings.add(points);
      }
      geometry.add(List.unmodifiable(rings));
    }
    return List.unmodifiable(geometry);
  }

  static List<List<double>>? _positions(List<dynamic> values) {
    final points = <List<double>>[];
    for (final point in values) {
      if (point is! List || point.length != 2) return null;
      final [longitude, latitude] = point;
      if (longitude is! num ||
          latitude is! num ||
          !longitude.isFinite ||
          !latitude.isFinite ||
          longitude.abs() > 180 ||
          latitude.abs() > 90) {
        return null;
      }
      points.add(
        List.unmodifiable([longitude.toDouble(), latitude.toDouble()]),
      );
    }
    return List.unmodifiable(points);
  }
}
