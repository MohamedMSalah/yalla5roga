import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String?> existingLegacyMapStyle(String variant, String style) async {
  final directory = await getApplicationSupportDirectory();
  final file = File.fromUri(directory.uri.resolve('yalla-map-$variant.json'));
  if (!await file.exists() || await file.length() > 32 * 1024) return null;
  return await file.readAsString() == style ? file.path : null;
}
