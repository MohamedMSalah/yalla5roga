import '../../domain/entities/meetup_reachability.dart';

abstract final class MeetupReachabilityModel {
  static MeetupExpansion fromJson(Map<String, dynamic> json) {
    final contours = <MeetupReachableContour>[];
    for (final contour
        in (json['contours'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()) {
      final step = contour['step'];
      final minutes = contour['contourMinutes'];
      if (step is! int || minutes is! int || step < 1 || minutes < 1) continue;
      final participants = <MeetupParticipantRegion>[];
      for (final region
          in (contour['participantRegions'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()) {
        final participant = region['participantId'];
        final geometry = readGeometry(region['geometry']);
        if (participant is String &&
            participant.isNotEmpty &&
            geometry != null) {
          participants.add((participantId: participant, geometry: geometry));
        }
      }
      contours.add(
        MeetupReachableContour(
          step: step,
          contourMinutes: minutes,
          participantRegions: List.unmodifiable(participants),
          sharedGeometry: readGeometry(contour['sharedGeometry']),
        ),
      );
    }
    contours.sort((a, b) => a.step.compareTo(b.step));
    return MeetupExpansion(
      contours: List.unmodifiable(contours),
      networks: _networks(json['networks']),
    );
  }

  static List<MeetupRoadNetwork> _networks(Object? value) {
    if (value is! List || value.length > 6) return const [];
    final networks = <MeetupRoadNetwork>[];
    for (final network in value.whereType<Map<String, dynamic>>()) {
      final slot = network['slot'];
      final batches = network['batches'];
      if (slot is! int ||
          slot < 0 ||
          slot >= 6 ||
          batches is! List ||
          batches.length > 12) {
        continue;
      }
      final parsed = <List<MeetupRoadEdge>>[];
      for (final batch in batches.whereType<List>()) {
        if (batch.length > 6) continue;
        final edges = <MeetupRoadEdge>[];
        for (final edge in batch.whereType<Map<String, dynamic>>()) {
          final id = edge['id'];
          final line = edge['coordinates'];
          if (id is! int ||
              id < 0 ||
              id >= 432 ||
              line is! List ||
              line.length < 2 ||
              line.length > 32) {
            continue;
          }
          final coordinates = _positions(line);
          if (coordinates != null) {
            edges.add((id: id, coordinates: coordinates));
          }
        }
        parsed.add(List.unmodifiable(edges));
      }
      if (parsed.any((batch) => batch.isNotEmpty)) {
        networks.add((slot: slot, batches: List.unmodifiable(parsed)));
      }
    }
    return List.unmodifiable(networks);
  }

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
