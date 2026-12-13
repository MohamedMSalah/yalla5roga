import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;
import 'package:yalla_5roga/core/security/secure_storage.dart';

/// Separate encrypted target keeps migration resumable.
class PrivateAppDatabase {
  PrivateAppDatabase({Database? database})
    : _database = database == null ? null : Future.value(database);

  final Future<Database>? _database;
  static Future<Database>? _shared;

  static const personalLocations = 'personal_location_cache';
  static const notifications = 'notifications';
  static const notificationState = 'notification_sync_state';
  static const notificationReads = 'notification_read_mutations';
  static const version = 2;

  static const createPersonalLocations =
      'CREATE TABLE $personalLocations (origin TEXT NOT NULL, owner TEXT NOT NULL, '
      'kind TEXT NOT NULL, body TEXT NOT NULL, '
      'PRIMARY KEY (origin, owner, kind))';

  Future<Database> open() =>
      _database ??
      (_shared ??= _openStorage().onError<Object>((error, stack) {
        _shared = null;
        Error.throwWithStackTrace(error, stack);
      }));

  Future<Database> _openStorage() async {
    final directory = '${await getDatabasesPath()}/device_personal_locations';
    if (Platform.isIOS) {
      await const MethodChannel('yalla5roga/places_backup')
          .invokeMethod<void>('excludeDirectory', directory);
    }
    await Directory(directory).create(recursive: true);
    final path = '$directory/private.v1.db';
    final legacy = '$directory/personal_location_cache.db';
    final lock = await File('$directory/initialize.lock')
        .open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.blockingExclusive);
      final password = await const SecureStorage().databaseKey(
        exists: await File(path).exists(),
      );
      final db = await cipher.openDatabase(
        path,
        password: password,
        version: version,
        onConfigure: (database) async {
          final rows = await database.rawQuery('PRAGMA cipher_version');
          if (rows.isEmpty || rows.first.values.first.toString().isEmpty) {
            throw StateError('Encrypted storage required');
          }
          await database.execute('PRAGMA secure_delete = ON');
          await database.execute('PRAGMA temp_store = MEMORY');
        },
        onCreate: (database, version) async {
          await database.execute(createPersonalLocations);
          await migrate(database, 1, version);
        },
        onUpgrade: migrate,
      );
      try {
        await db.execute(
          'CREATE TABLE IF NOT EXISTS private_kv (k TEXT PRIMARY KEY, v TEXT NOT NULL)',
        );
        if (await File(legacy).exists()) {
          final source = await openDatabase(
            legacy,
            readOnly: true,
            singleInstance: false,
          );
          try {
            await importLegacy(source, db);
          } finally {
            await source.close();
          }
          await deleteDatabase(legacy);
        }
        return db;
      } catch (_) {
        await db.close();
        rethrow;
      }
    } finally {
      await lock.close();
    }
  }

  static Future<void> importLegacy(Database source, Database target) async {
    final old = await source.getVersion();
    if (old < 1 || old > version) {
      throw StateError('Unknown private cache format');
    }
    await target.transaction((tx) async {
      if ((await tx.query(
        'private_kv',
        where: 'k = ?',
        whereArgs: ['imported.db'],
      )).isNotEmpty) {
        return;
      }
      for (final table in [
        personalLocations,
        if (old >= 2) ...[notifications, notificationState, notificationReads],
      ]) {
        var offset = 0;
        while (true) {
          final rows = await source.query(
            table,
            orderBy: 'rowid',
            limit: 100,
            offset: offset,
          );
          if (rows.isEmpty) break;
          final batch = tx.batch();
          for (final row in rows) {
            batch.insert(table, row);
          }
          await batch.commit(noResult: true);
          offset += rows.length;
        }
      }
      await tx.insert('private_kv', {'k': 'imported.db', 'v': '1'});
    });
  }

  static Future<void> migrate(
    Database database,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion >= 2 || newVersion < 2) return;
    await database.execute('''
      CREATE TABLE $notifications (
        origin TEXT NOT NULL,
        user_id TEXT NOT NULL,
        notification_id TEXT NOT NULL,
        type TEXT,
        title TEXT,
        body TEXT,
        payload TEXT,
        is_read INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        is_authoritative INTEGER NOT NULL DEFAULT 0,
        server_revision INTEGER NOT NULL DEFAULT 0,
        created_cursor INTEGER NOT NULL DEFAULT 0,
        deleted INTEGER NOT NULL DEFAULT 0,
        local_revision INTEGER NOT NULL,
        PRIMARY KEY (origin, user_id, notification_id)
      )
    ''');
    await database.execute('''
      CREATE INDEX notifications_chronological
      ON $notifications (origin, user_id, deleted, created_at DESC, notification_id DESC)
    ''');
    await database.execute('''
      CREATE INDEX notifications_unread
      ON $notifications (origin, user_id, deleted, is_read, created_at DESC)
    ''');
    await database.execute('''
      CREATE INDEX notifications_local_revision
      ON $notifications (origin, user_id, local_revision)
    ''');
    await database.execute('''
      CREATE TABLE $notificationState (
        origin TEXT NOT NULL,
        user_id TEXT NOT NULL,
        cursor INTEGER NOT NULL DEFAULT 0,
        local_revision INTEGER NOT NULL DEFAULT 0,
        preferences TEXT,
        preferences_revision INTEGER NOT NULL DEFAULT 0,
        pending_revision INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (origin, user_id)
      )
    ''');
    await database.execute('''
      CREATE TABLE $notificationReads (
        origin TEXT NOT NULL,
        user_id TEXT NOT NULL,
        mutation_key TEXT NOT NULL,
        through_cursor INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (origin, user_id, mutation_key)
      )
    ''');
  }
}
