import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

/// Opens the existing backup-excluded private SQLite database. The filename
/// remains stable for installs with personal location data from version 1.
class PrivateAppDatabase {
  PrivateAppDatabase({Database? database})
    : _database = database == null ? null : Future.value(database);

  Future<Database>? _database;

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
      version: version,
      onConfigure: (database) => database.execute('PRAGMA secure_delete = ON'),
      onCreate: (database, version) async {
        await database.execute(createPersonalLocations);
        await migrate(database, 1, version);
      },
      onUpgrade: migrate,
    );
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
