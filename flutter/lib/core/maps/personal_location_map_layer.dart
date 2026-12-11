import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' show Distance, LatLng;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/yalla_map_style.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';

typedef PersonalMapMarker = ({
  String key,
  LatLng point,
  IconData icon,
  bool isDefault,
  String? catalogPlaceId,
});

/// Style-local overlay. Its source is separate from the clustered catalog.
class PersonalLocationMapLayer {
  static const source = 'yalla-personal-locations';
  static const dots = 'yalla-personal-location-dots';
  static const symbols = 'yalla-personal-location-icons';
  static const _empty = {'type': 'FeatureCollection', 'features': []};
  static const _distance = Distance();

  static bool overlaps(LatLng a, LatLng b) => _distance(a, b) <= 8;

  final _images = <(IconData, String?, bool), String?>{};
  List<PersonalMapMarker> _shown = const [];
  Map<String, String> _colors = const {};
  String? _selfLabel;

  void reset() {
    _images.clear();
    _shown = const [];
    _colors = const {};
    _selfLabel = null;
  }

  Future<void> install(
    ml.MapLibreMapController map, {
    required bool dark,
    required bool Function() current,
    bool participantPins = false,
  }) async {
    await map.addGeoJsonSource(source, _empty);
    if (!current()) return;
    await map.addCircleLayer(
      source,
      dots,
      ml.CircleLayerProperties(
        circleColor: [
          'coalesce',
          ['get', 'color'],
          '#${AppColors.brand700.toARGB32().toRadixString(16).substring(2)}',
        ],
        circleRadius: participantPins
            ? 5.0
            : [
                'case',
                ['get', 'is_default'],
                12 * YallaMapStyle.pinScale,
                10 * YallaMapStyle.pinScale,
              ],
        circleStrokeWidth: [
          'case',
          ['get', 'is_default'],
          3 * YallaMapStyle.pinScale,
          1.5 * YallaMapStyle.pinScale,
        ],
        circleStrokeColor: [
          'case',
          ['get', 'is_default'],
          '#DDD6FE',
          dark ? '#1D1333' : '#FFFFFF',
        ],
      ),
      enableInteraction: false,
    );
    if (!current()) return;
    await map.addSymbolLayer(
      source,
      symbols,
      ml.SymbolLayerProperties(
        iconImage: const ['get', 'icon'],
        iconSize: participantPins ? 1.0 : YallaMapStyle.pinScale,
        iconAnchor: participantPins ? 'bottom' : 'center',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      filter: ['has', 'icon'],
      enableInteraction: false,
    );
    if (participantPins && current()) {
      await map.addSymbolLayer(
        source,
        'yalla-personal-location-self-label',
        ml.SymbolLayerProperties(
          textField: const ['get', 'label'],
          textFont: const [YallaMapStyle.font],
          textSize: 13,
          textAnchor: 'top',
          textOffset: const [0, .60],
          textColor: dark ? '#FAF6FF' : '#2B173F',
          textHaloColor: dark ? '#22102E' : '#FDF9FF',
          textHaloWidth: 2,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        filter: const ['has', 'label'],
        enableInteraction: false,
      );
    }
  }

  Future<void> update(
    ml.MapLibreMapController map,
    List<PersonalMapMarker> markers, {
    required bool Function() current,
    Map<String, String> colors = const {},
    String? selfLabel,
    bool participantPins = false,
  }) async {
    if (listEquals(_shown, markers) &&
        mapEquals(_colors, colors) &&
        _selfLabel == selfLabel) {
      return;
    }
    (IconData, String?, bool) imageKey(PersonalMapMarker marker) => (
      marker.icon,
      participantPins ? colors[marker.key] : null,
      participantPins && marker.isDefault,
    );
    for (final key in markers.map(imageKey).toSet()) {
      if (_images.containsKey(key)) continue;
      final (icon, hex, own) = key;
      final id = 'yalla-personal-icon-${icon.codePoint}-${_images.length}';
      try {
        final color = hex == null
            ? AppColors.brand700
            : Color(int.parse('ff${hex.substring(1)}', radix: 16));
        final bytes = await _drawIcon(
          icon,
          outline: participantPins ? color : null,
          own: own,
        );
        if (!current()) return;
        await map.addImage(id, bytes);
        if (!current()) return;
        _images[key] = id;
      } catch (error) {
        if (!current()) return;
        // The circle remains visible and tappable if a sprite cannot load.
        _images[key] = null;
        if (kDebugMode) debugPrint('Personal marker icon unavailable');
      }
    }
    if (!current()) return;
    await map.setGeoJsonSource(source, {
      'type': 'FeatureCollection',
      'features': [
        for (final marker in markers)
          {
            'type': 'Feature',
            'id': marker.key,
            'geometry': {
              'type': 'Point',
              'coordinates': [marker.point.longitude, marker.point.latitude],
            },
            'properties': {
              'personal_key': marker.key,
              'is_default': marker.isDefault,
              'icon': ?_images[imageKey(marker)],
              'color': ?colors[marker.key],
              if (marker.isDefault && selfLabel != null) 'label': selfLabel,
            },
          },
      ],
    });
    if (current()) {
      _shown = markers;
      _colors = colors;
      _selfLabel = selfLabel;
    }
  }

  static Future<Uint8List> _drawIcon(
    IconData icon, {
    Color? outline,
    bool own = false,
  }) async {
    final width = outline == null ? 16 : 36;
    final height = outline == null ? 16 : 43;
    final center = Offset(width / 2, outline == null ? 8 : 17);
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: outline == null ? 14 : 20,
          color: Colors.white,
        ),
      ),
    )..layout();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (outline != null) {
      final rim = Paint()..color = outline;
      final tip = Path()
        ..moveTo(center.dx - 10, center.dy + 9)
        ..lineTo(center.dx, height - 3.0)
        ..lineTo(center.dx + 10, center.dy + 9)
        ..close();
      canvas.drawPath(tip, rim);
      canvas.drawCircle(center, own ? 17 : 16, rim);
      canvas.drawCircle(
        center,
        12.4,
        Paint()
          ..color = Color.alphaBlend(
            outline.withValues(alpha: .32),
            const Color(0xff211730),
          ),
      );
    }
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
    painter.dispose();
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null) throw StateError('Could not encode marker icon');
        return bytes.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        );
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }
}
