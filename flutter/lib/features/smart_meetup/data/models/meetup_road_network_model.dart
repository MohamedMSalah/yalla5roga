import '../../domain/entities/meetup_road_network.dart';

abstract final class MeetupRoadNetworkModel {
  static bool _validLatLon(double lat, double lon) =>
      lat.isFinite &&
      lon.isFinite &&
      lat.abs() <= 85.051129 &&
      lon.abs() <= 180;

  static MeetupRoadNetwork fromJson(Map<String, dynamic> json) {
    final available = json['available'] == true;
    final inputVersion = (json['inputVersion'] as num?)?.toInt() ?? 0;

    ({double latitude, double longitude})? center;
    if (json['convergenceCenter'] case final Map rawCenter) {
      final lat = (rawCenter['latitude'] as num?)?.toDouble();
      final lon = (rawCenter['longitude'] as num?)?.toDouble();
      if (lat != null && lon != null && _validLatLon(lat, lon)) {
        center = (latitude: lat, longitude: lon);
      }
    }

    final origins = <MeetupRoadOrigin>[];
    if (json['origins'] case final List rawOrigins) {
      for (final raw in rawOrigins) {
        if (raw is! Map) continue;
        final key = raw['originKey'];
        final lat = (raw['latitude'] as num?)?.toDouble();
        final lon = (raw['longitude'] as num?)?.toDouble();
        final visibility = raw['visibility'];
        if (key is! String ||
            key.isEmpty ||
            lat == null ||
            lon == null ||
            !_validLatLon(lat, lon) ||
            visibility is! String) {
          continue;
        }
        origins.add(
          MeetupRoadOrigin(
            originKey: key,
            latitude: lat,
            longitude: lon,
            visibility: visibility,
          ),
        );
      }
    }

    final segments = <RoadNetworkSegment>[];
    if (json['segments'] case final List rawSegments) {
      for (final raw in rawSegments) {
        if (raw is! Map) continue;
        final id = raw['id'];
        final originKey = raw['originKey'];
        final rawCoords = raw['coordinates'];
        if (id is! String ||
            id.isEmpty ||
            originKey is! String ||
            originKey.isEmpty ||
            rawCoords is! List ||
            rawCoords.length < 2) {
          continue;
        }
        final coords = <List<double>>[];
        var valid = true;
        for (final pt in rawCoords) {
          if (pt is! List || pt.length < 2) {
            valid = false;
            break;
          }
          final lon = (pt[0] as num?)?.toDouble();
          final lat = (pt[1] as num?)?.toDouble();
          if (lon == null || lat == null || !_validLatLon(lat, lon)) {
            valid = false;
            break;
          }
          coords.add([lon, lat]);
        }
        if (!valid || coords.length < 2) continue;

        final start = ((raw['startProgress'] as num?)?.toDouble() ?? 0).clamp(
          0.0,
          1.0,
        );
        final end = ((raw['endProgress'] as num?)?.toDouble() ?? 1).clamp(
          start,
          1.0,
        );
        segments.add(
          RoadNetworkSegment(
            id: id,
            originKey: originKey,
            parentId: raw['parentId'] is String
                ? raw['parentId'] as String
                : null,
            tier: RoadBranchTier.fromWire(raw['tier']),
            depth: ((raw['depth'] as num?)?.toInt() ?? 0).clamp(0, 64),
            shared: raw['shared'] == true,
            startProgress: start,
            endProgress: end,
            coordinates: coords,
          ),
        );
      }
    }

    return MeetupRoadNetwork(
      available: available && segments.isNotEmpty,
      inputVersion: inputVersion,
      convergenceCenter: center,
      origins: List.unmodifiable(origins),
      segments: List.unmodifiable(segments),
    );
  }
}
