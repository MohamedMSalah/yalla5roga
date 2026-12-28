import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/config/app_config.dart';

/// Opt-in, same-origin public media manifest. No auth headers or location.
/// A background refresh replaces the cache for the next cold start so a
/// running map always shares one immutable set of IDs with search and taps.
abstract final class LandmarkFeed {
  static const path = String.fromEnvironment('MAP_LANDMARK_MANIFEST_PATH');
  static const _maxBytes = 65536;
  static final _id = RegExp(r'^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$');

  static List<List> validate(String raw) {
    if (raw.length > _maxBytes) throw const FormatException();
    final data = jsonDecode(raw);
    if (data is! List || data.length > 128) throw const FormatException();
    final ids = <String>{};
    return [
      for (final row in data)
        if (row
            case [
              String id,
              String en,
              String ar,
              String parent,
              String art,
              num lat,
              num lon,
              String aliases,
            ]
            when _id.hasMatch(id) &&
                ids.add(id) &&
                _id.hasMatch(parent) &&
                en.trim().isNotEmpty &&
                ar.trim().isNotEmpty &&
                en.length <= 150 &&
                ar.length <= 150 &&
                aliases.length <= 350 &&
                RegExp(r'^[a-z_]{1,32}$').hasMatch(art) &&
                lat >= 21 &&
                lat <= 32 &&
                lon >= 24 &&
                lon <= 37)
          [id, en, ar, parent, art, lat, lon, aliases]
        else
          throw const FormatException(),
    ];
  }

  static Future<List<List>> cached() async {
    if (path.isEmpty || !AppConfig.isInitialized) return [];
    try {
      final origin = Uri.parse(AppConfig.instance.apiBaseUrl);
      final uri = origin.resolve(path);
      if (uri.scheme != 'https' ||
          uri.origin != origin.origin ||
          uri.userInfo.isNotEmpty) {
        return [];
      }
      final prefs = await SharedPreferences.getInstance();
      final key = 'map.atlas.v1.$uri';
      final last = prefs.getInt('$key.time') ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - last >
          const Duration(days: 1).inMilliseconds) {
        unawaited(_refresh(prefs, key, uri));
      }
      return validate(prefs.getString(key) ?? '[]');
    } catch (_) {
      return [];
    }
  }

  static Future<void> _refresh(
    SharedPreferences prefs,
    String key,
    Uri uri,
  ) async {
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 5),
        followRedirects: false,
      ),
    );
    try {
      final response = await client.getUri<ResponseBody>(
        uri,
        options: Options(responseType: ResponseType.stream),
      );
      final bytes = <int>[];
      await for (final chunk in response.data!.stream) {
        if (bytes.length + chunk.length > _maxBytes) return;
        bytes.addAll(chunk);
      }
      final raw = utf8.decode(bytes);
      validate(raw);
      await prefs.setString(key, raw);
      await prefs.setInt('$key.time', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      // Keep the previous verified-format manifest when offline.
    } finally {
      client.close(force: true);
    }
  }
}
