import 'package:yalla_5roga/core/maps/landmark_layout.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/maps/yalla_map_style.dart';

/// MapLibre tiles and clips these static sources. Camera changes never
/// serialize the catalogue or cross the platform channel for projection.
class LandmarkLayer {
  static const icons = 'atlas-icons',
      names = 'atlas-names',
      regions = 'atlas-regions';
  static const levels = {
    'governorate': (4.0, 8.0, 18.0),
    'settlement': (8.0, 14.0, 16.0),
    'district': (9.0, 16.0, 14.0),
    'locality': (10.0, 17.0, 13.0),
    'neighborhood': (12.0, 19.0, 12.0),
  };
  static const scales = {3: 16, 6: 18, 9: 23, 12: 29, 16: 37, 20: 40};
  static const _source = 'atlas-monuments';
  static final _images = <String, Uint8List>{};
  static final _pending = <String, Future<Uint8List>>{};
  static Future<Uint8List> _read(String path) async {
    final bytes = await rootBundle.load(path);
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  }

  static Future<Uint8List> image(String path) {
    final cached = _images[path];
    if (cached != null) return Future.value(cached);
    return _pending.putIfAbsent(path, () async {
      try {
        final bytes = await _read(path)
            .onError((_, _) => _read('assets/map/landmarks/museum.png'));
        _images[path] = bytes;
        return bytes;
      } finally {
        _pending.remove(path);
      }
    });
  }

  static Map<String, dynamic> collection(
    Iterable<AtlasEntry> entries,
    String language,
    Map<String, Map<String, String>> layout,
  ) {
    return {
      'type': 'FeatureCollection',
      'features': [
        for (final item in entries)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [item.point.longitude, item.point.latitude],
            },
            'properties': {
              'title': item.label(language),
              if (item is Landmark) ...{
                'landmark': item.id,
                'art': 'atlas-${item.art}',
                'dense': layout[item.id]!.isNotEmpty,
                ...layout[item.id]!,
              } else if (item is AtlasRegion) ...{
                'region': item.id,
                'kind': item.kind,
              },
            },
          },
      ],
    };
  }

  static final _cache = Expando<Map<String, Map<String, dynamic>>>();

  static Map<String, dynamic> _data(
    DiscoveryAtlas atlas,
    String language,
    bool sites,
  ) {
    final cache = _cache[atlas] ??= {};
    return cache.putIfAbsent(
      '$language-$sites',
      () => collection(
        sites ? atlas.landmarks.values : atlas.regions.values,
        language,
        atlas.anchors,
      ),
    );
  }

  static Map<String, List<Object>> filters(
    Map style,
    DiscoveryAtlas atlas, {
    bool showLandmarks = true,
    bool showRegions = true,
  }) {
    final result = <String, List<Object>>{};
    for (final layer in style['layers']) {
      final String id = layer['id'];
      if (id == 'landmarks' && showLandmarks) {
        result[id] = [
          'all',
          layer['filter'],
          YallaMapStyle.excludingNames(
            layer,
            atlas.landmarks.values.expand((r) => r.names),
            from: 13,
            until: 25,
          ),
        ];
      } else if ((id == 'cities' || id == 'districts') && showRegions) {
        // A tile town can be a canonical district. Keep native text whenever
        // the corresponding level is outside its own display range.
        final clauses = <Object>['all', layer['filter']];
        for (final level in levels.entries) {
          if (level.key == 'governorate' && id != 'cities') continue;
          if (id == 'cities' &&
              !['governorate', 'settlement', 'district'].contains(level.key)) {
            continue;
          }
          final entries = atlas.regions.values.where(
            (r) => r.kind == level.key,
          );
          if (entries.isEmpty) continue;
          clauses.add(
            YallaMapStyle.excludingNames(
              layer,
              entries.expand((r) => r.names),
              from: level.value.$1.toInt(),
              until: level.value.$2.toInt(),
            ),
          );
        }
        result[id] = clauses;
      }
    }
    return result;
  }

  static Future<void> install(
    ml.MapLibreMapController map,
    DiscoveryAtlas atlas, {
    required bool dark,
    required String language,
    required bool Function() current,
    double spriteRatio = 1,
    bool showLandmarks = true,
    bool showRegions = true,
    String? belowLayerId = YallaMapMarkers.selectedPins,
    String? regionsBelowLayerId,
  }) async {
    if (!showLandmarks && !showRegions) return;
    if (showLandmarks) {
      final arts = {
        for (final site in atlas.landmarks.values) site.art: site.asset,
      };
      final images = await Future.wait(arts.values.map(image));
      final keys = arts.keys.toList();
      for (var i = 0; i < keys.length; i += 6) {
        if (!current()) return;
        await Future.wait([
          for (var j = i; j < i + 6 && j < keys.length; j++)
            map.addImage('atlas-${keys[j]}', images[j]),
        ]);
      }
      if (!current()) return;
      await map.addSource(
        _source,
        ml.GeojsonSourceProperties(
          data: _data(atlas, language, true),
          cluster: false,
        ),
      );
      if (!current()) return;
      await map.addSymbolLayer(
        _source,
        icons,
        ml.SymbolLayerProperties(
          iconImage: ['get', 'art'],
          iconAllowOverlap: true,
          iconIgnorePlacement: false,
          iconPadding: 1,
          iconAnchor: [
            'step',
            ['zoom'],
            'center',
            for (
              var z = LandmarkLayout.first;
              z <= LandmarkLayout.last;
              z++
            ) ...[
              z,
              [
                'coalesce',
                ['get', 'a$z'],
                'center',
              ],
            ],
            LandmarkLayout.last + 1,
            'center',
          ],
          iconSize: [
            'interpolate',
            ['linear'],
            ['zoom'],
            for (final step in scales.entries) ...[
              step.key,
              [
                'case',
                ['get', 'dense'],
                (step.key < 14 ? LandmarkLayout.size(step.key) : step.value) *
                    spriteRatio /
                    100,
                step.value * spriteRatio / 100,
              ],
            ],
          ],
          symbolZOrder: 'source',
        ),
        belowLayerId: belowLayerId,
        enableInteraction: false,
      );
    }
    ml.SymbolLayerProperties text(double size, {bool site = false}) =>
        ml.SymbolLayerProperties(
          textField: ['get', 'title'],
          textFont: [YallaMapStyle.font],
          textSize: size,
          textColor: dark ? '#FFFAFF' : '#251C36',
          textHaloColor: dark ? '#161320' : '#FFFFFF',
          textHaloWidth: 1.6,
          textPadding: 5,
          textMaxWidth: 10,
          textAllowOverlap: false,
          textVariableAnchor: site ? ['top', 'bottom', 'left', 'right'] : null,
          textRadialOffset: site ? 2.0 : null,
        );
    if (showLandmarks) {
      if (!current()) return;
      await map.addSymbolLayer(
        _source,
        names,
        text(12, site: true),
        minzoom: 10.5,
        belowLayerId: regionsBelowLayerId ?? icons,
        enableInteraction: false,
      );
    }
    if (!showRegions) return;
    if (!current()) return;
    await map.addGeoJsonSource(regions, _data(atlas, language, false));
    final regionAnchor = showLandmarks
        ? names
        : (regionsBelowLayerId ?? belowLayerId);
    for (final level in levels.entries) {
      if (!current()) return;
      final (low, high, size) = level.value;
      await map.addSymbolLayer(
        regions,
        '$regions-${level.key}',
        text(size),
        filter: [
          '==',
          ['get', 'kind'],
          level.key,
        ],
        minzoom: low,
        maxzoom: high,
        belowLayerId: regionAnchor,
        enableInteraction: false,
      );
    }
  }
}
