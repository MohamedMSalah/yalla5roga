import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

typedef RoadExplorationLine = ({
  List<LatLng> points,
  String color,
  String kind,
});
typedef RoadExplorationTip = ({LatLng point, String color});
typedef RoadExplorationFrame = ({
  List<RoadExplorationLine> lines,
  List<RoadExplorationTip> tips,
  double opacity,
});

class RoadExplorationMapLayer {
  static const _source = 'yalla-road-exploration';
  static const _color = ['get', 'color'];
  static const _opacity = ['get', 'opacity'];
  static const _empty = <String, dynamic>{
    'type': 'FeatureCollection',
    'features': [],
  };

  bool _installed = false;
  RoadExplorationFrame? _shown;

  void reset() {
    _installed = false;
    _shown = null;
  }

  Future<void> render(
    ml.MapLibreMapController map,
    RoadExplorationFrame? Function() latest, {
    required String below,
    required bool dark,
    required bool Function() current,
  }) async {
    if (identical(latest(), _shown)) return;
    if (!_installed) {
      await map.addGeoJsonSource(_source, _empty);
      if (!current()) return;
      for (final (name, kind, width, opacity, blur) in [
        ('visited', 'visited', 2.4, .68, 0.0),
        ('glow', 'front', 8.0, .20, 2.4),
        ('front', 'front', 3.5, .92, 0.0),
        ('shared', 'shared', 3.8, .94, 0.0),
      ]) {
        await map.addLineLayer(
          _source,
          '$_source-$name',
          ml.LineLayerProperties(
            lineColor: kind == 'shared'
                ? (dark ? '#F0E7FF' : '#482D73')
                : _color,
            lineOpacity: ['*', opacity, _opacity],
            lineWidth: width,
            lineBlur: blur,
            lineJoin: 'round',
            lineCap: 'round',
          ),
          filter: [
            '==',
            ['get', 'kind'],
            kind,
          ],
          belowLayerId: below,
          enableInteraction: false,
        );
        if (!current()) return;
      }
      await map.addCircleLayer(
        _source,
        '$_source-leading-points',
        ml.CircleLayerProperties(
          circleColor: _color,
          circleRadius: 3.8,
          circleOpacity: _opacity,
          circleStrokeColor: dark ? '#1D1333' : '#FFFFFF',
          circleStrokeOpacity: _opacity,
          circleStrokeWidth: 1.2,
        ),
        filter: [
          '==',
          ['get', 'kind'],
          'tip',
        ],
        belowLayerId: below,
        enableInteraction: false,
      );
      if (!current()) return;
      _installed = true;
    }
    final frame = latest();
    await map.setGeoJsonSource(
      _source,
      frame == null
          ? _empty
          : {
              'type': 'FeatureCollection',
              'features': [
                for (final line in frame.lines)
                  _feature(
                    'LineString',
                    line.points.map(_position).toList(),
                    line.kind,
                    line.color,
                    frame.opacity,
                  ),
                for (final tip in frame.tips)
                  _feature(
                    'Point',
                    _position(tip.point),
                    'tip',
                    tip.color,
                    frame.opacity,
                  ),
              ],
            },
    );
    if (current()) _shown = frame;
  }

  static List<double> _position(LatLng point) => [
    point.longitude,
    point.latitude,
  ];

  static Map<String, Object> _feature(
    String type,
    Object coordinates,
    String kind,
    String color,
    double opacity,
  ) => {
    'type': 'Feature',
    'geometry': {'type': type, 'coordinates': coordinates},
    'properties': {'kind': kind, 'color': color, 'opacity': opacity},
  };
}
