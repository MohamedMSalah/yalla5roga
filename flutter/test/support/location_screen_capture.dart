import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

String? get locationCaptureFontFamily =>
    Platform.environment['YALLA_CAPTURE_LOCATIONS'] == null
    ? null
    : 'LocationCaptureSans';

Future<void> loadLocationCaptureFonts(WidgetTester tester) async {
  final family = locationCaptureFontFamily;
  if (family == null) return;
  await tester.runAsync(() async {
    final path =
        Platform.environment['YALLA_CAPTURE_FONT'] ??
        r'C:\Windows\Fonts\segoeui.ttf';
    final sans = FontLoader(family)
      ..addFont(File(path).readAsBytes().then(ByteData.sublistView));
    await sans.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
}

Future<void> captureLocationScreen(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String filename,
) async {
  final directory = Platform.environment['YALLA_CAPTURE_LOCATIONS'];
  if (directory == null || directory.isEmpty) return;
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('Flutter could not encode $filename');
      final target = File('$directory${Platform.pathSeparator}$filename');
      await target.parent.create(recursive: true);
      await target.writeAsBytes(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
