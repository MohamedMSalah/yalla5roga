import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Reuses photos saved by previous releases without downloading new packs.
class YallaOfflineImages extends ChangeNotifier {
  static final instance = YallaOfflineImages();
  static final _cacheKey = RegExp(r'^[a-f0-9]{64}$');
  final _known = <String, String>{};
  bool _restoring = false;
  bool get restoring => _restoring;

  Future<void> initialize() async {
    _restoring = true;
    try {
      final root = await getApplicationSupportDirectory();
      final directory = Directory.fromUri(
        root.uri.resolve('offline-place-images/'),
      );
      if (!await directory.exists()) return;
      await for (final file in directory.list(followLinks: false)) {
        if (file is! File) continue;
        final name = file.uri.pathSegments.last;
        // Older versions atomically renamed completed downloads to their hashes.
        if (_cacheKey.hasMatch(name)) _known[name] = file.path;
      }
    } on Object {
      // The regular image cache and category placeholders remain usable.
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  String? pathFor(String reference) {
    if (_known.isEmpty) return null;
    return _known[sha256.convert(utf8.encode(reference)).toString()];
  }
}
