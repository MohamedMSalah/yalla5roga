import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';

/// Private app storage. Each row belongs to one API origin and signed-in account.
class PersonalLocationCache {
  PersonalLocationCache(this._activeAccount, this._origin, {Database? database})
    : _database = PrivateAppDatabase(database: database);

  final String? Function() _activeAccount;
  final String _origin;
  final PrivateAppDatabase _database;

  static const table = PrivateAppDatabase.personalLocations;
  static const createTable = PrivateAppDatabase.createPersonalLocations;
  static const _scope = 'origin = ? AND owner = ?';

  Future<Map<String, dynamic>?> read(String owner, String key) async {
    if (_activeAccount() != owner) return null;
    try {
      final database = await _database.open();
      final rows = await database.query(
        table,
        columns: ['body'],
        where: '$_scope AND kind = ?',
        whereArgs: [_origin, owner, key],
        limit: 1,
      );
      if (_activeAccount() != owner || rows.isEmpty) return null;
      return jsonDecode(rows.single['body'] as String) as Map<String, dynamic>;
    } on Object {
      return null;
    }
  }

  Future<bool> write(
    String owner,
    String key,
    Map<String, dynamic>? value,
  ) async {
    if (_activeAccount() != owner) return false;
    try {
      final database = await _database.open();
      if (_activeAccount() != owner) return false;
      if (value == null) {
        await database.delete(
          table,
          where: '$_scope AND kind = ?',
          whereArgs: [_origin, owner, key],
        );
        return true;
      }
      final body = jsonEncode(value);
      if (body.length > 512 * 1024) return false;
      await database.insert(table, {
        'origin': _origin,
        'owner': owner,
        'kind': key,
        'body': body,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return true;
    } on Object {
      return false;
    }
  }

  Future<void> clear(String owner) async {
    try {
      final database = await _database.open();
      await database.delete(table, where: _scope, whereArgs: [_origin, owner]);
    } on Object {
      // An unavailable cache must not block the account transition.
    }
  }
}
