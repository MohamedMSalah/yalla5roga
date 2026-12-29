import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

/// Declarative polygon overlay rendered by [AppMap] when
/// `features.polygons` is enabled.
@immutable
class MapPolygonOverlay {
  const MapPolygonOverlay({
    required this.id,
    required this.points,
    this.fillColor = '#7C3AED',
    this.strokeColor = '#6D28D9',
    this.fillOpacity = 0.16,
    this.strokeWidth = 2.0,
  });

  final String id;
  final List<LatLng> points;
  final String fillColor;
  final String strokeColor;
  final double fillOpacity;
  final double strokeWidth;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapPolygonOverlay &&
          id == other.id &&
          listEquals(points, other.points) &&
          fillColor == other.fillColor &&
          strokeColor == other.strokeColor &&
          fillOpacity == other.fillOpacity &&
          strokeWidth == other.strokeWidth;

  @override
  int get hashCode => Object.hash(
    id,
    Object.hashAll(points),
    fillColor,
    strokeColor,
    fillOpacity,
    strokeWidth,
  );
}

/// Declarative geodesic circle overlay rendered by [AppMap] when
/// `features.polygons` is enabled.
@immutable
class MapCircleOverlay {
  const MapCircleOverlay({
    required this.id,
    required this.center,
    required this.radiusMeters,
    this.fillColor = '#3B82F6',
    this.strokeColor = '#2563EB',
    this.fillOpacity = 0.14,
    this.strokeWidth = 1.8,
  });

  final String id;
  final LatLng center;
  final double radiusMeters;
  final String fillColor;
  final String strokeColor;
  final double fillOpacity;
  final double strokeWidth;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapCircleOverlay &&
          id == other.id &&
          center == other.center &&
          radiusMeters == other.radiusMeters &&
          fillColor == other.fillColor &&
          strokeColor == other.strokeColor &&
          fillOpacity == other.fillOpacity &&
          strokeWidth == other.strokeWidth;

  @override
  int get hashCode => Object.hash(
    id,
    center,
    radiusMeters,
    fillColor,
    strokeColor,
    fillOpacity,
    strokeWidth,
  );
}

/// Lazily installs and updates custom polygon/circle overlays on MapLibre.
///
/// Nothing is registered with the native map until at least one valid polygon
/// or circle is supplied.
class MapShapesLayer {
  static const source = 'yalla-custom-shapes';
  static const fillLayer = 'yalla-custom-shapes-fill';
  static const lineLayer = 'yalla-custom-shapes-line';
  static const _distance = Distance();

  bool _installed = false;
  String? _lastKey;

  void reset() {
    _installed = false;
    _lastKey = null;
  }

  /// Builds GeoJSON features for [polygons] and [circles].
  static Map<String, dynamic> buildGeoJson({
    required List<MapPolygonOverlay> polygons,
    required List<MapCircleOverlay> circles,
  }) {
    final features = <Map<String, dynamic>>[];
    for (final polygon in polygons) {
      if (polygon.points.length < 3) continue;
      final ring = [
        for (final p in polygon.points)
          if (p.latitude.isFinite && p.longitude.isFinite)
            [p.longitude, p.latitude],
      ];
      if (ring.length < 3) continue;
      if (ring.first[0] != ring.last[0] || ring.first[1] != ring.last[1]) {
        ring.add(ring.first);
      }
      features.add({
        'type': 'Feature',
        'id': 'poly:${polygon.id}',
        'geometry': {
          'type': 'Polygon',
          'coordinates': [ring],
        },
        'properties': {
          'fillColor': polygon.fillColor,
          'strokeColor': polygon.strokeColor,
          'fillOpacity': polygon.fillOpacity,
          'strokeWidth': polygon.strokeWidth,
        },
      });
    }
    for (final circle in circles) {
      if (!circle.radiusMeters.isFinite ||
          circle.radiusMeters <= 0 ||
          !circle.center.latitude.isFinite ||
          !circle.center.longitude.isFinite) {
        continue;
      }
      final ring = [
        for (var i = 0; i <= 48; i++)
          _distance.offset(
            circle.center,
            circle.radiusMeters,
            (i % 48) * 360 / 48,
          ),
      ];
      features.add({
        'type': 'Feature',
        'id': 'circle:${circle.id}',
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            [
              for (final p in ring) [p.longitude, p.latitude],
            ],
          ],
        },
        'properties': {
          'fillColor': circle.fillColor,
          'strokeColor': circle.strokeColor,
          'fillOpacity': circle.fillOpacity,
          'strokeWidth': circle.strokeWidth,
        },
      });
    }
    return {'type': 'FeatureCollection', 'features': features};
  }

  Future<void> render(
    ml.MapLibreMapController map, {
    required List<MapPolygonOverlay> polygons,
    required List<MapCircleOverlay> circles,
    String? belowLayerId,
    required bool Function() current,
  }) async {
    if (!_installed && polygons.isEmpty && circles.isEmpty) return;
    final data = buildGeoJson(polygons: polygons, circles: circles);
    final key = jsonEncode(data);
    if (_installed && _lastKey == key) return;
    if (!_installed) {
      await map.addGeoJsonSource(source, data);
      if (!current()) return;
      await map.addFillLayer(
        source,
        fillLayer,
        const ml.FillLayerProperties(
          fillColor: ['get', 'fillColor'],
          fillOpacity: ['get', 'fillOpacity'],
          fillAntialias: true,
        ),
        belowLayerId: belowLayerId,
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addLineLayer(
        source,
        lineLayer,
        const ml.LineLayerProperties(
          lineColor: ['get', 'strokeColor'],
          lineWidth: ['get', 'strokeWidth'],
          lineJoin: 'round',
          lineCap: 'round',
        ),
        belowLayerId: belowLayerId,
        enableInteraction: false,
      );
      if (!current()) return;
      _installed = true;
      _lastKey = key;
      return;
    }
    await map.setGeoJsonSource(source, data);
    if (current()) _lastKey = key;
  }
}
