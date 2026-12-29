import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'route_geometry.dart';
import 'yalla_map_style.dart';

typedef PersonalRouteOverlay = ({
  List<LatLng> selected,
  List<List<LatLng>> alternatives,
  LatLng? origin,
  LatLng destination,
  String? destinationName,
});

class PersonalRouteMapLayer {
  static const _selected = 'yalla-route-selected';
  static const _alternatives = 'yalla-route-alternatives';
  static const _origin = 'yalla-route-origin';
  static const _destination = 'yalla-route-destination';
  static const _empty = {'type': 'FeatureCollection', 'features': []};

  bool _installed = false;
  PersonalRouteOverlay? _shown;

  void reset() {
    _installed = false;
    _shown = null;
  }

  Future<void> render(
    ml.MapLibreMapController map,
    PersonalRouteOverlay? overlay, {
    required bool dark,
    required bool Function() current,
  }) async {
    if (_shown == overlay) return;
    // Lazy init: do not register 4 sources + 7 layers until a route is supplied.
    if (!_installed && overlay == null) return;
    if (!_installed) {
      for (final id in [_alternatives, _selected, _origin, _destination]) {
        await map.addGeoJsonSource(id, _empty);
        if (!current()) return;
      }
      await map.addLineLayer(
        _alternatives,
        '$_alternatives-line',
        ml.LineLayerProperties(
          lineColor: dark ? '#8B90AD' : '#666C8B',
          lineWidth: 4.0,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addLineLayer(
        _selected,
        '$_selected-casing',
        ml.LineLayerProperties(
          lineColor: dark ? '#1D1333' : '#FFFFFF',
          lineWidth: 9.0,
          lineOpacity: dark ? 0.72 : 0.88,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addLineLayer(
        _selected,
        '$_selected-line',
        ml.LineLayerProperties(
          lineColor: dark ? '#B89EFF' : '#633BC6',
          lineWidth: 5.5,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addCircleLayer(
        _origin,
        '$_origin-halo',
        ml.CircleLayerProperties(
          circleRadius: 12,
          circleColor: dark ? '#60A5FA' : '#2563EB',
          circleOpacity: 0.22,
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addCircleLayer(
        _origin,
        '$_origin-dot',
        ml.CircleLayerProperties(
          circleRadius: 7,
          circleColor: dark ? '#60A5FA' : '#1D4ED8',
          circleStrokeWidth: 2.5,
          circleStrokeColor: dark ? '#14121E' : '#FFFFFF',
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addCircleLayer(
        _destination,
        '$_destination-halo',
        ml.CircleLayerProperties(
          circleRadius: 14,
          circleColor: dark ? '#C4B5FD' : '#633BC6',
          circleOpacity: 0.24,
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addCircleLayer(
        _destination,
        '$_destination-dot',
        ml.CircleLayerProperties(
          circleRadius: 8.5,
          circleColor: dark ? '#C4B5FD' : '#633BC6',
          circleStrokeWidth: 2.5,
          circleStrokeColor: dark ? '#14121E' : '#FFFFFF',
        ),
        enableInteraction: false,
      );
      if (!current()) return;
      await map.addSymbolLayer(
        _destination,
        '$_destination-label',
        ml.SymbolLayerProperties(
          textField: ['get', 'name'],
          textFont: const [YallaMapStyle.font],
          textSize: 12.5,
          textAnchor: 'bottom',
          textOffset: const [0, -1.2],
          textColor: dark ? '#F5F3FF' : '#1E1B4B',
          textHaloColor: dark ? '#14121E' : '#FFFFFF',
          textHaloWidth: 1.8,
          textAllowOverlap: true,
          textIgnorePlacement: true,
          textMaxWidth: 12,
        ),
        filter: ['has', 'name'],
        enableInteraction: false,
      );
      if (!current()) return;
      _installed = true;
    }
    final destinationName = overlay?.destinationName?.trim();
    for (final (id, features) in [
      (_selected, _lines(overlay == null ? const [] : [overlay.selected])),
      (_alternatives, _lines(overlay?.alternatives ?? const [])),
      (_origin, _marker(overlay?.origin)),
      (
        _destination,
        _marker(
          overlay?.destination,
          properties: destinationName != null && destinationName.isNotEmpty
              ? {'name': destinationName}
              : const {},
        ),
      ),
    ]) {
      await map.setGeoJsonSource(id, {
        'type': 'FeatureCollection',
        'features': features,
      });
      if (!current()) return;
    }
    _shown = overlay;
  }

  static List<double> _position(LatLng point) => [
    point.longitude,
    point.latitude,
  ];

  static List<Map<String, Object>> _lines(List<List<LatLng>> lines) => [
    for (final line in lines)
      if (isRouteMapLine(line))
        _feature('LineString', line.map(_position).toList(growable: false)),
  ];

  static List<Map<String, Object>> _marker(
    LatLng? point, {
    Map<String, Object> properties = const {},
  }) => [
    if (point != null && isRouteMapPoint(point))
      _feature('Point', _position(point), properties: properties),
  ];

  static Map<String, Object> _feature(
    String type,
    Object coordinates, {
    Map<String, Object> properties = const {},
  }) => {
    'type': 'Feature',
    'geometry': {'type': type, 'coordinates': coordinates},
    'properties': properties,
  };
}
