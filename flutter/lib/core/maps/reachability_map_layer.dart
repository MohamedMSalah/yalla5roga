import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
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
  bool primary,
  bool leading,
  double opacity,
});

// A screen-sized marker accent, never a geographical contour.
typedef ReachabilityPulse = ({
  double latitude,
  double longitude,
  String color,
  double radius,
  double opacity,
});

typedef ReachabilityMapFrame = ({
  List<ReachableMapRegion> regions,
  List<ReachableMapRoad> roads,
  List<List<List<double>>> sharedOutline,
  double sharedFill,
  List<ReachabilityPulse> pulses,
});

class ReachabilityMapLayer {
  static const _regions = 'yalla-reachability-regions';
  static const _roads = 'yalla-reachability-roads';
  static const _highlights = 'yalla-reachability-highlights';
  static const _outline = 'yalla-reachability-outline';
  static const _pulses = 'yalla-reachability-pulses';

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
      for (final source in [_regions, _roads, _highlights, _outline, _pulses]) {
        await map.addGeoJsonSource(source, _collection(const []));
        if (!current()) return;
      }
      const color = ['get', 'color'];
      for (final shared in [false, true]) {
        final id = shared ? '$_regions-shared' : '$_regions-individual';
        final contourColor = shared ? (dark ? '#C4A2FF' : '#603F9B') : color;
        final filter = [
          '==',
          ['get', 'shared'],
          shared,
        ];
        await map.addFillLayer(
          _regions,
          '$id-fill',
          ml.FillLayerProperties(
            fillColor: contourColor,
            fillOpacity: shared ? 0 : .12,
            fillAntialias: true,
          ),
          filter: filter,
          belowLayerId: below,
          enableInteraction: false,
        );
        if (!current()) return;
        if (!shared) {
          await map.addLineLayer(
            _regions,
            '$id-outline',
            const ml.LineLayerProperties(
              lineColor: color,
              lineOpacity: .75,
              lineWidth: 1.6,
              lineJoin: 'round',
            ),
            filter: filter,
            belowLayerId: below,
            enableInteraction: false,
          );
          if (!current()) return;
        }
      }
      await map.addLineLayer(
        _outline,
        '$_outline-line',
        ml.LineLayerProperties(
          lineColor: dark ? '#C4A2FF' : '#603F9B',
          lineOpacity: .92,
          lineWidth: 2.3,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        belowLayerId: below,
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addCircleLayer(
        _pulses,
        '$_pulses-ring',
        const ml.CircleLayerProperties(
          circleRadius: ['get', 'radius'],
          circleColor: color,
          circleStrokeColor: color,
          circleOpacity: [
            '*',
            .24,
            ['get', 'opacity'],
          ],
          circleStrokeOpacity: ['get', 'opacity'],
          circleStrokeWidth: 1.3,
        ),
        belowLayerId: below,
        enableInteraction: false,
      );
      if (!current()) return;
      for (final (source, name, width, opacity, filter, overrideColor) in [
        (
          _roads,
          'secondary-glow',
          4.8,
          .22,
          [
            'all',
            [
              '==',
              ['get', 'shared'],
              false,
            ],
            [
              '==',
              ['get', 'primary'],
              false,
            ],
          ],
          null,
        ),
        (
          _roads,
          'secondary-core',
          1.9,
          .68,
          [
            'all',
            [
              '==',
              ['get', 'shared'],
              false,
            ],
            [
              '==',
              ['get', 'primary'],
              false,
            ],
          ],
          null,
        ),
        (
          _roads,
          'primary-glow',
          7.6,
          .28,
          [
            'all',
            [
              '==',
              ['get', 'shared'],
              false,
            ],
            [
              '==',
              ['get', 'primary'],
              true,
            ],
          ],
          null,
        ),
        (
          _roads,
          'primary-core',
          3.1,
          .90,
          [
            'all',
            [
              '==',
              ['get', 'shared'],
              false,
            ],
            [
              '==',
              ['get', 'primary'],
              true,
            ],
          ],
          null,
        ),
        (
          _roads,
          'overlap-glow',
          9.2,
          .34,
          [
            '==',
            ['get', 'shared'],
            true,
          ],
          dark ? '#E9D5FF' : '#6D28D9',
        ),
        (
          _roads,
          'overlap-core',
          3.6,
          .94,
          [
            '==',
            ['get', 'shared'],
            true,
          ],
          dark ? '#F5EEFF' : '#482D73',
        ),
        (
          _highlights,
          'leading-glow',
          8.4,
          .36,
          null,
          dark ? '#FAF5FF' : '#FFFFFF',
        ),
        (
          _highlights,
          'leading-core',
          3.6,
          .98,
          null,
          dark ? '#FAF5FF' : '#FFFFFF',
        ),
      ]) {
        await map.addLineLayer(
          source,
          '$source-$name',
          ml.LineLayerProperties(
            lineColor: overrideColor ?? color,
            lineOpacity: [
              '*',
              opacity,
              ['get', 'opacity'],
            ],
            lineWidth: width,
            lineJoin: 'round',
            lineCap: 'round',
          ),
          filter: filter,
          belowLayerId: below,
          enableInteraction: false,
        );
        if (!current()) return;
      }
      _installed = true;
      if (kDebugMode) {
        debugPrint(
          '[SmartMeetupRoads] ReachabilityMapLayer installed below=$below',
        );
      }
    }
    final frame = latest();
    if (!identical(frame?.regions, _shown?.regions)) {
      await map.setGeoJsonSource(
        _regions,
        _collection([
          for (final region in frame?.regions ?? const <ReachableMapRegion>[])
            _feature(
              'MultiPolygon',
              region.coordinates,
              region.color,
              region.shared,
            ),
        ]),
      );
      if (!current()) return;
    }
    if (frame?.sharedFill != _shown?.sharedFill) {
      await map.setLayerProperties(
        '$_regions-shared-fill',
        ml.FillLayerProperties(
          fillColor: dark ? '#C4A2FF' : '#603F9B',
          fillOpacity: .22 * (frame?.sharedFill ?? 0),
          fillAntialias: true,
        ),
      );
      if (!current()) return;
    }
    if (!identical(frame?.sharedOutline, _shown?.sharedOutline)) {
      final coordinates = frame?.sharedOutline ?? const [];
      await map.setGeoJsonSource(
        _outline,
        _collection([
          if (coordinates.isNotEmpty)
            {
              'type': 'Feature',
              'geometry': {
                'type': 'MultiLineString',
                'coordinates': coordinates,
              },
            },
        ]),
      );
      if (!current()) return;
    }
    if (!identical(frame?.pulses, _shown?.pulses)) {
      await map.setGeoJsonSource(
        _pulses,
        _collection([
          for (final pulse in frame?.pulses ?? const <ReachabilityPulse>[])
            {
              'type': 'Feature',
              'geometry': {
                'type': 'Point',
                'coordinates': [pulse.longitude, pulse.latitude],
              },
              'properties': {
                'color': pulse.color,
                'radius': pulse.radius,
                'opacity': pulse.opacity,
              },
            },
        ]),
      );
      if (!current()) return;
    }
    if (!identical(frame?.roads, _shown?.roads)) {
      final roads = <Map<String, dynamic>>[];
      final highlights = <Map<String, dynamic>>[];
      for (final road in frame?.roads ?? const <ReachableMapRoad>[]) {
        (road.leading ? highlights : roads).add(
          _feature(
            'LineString',
            road.coordinates,
            road.color,
            road.shared,
            primary: road.primary,
            opacity: road.opacity,
          ),
        );
      }
      if (kDebugMode &&
          (_shown?.roads.length ?? -1) != (frame?.roads.length ?? 0)) {
        debugPrint(
          '[SmartMeetupRoads] setRoads roads=${roads.length} highlights=${highlights.length}',
        );
      }
      await map.setGeoJsonSource(_roads, _collection(roads));
      if (!current()) return;
      await map.setGeoJsonSource(_highlights, _collection(highlights));
      if (!current()) return;
    }
    _shown = frame;
  }

  static Map<String, dynamic> _collection(
    List<Map<String, dynamic>> features,
  ) => {'type': 'FeatureCollection', 'features': features};

  static Map<String, dynamic> _feature(
    String type,
    Object coordinates,
    String color,
    bool shared, {
    bool? primary,
    double? opacity,
  }) => {
    'type': 'Feature',
    'geometry': {'type': type, 'coordinates': coordinates},
    'properties': {
      'color': color,
      'shared': shared,
      'primary': ?primary,
      'opacity': ?opacity,
    },
  };
}
