import 'package:maplibre_gl/maplibre_gl.dart' as ml;

typedef ReachableMapRegion = ({
  List<List<List<List<double>>>> coordinates,
  String color,
  bool shared,
});

typedef ReachableMapRoad = ({
  List<List<double>> coordinates,
  String color,
  bool shared,
  bool leading,
});

typedef ReachabilityMapFrame = ({
  List<ReachableMapRegion> regions,
  List<ReachableMapRoad> roads,
});

class ReachabilityMapLayer {
  static const _source = 'yalla-reachability';
  static const _empty = <String, dynamic>{
    'type': 'FeatureCollection',
    'features': [],
  };

  bool _installed = false;
  ReachabilityMapFrame? _shown;

  void reset() {
    _installed = false;
    _shown = null;
  }

  Future<void> render(
    ml.MapLibreMapController map,
    ReachabilityMapFrame? Function() latest, {
    required String below,
    required bool dark,
    required bool Function() current,
  }) async {
    if (identical(latest(), _shown)) return;
    if (!_installed) {
      await map.addGeoJsonSource(_source, _empty);
      if (!current()) return;
      const color = ['get', 'color'];
      for (final shared in [false, true]) {
        final id = shared ? '$_source-shared' : '$_source-individual';
        final contourColor = shared ? (dark ? '#C4A2FF' : '#603F9B') : color;
        final filter = [
          'all',
          [
            '==',
            ['get', 'layer'],
            'region',
          ],
          [
            '==',
            ['get', 'shared'],
            shared,
          ],
        ];
        await map.addFillLayer(
          _source,
          '$id-fill',
          ml.FillLayerProperties(
            fillColor: contourColor,
            fillOpacity: shared ? .22 : .12,
            fillAntialias: true,
          ),
          filter: filter,
          belowLayerId: below,
          enableInteraction: false,
        );
        if (!current()) return;
        await map.addLineLayer(
          _source,
          '$id-outline',
          ml.LineLayerProperties(
            lineColor: contourColor,
            lineOpacity: shared ? .92 : .75,
            lineWidth: shared ? 2.3 : 1.6,
            lineJoin: 'round',
          ),
          filter: filter,
          belowLayerId: below,
          enableInteraction: false,
        );
        if (!current()) return;
      }
      for (final (name, width, opacity) in [
        ('road', 2.4, .72),
        ('leading', 3.5, .94),
        ('shared-road', 3.8, .94),
      ]) {
        await map.addLineLayer(
          _source,
          '$_source-$name',
          ml.LineLayerProperties(
            lineColor: name == 'shared-road'
                ? (dark ? '#F0E7FF' : '#482D73')
                : color,
            lineOpacity: opacity,
            lineWidth: width,
            lineJoin: 'round',
            lineCap: 'round',
          ),
          filter: [
            '==',
            ['get', 'layer'],
            name,
          ],
          belowLayerId: below,
          enableInteraction: false,
        );
        if (!current()) return;
      }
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
                for (final region in frame.regions)
                  {
                    'type': 'Feature',
                    'geometry': {
                      'type': 'MultiPolygon',
                      'coordinates': region.coordinates,
                    },
                    'properties': {
                      'layer': 'region',
                      'shared': region.shared,
                      'color': region.color,
                    },
                  },
                for (final road in frame.roads)
                  {
                    'type': 'Feature',
                    'geometry': {
                      'type': 'LineString',
                      'coordinates': road.coordinates,
                    },
                    'properties': {
                      'layer': road.shared
                          ? 'shared-road'
                          : road.leading
                          ? 'leading'
                          : 'road',
                      'color': road.color,
                    },
                  },
              ],
            },
    );
    if (current()) _shown = frame;
  }
}
