import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

/// Private app storage. Each row belongs to one API origin and signed-in account.
class PersonalLocationCache {
  PersonalLocationCache(this._activeAccount, this._origin, {Database? database})
    : _database = database == null ? null : Future.value(database);

  final String? Function() _activeAccount;
  final String _origin;
  Future<Database>? _database;

  static const table = 'personal_location_cache';
  static const createTable =
      'CREATE TABLE $table (origin TEXT NOT NULL, owner TEXT NOT NULL, '
      'kind TEXT NOT NULL, body TEXT NOT NULL, '
      'PRIMARY KEY (origin, owner, kind))';
  static const _scope = 'origin = ? AND owner = ?';

  Future<Database> _open() =>
      _database ??= _openStorage().onError<Object>((error, stack) {
        _database = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<Database> _openStorage() async {
    final directory = '${await getDatabasesPath()}/device_personal_locations';
    if (Platform.isIOS) {
      await const MethodChannel('yalla5roga/places_backup')
          .invokeMethod<void>('excludeDirectory', directory);
    }
    return openDatabase(
      '$directory/personal_location_cache.db',
      version: 1,
      onConfigure: (database) => database.execute('PRAGMA secure_delete = ON'),
      onCreate: (database, _) => database.execute(createTable),
    );
  }

  Future<Map<String, dynamic>?> read(String owner, String key) async {
    if (_activeAccount() != owner) return null;
    try {
      final database = await _open();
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
      final database = await _open();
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
      final database = await _open();
      await database.delete(table, where: _scope, whereArgs: [_origin, owner]);
    } on Object {
      // An unavailable cache must not block the account transition.
    }
  }
}
