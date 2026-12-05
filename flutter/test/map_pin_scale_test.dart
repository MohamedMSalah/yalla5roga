import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_clusters.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';

class _MapStyle extends Fake implements ml.MapLibreMapController {
  final symbolLayers = <String, ml.SymbolLayerProperties>{};
  final circleLayers = <String, ml.CircleLayerProperties>{};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final arguments = invocation.positionalArguments;
    if (invocation.memberName == #addSymbolLayer) {
      symbolLayers[arguments[1] as String] =
          arguments[2] as ml.SymbolLayerProperties;
    }
    if (invocation.memberName == #addCircleLayer) {
      circleLayers[arguments[1] as String] =
          arguments[2] as ml.CircleLayerProperties;
    }
    return Future<void>.value();
  }
}

void main() {
  test(
    'place pins are larger at each zoom before and after selection',
    () async {
      final map = _MapStyle();
      await YallaMapMarkers().install(map, dark: false);

      final regular = map.symbolLayers[YallaMapMarkers.pins]!.iconSize as List;
      expect(regular[4], closeTo(.406, 1e-9));
      expect(regular[6], closeTo(.49, 1e-9));
      expect(regular[8], closeTo(.567, 1e-9));

      final privateSizes =
          map.symbolLayers[YallaMapMarkers.privatePins]!.iconSize as List;
      final privateBase = privateSizes[8] as List;
      expect(privateBase[2], closeTo(.42, 1e-9));
      expect(privateBase[4], closeTo(.63, 1e-9));

      final selected =
          map.symbolLayers[YallaMapMarkers.selectedPins]!.iconSize as List;
      final selectedHighZoom = selected[8] as List;
      expect((selectedHighZoom[1] as List).last, closeTo(.567, 1e-9));
      expect(selectedHighZoom[2], closeTo(1.4, 1e-9));
      expect(
        map.symbolLayers[YallaMapMarkers.customPoints]!.iconSize,
        closeTo(.448, 1e-9),
      );
    },
  );

  test('cluster and personal markers grow with their icons', () async {
    final map = _MapStyle();
    await YallaMapClusters.install(map, dark: false);
    await PersonalLocationMapLayer().install(
      map,
      dark: false,
      current: () => true,
    );
    expect(
      (map.symbolLayers[YallaMapClusters.pins]!.iconSize as List).last,
      closeTo(.406, 1e-9),
    );
    expect(
      (map.symbolLayers[YallaMapClusters.count]!.textSize as List).last,
      closeTo(22.68, 1e-9),
    );
    expect(
      (map.circleLayers[PersonalLocationMapLayer.dots]!.circleRadius as List)
          .last,
      14,
    );
    expect(map.symbolLayers.values.last.iconSize, 1.4);
  });
}
