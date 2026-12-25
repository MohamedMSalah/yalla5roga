import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';

/// Synchronous in-memory view for existing offline adapters. Only UI settings
/// can reach platform preferences. Snapshot keys can themselves contain GPS.
class PrivatePreferences implements SharedPreferences {
  PrivatePreferences._(this._ui, this._db);
  final SharedPreferences _ui;
  final Database _db;
  final _values = <String, Object>{};
  static const _public = {
    AppConstants.themeKey,
    AppConstants.localeKey,
    'onboarding_completed',
  };
  static Future<PrivatePreferences> load(
    SharedPreferences ui,
    Database db,
  ) async {
    final result = PrivatePreferences._(ui, db);
    final keys = ui.getKeys().difference(_public);
    if (keys.isNotEmpty) {
      await db.transaction((tx) async {
        for (final key in keys) {
          if (key == AppConstants.tokenKey) continue;
          var value = ui.get(key);
          if (key == AppConstants.userCacheKey && value is String) {
            try {
              final profile = jsonDecode(value) as Map;
              profile.removeWhere(
                (field, _) =>
                    field is String &&
                    RegExp(
                      r'^(access|id|refresh|custom)?_?token$',
                      caseSensitive: false,
                    ).hasMatch(field),
              );
              value = jsonEncode(profile);
            } catch (_) {
              // Never import a malformed credential-bearing legacy profile.
              continue;
            }
          }
          await tx.insert('private_kv', {
            'k': 'prefs:$key',
            'v': jsonEncode(value),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      });
      for (final key in keys) {
        if (!await ui.remove(key)) {
          throw StateError('Legacy preferences cleanup failed');
        }
      }
    }
    await result._read();
    return result;
  }

  Future<void> _read() async {
    final rows = await _db.query('private_kv', where: "k LIKE 'prefs:%'");
    _values.clear();
    for (final row in rows) {
      final value = jsonDecode(row['v'] as String);
      if (value != null) _values[(row['k'] as String).substring(6)] = value;
    }
  }

  Future<bool> _set(String key, Object? value) async {
    if (key == AppConstants.tokenKey && value != null) {
      throw StateError('Firebase owns authentication');
    }
    final before = _values[key];
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    try {
      if (value == null) {
        await _db.delete(
          'private_kv',
          where: 'k = ?',
          whereArgs: ['prefs:$key'],
        );
      } else {
        await _db.insert('private_kv', {
          'k': 'prefs:$key',
          'v': jsonEncode(value),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      return true;
    } catch (_) {
      if (identical(_values[key], value)) {
        if (before == null) {
          _values.remove(key);
        } else {
          _values[key] = before;
        }
      }
      rethrow;
    }
  }

  @override
  Object? get(String key) =>
      _public.contains(key) ? _ui.get(key) : _values[key];
  @override
  Set<String> getKeys() => {
    ..._ui.getKeys().intersection(_public),
    ..._values.keys,
  };
  @override
  bool containsKey(String key) => get(key) != null;
  @override
  String? getString(String key) => get(key) as String?;
  @override
  Future<bool> setString(String key, String value) =>
      _public.contains(key) ? _ui.setString(key, value) : _set(key, value);
  @override
  bool? getBool(String key) => get(key) as bool?;
  @override
  Future<bool> setBool(String key, bool value) =>
      _public.contains(key) ? _ui.setBool(key, value) : _set(key, value);
  @override
  int? getInt(String key) => get(key) as int?;
  @override
  Future<bool> setInt(String key, int value) =>
      _public.contains(key) ? _ui.setInt(key, value) : _set(key, value);
  @override
  double? getDouble(String key) => get(key) as double?;
  @override
  Future<bool> setDouble(String key, double value) =>
      _public.contains(key) ? _ui.setDouble(key, value) : _set(key, value);
  @override
  List<String>? getStringList(String key) =>
      (get(key) as List?)?.cast<String>().toList();
  @override
  Future<bool> setStringList(String key, List<String> value) =>
      _public.contains(key)
      ? _ui.setStringList(key, value)
      : _set(key, List<String>.of(value));
  @override
  Future<bool> remove(String key) =>
      _public.contains(key) ? _ui.remove(key) : _set(key, null);
  @override
  Future<void> reload() async {
    await _ui.reload();
    await _read();
  }

  @override
  Future<bool> clear() async {
    await _db.delete('private_kv', where: "k LIKE 'prefs:%'");
    _values.clear();
    return _ui.clear();
  }

  @override
  Future<bool> commit() async => true;
}
