import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/yalla_map_style.dart';

abstract final class YallaMapClusters {
  static const source = 'yalla-places';
  static const pins = 'yalla-cluster-pins';
  static const count = 'yalla-cluster-count';

  static String assetId(bool dark) => dark ? 'cluster_dark' : 'cluster_light';

  // The 192px sprite's foreground face is centered around ~38.5% from bottom.
  // Keep spriteRatio == 1 values unchanged for existing scale tests while
  // compensating Android high-DPI physical-pixel sprite rendering.
  static List<Object> _size(double small, double medium, double large) => [
    'step',
    ['get', 'point_count'],
    small * YallaMapStyle.pinScale,
    20,
    medium * YallaMapStyle.pinScale,
    100,
    large * YallaMapStyle.pinScale,
  ];

  static Future<void> install(
    ml.MapLibreMapController map, {
    required bool dark,
    bool cluster = true,
    bool compact = false,
    double spriteRatio = 1,
  }) async {
    const filter = ['has', 'point_count'];
    final ratio = spriteRatio > 1 ? spriteRatio * .55 : 1.0;
    await map.addSource(
      source,
      ml.GeojsonSourceProperties(
        data: const {'type': 'FeatureCollection', 'features': []},
        cluster: cluster,
        clusterRadius: compact ? 32 : 48,
        clusterMaxZoom: compact ? 11 : 13,
      ),
    );
    await map.addSymbolLayer(
      source,
      pins,
      ml.SymbolLayerProperties(
        iconImage: 'yalla-${assetId(dark)}',
        iconSize: compact
            ? _size(.135 * spriteRatio, .16 * spriteRatio, .19 * spriteRatio)
            : _size(.215 * ratio, .25 * ratio, .29 * ratio),
        iconAnchor: 'bottom',
        iconAllowOverlap: true,
      ),
      filter: filter,
    );
    await map.addSymbolLayer(
      source,
      count,
      ml.SymbolLayerProperties(
        textField: [
          'to-string',
          ['get', 'point_count'],
        ],
        // Use the existing glyph stack so previously downloaded map packs
        // can render the count. A dark purple halo keeps digits sharp inside
        // the foreground teardrop face.
        textFont: [YallaMapStyle.font],
        textColor: '#FFFFFF',
        textHaloColor: dark ? '#2E1065' : '#4C1D95',
        textHaloWidth: 1.0,
        textSize: compact
            ? _size(8, 9.5, 11)
            : spriteRatio > 1
            ? _size(9.5, 11, 12.6)
            : _size(12, 14, 16.2),
        textAnchor: 'center',
        textOffset: compact ? [0, -1.05] : [0, spriteRatio > 1 ? -0.92 : -1.35],
        textAllowOverlap: true,
        textIgnorePlacement: true,
      ),
      filter: filter,
      enableInteraction: false,
    );
  }
}
