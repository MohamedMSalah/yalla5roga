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
  static const _resolution = 3;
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
    double spriteRatio = 1,
  }) async {
    await map.addGeoJsonSource(source, _empty);
    if (!current()) return;
    await map.addSymbolLayer(
      source,
      symbols,
      ml.SymbolLayerProperties(
        iconImage: const ['get', 'icon'],
        iconSize: spriteRatio / _resolution,
        iconAnchor: 'bottom',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),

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
    (IconData, String?, bool) imageKey(PersonalMapMarker marker) =>
        (marker.icon, colors[marker.key], marker.isDefault);
    for (final key in markers.map(imageKey).toSet()) {
      if (_images.containsKey(key)) continue;
      final (icon, hex, own) = key;
      final id = 'yalla-personal-icon-${icon.codePoint}-${_images.length}';
      try {
        final color = hex == null
            ? AppColors.brand700
            : Color(int.parse('ff${hex.substring(1)}', radix: 16));
        final bytes = await _drawIcon(icon, outline: color, own: own);
        if (!current()) return;
        await map.addImage(id, bytes);
        if (!current()) return;
        _images[key] = id;
      } catch (error) {
        if (!current()) return;
        // YallaMapMarkers has already registered the bundled private pin.
        _images[key] = 'yalla-private';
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
    required Color outline,
    bool own = false,
  }) async {
    const width = 36, height = 46;
    const center = Offset(width / 2, 18);
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 19,
          color: Colors.white,
        ),
      ),
    )..layout();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_resolution.toDouble());
    // The tip terminates at the exact GeoJSON coordinate. Keep the saved
    // location's own glyph and distinguish the default with a lavender rim.
    final pin = Path()
      ..moveTo(18, 45)
      ..cubicTo(14, 38, 1.5, 29, 1.5, 18)
      ..arcToPoint(const Offset(34.5, 18), radius: const Radius.circular(16.5))
      ..cubicTo(34.5, 29, 22, 38, 18, 45)
      ..close();
    canvas.drawPath(pin, Paint()..color = outline);
    canvas.drawPath(
      pin,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = own ? 2.5 : 1.5
        ..color = own ? const Color(0xffddd6fe) : Colors.white,
    );
    canvas.drawCircle(
      center,
      12.2,
      Paint()
        ..color = Color.alphaBlend(
          outline.withValues(alpha: .55),
          const Color(0xff211730),
        ),
    );
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
    painter.dispose();
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        width * _resolution,
        height * _resolution,
      );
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
