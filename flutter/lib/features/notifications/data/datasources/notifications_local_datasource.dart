import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';
import 'package:yalla_5roga/features/notifications/data/models/notification_model.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';

class NotificationsLocalDataSource {
  NotificationsLocalDataSource({required this.origin, Database? database})
    : _database = PrivateAppDatabase(database: database);

  final String origin;
  final PrivateAppDatabase _database;
  final _changes = StreamController<NotificationStorageChange>.broadcast(
    sync: true,
  );
  final _observedRevision = <String, int>{};

  Stream<NotificationStorageChange> get changes => _changes.stream;

  static const _table = PrivateAppDatabase.notifications;
  static const _state = PrivateAppDatabase.notificationState;
  static const _reads = PrivateAppDatabase.notificationReads;
  static const _scope = 'origin = ? AND user_id = ?';
  static const _byId = '$_scope AND notification_id = ?';
  static const _byMutation = '$_scope AND mutation_key = ?';
  static const _visible = '$_scope AND deleted = 0';
  static const _unread = '$_visible AND is_read = 0';
  static const _chronological = 'created_at DESC, notification_id DESC';
  static const _allReads = '*';

  List<String> _args(String userId) => [origin, userId];

  Map<String, Object?> _owner(String userId) => {
    'origin': origin,
    'user_id': userId,
  };

  Future<void> clearAccount(String userId) async {
    final database = await _database.open();
    await database.transaction((tx) async {
      for (final table in [_table, _state, _reads]) {
        await tx.delete(table, where: _scope, whereArgs: _args(userId));
      }
    });
    _observedRevision.remove(userId);
  }

  Future<NotificationsFeed> readLocal(String userId) async {
    final database = await _database.open();
    return database.transaction((tx) async {
      final state = await _readState(tx, userId);
      final rows = await tx.query(
        _table,
        where: _visible,
        whereArgs: _args(userId),
        orderBy: _chronological,
      );
      final revision = state['local_revision'] as int? ?? 0;
      _observedRevision[userId] = revision;
      return NotificationsFeed(
        items: rows.map(_item).toList(),
        unreadCount: rows.where((row) => row['is_read'] == 0).length,
        preferences: _preferences(state['preferences']),
        localRevision: revision,
      );
    });
  }

  /// Pull the rows changed by another isolate since the last observation.
  Future<void> reloadLocal(String userId) async {
    if (!_changes.hasListener) return;
    final database = await _database.open();
    final change = await database.transaction((tx) async {
      final known = _observedRevision[userId] ?? 0;
      final state = await _readState(tx, userId);
      final latest = state['local_revision'] as int? ?? 0;
      if (latest <= known) return null;
      final rows = await tx.query(
        _table,
        where: '$_scope AND local_revision > ?',
        whereArgs: [..._args(userId), known],
        orderBy: _chronological,
      );
      final count = await _countUnread(tx, userId);
      _observedRevision[userId] = latest;
      var pushRevision = 0;
      for (final row in rows) {
        if (row['deleted'] != 0 || row['is_authoritative'] != 0) continue;
        final revision = row['server_revision'] as int;
        if (revision > pushRevision) pushRevision = revision;
      }
      return NotificationStorageChange(
        userId: userId,
        items: [
          for (final row in rows)
            if (row['deleted'] == 0) _item(row),
        ],
        deletedIds: [
          for (final row in rows)
            if (row['deleted'] == 1) row['notification_id'] as String,
        ],
        unreadCount: count,
        preferences: (state['preferences_revision'] as int? ?? 0) > known
            ? _preferences(state['preferences'])
            : null,
        pendingMutation: (state['pending_revision'] as int? ?? 0) > known,
        pushRevision: pushRevision > 0 ? pushRevision : null,
        localRevision: latest,
      );
    });
    if (change != null) _changes.add(change);
  }

  Future<int> readCursor(String userId) async {
    final database = await _database.open();
    return (await _readState(database, userId))['cursor'] as int? ?? 0;
  }

  Future<bool> applyEvent(String userId, NotificationSyncEvent event) async {
    if (event.userId != userId) return true;
    return _write(userId, (tx) async {
      final state = await _readState(tx, userId);
      final cursor = state['cursor'] as int? ?? 0;
      await _apply(tx, userId, event);
      if (event.cursor > cursor && event.cursor - cursor == 1) {
        await _updateState(tx, userId, {'cursor': event.cursor});
      }
      return event.cursor <= cursor || event.cursor - cursor == 1;
    });
  }

  Future<void> applySyncPage(
    String userId,
    NotificationSyncPage page, {
    required int afterCursor,
  }) async {
    var expected = afterCursor;
    for (final event in page.events) {
      if (event.userId != userId || event.cursor - expected != 1) {
        throw const FormatException('Notification sync page has a cursor gap');
      }
      expected = event.cursor;
    }
    if (page.cursor != expected || (page.hasMore && page.events.isEmpty)) {
      throw const FormatException('Invalid notification sync cursor');
    }
    await _write(userId, (tx) async {
      final state = await _readState(tx, userId);
      final cursor = state['cursor'] as int? ?? 0;
      if (afterCursor > cursor) {
        throw StateError('Notification sync page starts after local cursor');
      }
      for (final event in page.events) {
        await _apply(tx, userId, event);
      }
      if (page.cursor > cursor) {
        await _updateState(tx, userId, {'cursor': page.cursor});
      }
    });
  }

  /// A push can fill a missing row. Its preview must never replace canonical
  /// content or restore a row removed by the authoritative server journal.
  Future<bool> upsertPush(
    String userId,
    NotificationModel item, {
    required bool Function() isCurrent,
    int? cursor,
  }) async {
    if (userId.isEmpty ||
        item.id.isEmpty ||
        item.createdAt == null ||
        (item.userId != null && item.userId != userId) ||
        !isCurrent()) {
      return false;
    }
    return _write(userId, (tx) async {
      if (!isCurrent()) return false;
      return _upsert(
        tx,
        userId,
        item,
        authoritative: false,
        revision: cursor ?? item.revision ?? 0,
        createdCursor: item.createdCursor ?? 0,
      );
    });
  }

  Future<void> _apply(
    Transaction tx,
    String userId,
    NotificationSyncEvent event,
  ) async {
    if (event.kind == NotificationSyncKind.deleted) {
      await _delete(tx, userId, event.notificationId, event.cursor);
      return;
    }
    final item = event.notification;
    if (item == null ||
        item.id != event.notificationId ||
        item.createdAt == null) {
      throw const FormatException('Invalid notification in server event');
    }
    await _upsert(
      tx,
      userId,
      item,
      authoritative: true,
      revision: event.revision ?? event.cursor,
      createdCursor:
          event.createdCursor ??
          (event.kind == NotificationSyncKind.newItem ? event.cursor : 0),
    );
  }

  Future<bool> _upsert(
    Transaction tx,
    String userId,
    NotificationItem item, {
    required bool authoritative,
    required int revision,
    required int createdCursor,
  }) async {
    final existing = await _row(tx, userId, item.id);
    final tombstone = existing?['deleted'] == 1;
    if (tombstone &&
        (!authoritative || revision <= (existing!['server_revision'] as int))) {
      return false;
    }
    final updated = (item.updatedAt ?? item.createdAt)!.microsecondsSinceEpoch;
    if (existing != null && !tombstone) {
      final seenRevision = existing['server_revision'] as int;
      final seenUpdated = existing['updated_at'] as int;
      final hadCanonicalItem = existing['is_authoritative'] == 1;
      if (authoritative && hadCanonicalItem && revision <= seenRevision) {
        return existing['is_read'] == 0;
      }
      if (!authoritative &&
          (hadCanonicalItem ||
              updated <= seenUpdated ||
              revision < seenRevision)) {
        return existing['is_read'] == 0 &&
            item.unread &&
            updated >= seenUpdated;
      }
    }
    final creation = createdCursor > 0
        ? createdCursor
        : existing?['created_cursor'] as int? ?? 0;
    final pending = await _pendingRead(tx, userId, item.id, creation);
    // Read state is monotonic for each inbox ID. Delayed events may still
    // carry useful content.
    final isRead =
        pending || !item.unread || (!tombstone && existing?['is_read'] == 1);
    final localRevision = await _nextRevision(tx, userId);
    await tx.insert(_table, {
      ..._owner(userId),
      'notification_id': item.id,
      'title': item.title,
      'type': item.type,
      'body': item.body,
      'payload': jsonEncode({
        'data': item.payload,
        'time': item.time,
        'image': item.image,
        'outingId': item.outingId,
        'groupId': item.groupId,
        'action': item.action,
        'eventType': item.eventType,
        'messageId': item.messageId,
        'sessionId': item.meetupSessionId,
        'expiresAt': item.expiresAt,
      }),
      'is_read': isRead ? 1 : 0,
      'created_at': item.createdAt!.microsecondsSinceEpoch,
      'updated_at': updated,
      'server_revision': revision,
      'created_cursor': creation,
      'is_authoritative': authoritative ? 1 : 0,
      'sync_status': pending
          ? 'pending_read'
          : (authoritative ? 'synced' : 'push'),
      'local_revision': localRevision,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return !isRead;
  }

  Future<void> _delete(
    Transaction tx,
    String userId,
    String id,
    int cursor,
  ) async {
    final existing = await _row(tx, userId, id);
    final seenRevision = existing?['server_revision'] as int? ?? 0;
    if (cursor != 0 &&
        existing?['is_authoritative'] == 1 &&
        cursor <= seenRevision) {
      return;
    }
    if (existing?['deleted'] == 1) {
      if (cursor > seenRevision) {
        await tx.update(
          _table,
          {'server_revision': cursor},
          where: _byId,
          whereArgs: [..._args(userId), id],
        );
      }
      return;
    }
    await tx.delete(
      _reads,
      where: _byMutation,
      whereArgs: [..._args(userId), id],
    );
    final localRevision = await _nextRevision(tx, userId);
    await tx.insert(_table, {
      ..._owner(userId),
      'notification_id': id,
      'deleted': 1,
      'server_revision': cursor > seenRevision ? cursor : seenRevision,
      'local_revision': localRevision,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> queueRead(String userId, String id) =>
      _write(userId, (tx) async {
        final row = await _row(tx, userId, id);
        if (row?['deleted'] == 1 || row?['is_read'] == 1) return;
        await _enqueueRead(tx, userId, id);
        final revision = await _nextRevision(tx, userId, pending: true);
        if (row != null) {
          await tx.update(
            _table,
            {
              'is_read': 1,
              'sync_status': 'pending_read',
              'local_revision': revision,
            },
            where: _byId,
            whereArgs: [..._args(userId), id],
          );
        }
      });

  Future<void> queueMarkAllRead(String userId) => _write(userId, (tx) async {
    if (await _countUnread(tx, userId) == 0) return;
    final cursor = (await _readState(tx, userId))['cursor'] as int? ?? 0;
    if (cursor > 0) {
      await _enqueueRead(tx, userId, _allReads, throughCursor: cursor);
    }
    final extras = await tx.query(
      _table,
      columns: ['notification_id'],
      where: '$_unread AND (created_cursor = 0 OR created_cursor > ?)',
      whereArgs: [..._args(userId), cursor],
    );
    for (final row in extras) {
      await _enqueueRead(tx, userId, row['notification_id'] as String);
    }
    await tx.update(
      _table,
      {
        'is_read': 1,
        'sync_status': 'pending_read',
        'local_revision': await _nextRevision(tx, userId, pending: true),
      },
      where: _unread,
      whereArgs: _args(userId),
    );
  });

  Future<void> _enqueueRead(
    Transaction tx,
    String userId,
    String key, {
    int throughCursor = 0,
  }) async {
    await tx.insert(_reads, {
      ..._owner(userId),
      'mutation_key': key,
      'through_cursor': throughCursor,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> _pendingRead(
    Transaction tx,
    String userId,
    String id,
    int createdCursor,
  ) async {
    final rows = await tx.query(
      _reads,
      columns: ['mutation_key'],
      where:
          '$_scope AND (mutation_key = ? OR '
          '(mutation_key = ? AND ? BETWEEN 1 AND through_cursor))',
      whereArgs: [..._args(userId), id, _allReads, createdCursor],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<({String? id, int throughCursor})?> nextPending(String userId) async {
    final database = await _database.open();
    final rows = await database.query(
      _reads,
      where: _scope,
      whereArgs: _args(userId),
      orderBy: 'mutation_key',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      id: row['mutation_key'] == _allReads
          ? null
          : row['mutation_key'] as String,
      throughCursor: row['through_cursor'] as int,
    );
  }

  Future<void> acknowledgeRead(
    String userId, {
    required String? id,
    required int throughCursor,
    required bool missing,
    NotificationModel? canonical,
  }) => _write(userId, (tx) async {
    if (missing && id != null) {
      await _delete(tx, userId, id, 0);
      return;
    }
    if (canonical != null &&
        canonical.revision != null &&
        canonical.createdAt != null) {
      await _upsert(
        tx,
        userId,
        canonical,
        authoritative: true,
        revision: canonical.revision!,
        createdCursor: canonical.createdCursor ?? 0,
      );
    }
    final removed = await tx.delete(
      _reads,
      where: '$_byMutation AND through_cursor = ?',
      whereArgs: [..._args(userId), id ?? _allReads, throughCursor],
    );
    if (removed == 0) return;
    await tx.rawUpdate(
      '''
      UPDATE $_table
      SET sync_status = CASE is_authoritative WHEN 1 THEN 'synced' ELSE 'push' END
      WHERE ${id != null ? _byId : '$_scope AND created_cursor BETWEEN 1 AND ?'}
        AND deleted = 0 AND sync_status = 'pending_read'
    ''',
      [..._args(userId), id ?? throughCursor],
    );
  });

  Future<void> savePreferences(
    String userId,
    Map<String, bool> preferences, {
    bool Function()? isCurrent,
  }) => _write(userId, (tx) async {
    if (isCurrent?.call() == false) return;
    final state = await _readState(tx, userId);
    final encoded = jsonEncode(preferences);
    if (state['preferences'] == encoded) return;
    final revision = await _nextRevision(tx, userId);
    await _updateState(tx, userId, {
      'preferences': encoded,
      'preferences_revision': revision,
    });
  });

  Future<T> _write<T>(
    String userId,
    Future<T> Function(Transaction) change,
  ) async {
    final database = await _database.open();
    final result = await database.transaction(change);
    await reloadLocal(userId);
    return result;
  }

  Future<Map<String, Object?>?> _row(
    DatabaseExecutor tx,
    String userId,
    String id,
  ) async {
    final rows = await tx.query(
      _table,
      where: _byId,
      whereArgs: [..._args(userId), id],
      limit: 1,
    );
    return rows.firstOrNull;
  }

  Future<Map<String, Object?>> _readState(
    DatabaseExecutor tx,
    String userId,
  ) async {
    final rows = await tx.query(
      _state,
      where: _scope,
      whereArgs: _args(userId),
    );
    return rows.firstOrNull ?? const {};
  }

  Future<void> _updateState(
    Transaction tx,
    String userId,
    Map<String, Object?> values,
  ) async {
    await tx.insert(
      _state,
      _owner(userId),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await tx.update(_state, values, where: _scope, whereArgs: _args(userId));
  }

  Future<int> _nextRevision(
    Transaction tx,
    String userId, {
    bool pending = false,
  }) async {
    final state = await _readState(tx, userId);
    final next = (state['local_revision'] as int? ?? 0) + 1;
    await _updateState(tx, userId, {
      'local_revision': next,
      if (pending) 'pending_revision': next,
    });
    return next;
  }

  Future<int> _countUnread(DatabaseExecutor tx, String userId) async =>
      Sqflite.firstIntValue(
        await tx.rawQuery(
          'SELECT COUNT(*) FROM $_table WHERE $_unread',
          _args(userId),
        ),
      ) ??
      0;

  static Map<String, bool> _preferences(Object? value) => value is String
      ? Map<String, bool>.from(jsonDecode(value) as Map)
      : const {};

  static NotificationItem _item(Map<String, Object?> row) {
    final payload =
        jsonDecode(row['payload'] as String) as Map<String, dynamic>;
    return NotificationModel.fromJson({
      ...payload,
      'id': row['notification_id'],
      'user_id': row['user_id'],
      'type': row['type'],
      'title': row['title'],
      'body': row['body'],
      'is_read': row['is_read'],
      'created_at': DateTime.fromMicrosecondsSinceEpoch(
        row['created_at'] as int,
        isUtc: true,
      ).toIso8601String(),
      'updated_at': DateTime.fromMicrosecondsSinceEpoch(
        row['updated_at'] as int,
        isUtc: true,
      ).toIso8601String(),
    });
  }
}
