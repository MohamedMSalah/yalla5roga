import 'package:latlong2/latlong.dart';

import '../../domain/entities/meetup_road_network.dart';

abstract final class MeetupRoadNetworkModel {
  static List<MeetupRoadNetwork> fromJson(Map<String, dynamic> json) => [
    for (final network in _bounded(json['networks'], 6))
      (
        slot: _index(network['slot'], 6),
        batches: [
          for (final batch in _bounded(network['batches'], 12))
            [
              for (final edge in _bounded(batch, 6))
                (
                  id: _index(edge['id'], 432),
                  points: _line(edge['coordinates']),
                ),
            ],
        ],
      ),
  ];

  static List<dynamic> _bounded(Object? value, int limit) {
    if (value is List && value.length <= limit) return value;
    throw const FormatException('Invalid road network size');
  }

  static int _index(Object? value, int limit) {
    if (value is int && value >= 0 && value < limit) return value;
    throw const FormatException('Invalid road network index');
  }

  static List<LatLng> _line(Object? value) {
    final coordinates = _bounded(value, 32);
    if (coordinates.length < 2) {
      throw const FormatException('Invalid road edge length');
    }
    return [for (final position in coordinates) _position(position)];
  }

  static LatLng _position(Object? value) {
    final pair = _bounded(value, 2);
    if (pair case [final num lon, final num lat]
        when lon.isFinite &&
            lat.isFinite &&
            lon.abs() <= 180 &&
            lat.abs() <= 85.051129) {
      return LatLng(lat.toDouble(), lon.toDouble());
    }
    throw const FormatException('Invalid road coordinate');
  }
}
