import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';

/// Never put display payloads or pending inline replies into platform preferences.
/// Read through SQLite on every access so background engines see committed writes.
class PrivateNotificationStore {
  final _legacy = SharedPreferencesAsync();
  Future<Database>? _pending;
  Future<Database> _open() => _pending ??= _migrate().onError<Object>((e, s) {
    _pending = null;
    Error.throwWithStackTrace(e, s);
  });

  static bool _private(String key) =>
      key.startsWith('system_action.') ||
      key.startsWith('system_display.') &&
          !key.endsWith('.unread') &&
          !key.contains('.seen.');

  Future<Database> _migrate() async {
    final db = await PrivateAppDatabase().open();
    for (final key in (await _legacy.getKeys()).where(_private)) {
      final value = await _legacy.getString(key);
      if (value == null) continue;
      await db.insert('private_kv', {
        'k': 'push:$key',
        'v': value,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await _legacy.remove(key);
    }
    return db;
  }

  Future<Set<String>> getKeys() async {
    final rows = await (await _open()).query(
      'private_kv',
      columns: ['k'],
      where: "k LIKE 'push:%'",
    );
    return {
      ...(await _legacy.getKeys()).where((k) => !_private(k)),
      for (final row in rows) (row['k'] as String).substring(5),
    };
  }

  Future<String?> getString(String key) async {
    final rows = await (await _open()).query(
      'private_kv',
      where: 'k = ?',
      whereArgs: ['push:$key'],
    );
    return rows.isEmpty ? null : rows.single['v'] as String;
  }

  Future<void> setString(String key, String value) async {
    await (await _open()).insert('private_kv', {
      'k': 'push:$key',
      'v': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> remove(String key) async {
    if (!_private(key)) return _legacy.remove(key);
    await (await _open()).delete(
      'private_kv',
      where: 'k = ?',
      whereArgs: ['push:$key'],
    );
  }

  Future<bool?> getBool(String key) => _legacy.getBool(key);
  Future<int?> getInt(String key) => _legacy.getInt(key);
  Future<void> setBool(String key, bool value) => _legacy.setBool(key, value);
  Future<void> setInt(String key, int value) => _legacy.setInt(key, value);
}
