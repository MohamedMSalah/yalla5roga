import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/cache/private_app_database.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_local_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_remote_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/models/notification_model.dart';
import 'package:yalla_5roga/features/notifications/data/repositories/notifications_repository_impl.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';

void main() {
  sqfliteFfiInit();
  late Database database;
  late NotificationsLocalDataSource local;

  const user = 'first-user';
  const origin = 'https://test.yalla.invalid';
  final created = DateTime.utc(2026, 12, 10);

  NotificationModel item(
    String id, {
    String owner = user,
    String body = 'Canonical body',
    bool unread = true,
    int minutes = 0,
  }) {
    final time = created.add(Duration(minutes: minutes));
    return NotificationModel.fromJson({
      'id': id,
      'user_id': owner,
      'type': 'chat',
      'title': 'Canonical title',
      'body': body,
      'created_at': time.toIso8601String(),
      'updated_at': time.toIso8601String(),
      'is_read': !unread,
      'data': {
        'outingId': 'fixture-outing',
        'messageId': 'fixture-message',
        'notificationType': 'chat_message',
      },
    });
  }

  NotificationSyncEvent event(
    int cursor,
    NotificationModel item, {
    NotificationSyncKind kind = NotificationSyncKind.newItem,
    int? revision,
    int? createdCursor,
  }) => NotificationSyncEvent(
    cursor: cursor,
    kind: kind,
    userId: item.userId!,
    notificationId: item.id,
    notification: kind == NotificationSyncKind.deleted ? null : item,
    revision: revision,
    createdCursor: createdCursor,
  );

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await PrivateAppDatabase.migrate(database, 1, 2);
    local = NotificationsLocalDataSource(origin: origin, database: database);
  });

  tearDown(() => database.close());

  test('account erasure purges only the matching private inbox', () async {
    const old = 'old-account';
    const fresh = 'new-account';
    const backupOrigin = 'https://other.example';
    final otherOrigin = NotificationsLocalDataSource(
      origin: backupOrigin,
      database: database,
    );
    await local.applyEvent(old, event(1, item('old-inbox', owner: old)));
    await local.applyEvent(fresh, event(1, item('new-inbox', owner: fresh)));
    await otherOrigin.applyEvent(
      old,
      event(1, item('other-origin', owner: old)),
    );
    await local.queueMarkAllRead(old);
    await local.clearAccount(old);

    for (final table in [
      PrivateAppDatabase.notifications,
      PrivateAppDatabase.notificationState,
      PrivateAppDatabase.notificationReads,
    ]) {
      final rows = await database.query(
        table,
        where: 'origin = ? AND user_id = ?',
        whereArgs: [origin, old],
      );
      expect(rows, isEmpty);
    }
    expect((await local.readLocal(fresh)).items.single.id, 'new-inbox');
    expect((await otherOrigin.readLocal(old)).items.single.id, 'other-origin');
  });

  test(
    'v1 migration preserves personal data and inbox survives reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'notification-db',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/existing.sqlite3';
      final v1 = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) =>
              db.execute(PrivateAppDatabase.createPersonalLocations),
        ),
      );
      await v1.insert(PrivateAppDatabase.personalLocations, {
        'origin': origin,
        'owner': user,
        'kind': 'saved',
        'body': '{"place":"fixture"}',
      });
      await v1.close();
      final v2 = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: PrivateAppDatabase.version,
          onUpgrade: PrivateAppDatabase.migrate,
        ),
      );
      expect(
        await v2.query(PrivateAppDatabase.personalLocations),
        hasLength(1),
      );
      final writer = NotificationsLocalDataSource(origin: origin, database: v2);
      await writer.applyEvent(user, event(1, item('p1')));
      await writer.queueRead(user, 'p1');
      await v2.close();
      final reopened = await databaseFactoryFfi.openDatabase(path);
      addTearDown(reopened.close);
      final reader = NotificationsLocalDataSource(
        origin: origin,
        database: reopened,
      );
      expect((await reader.readLocal(user)).items.single.id, 'p1');
      expect((await reader.readLocal(user)).unreadCount, 0);
      expect(await reader.readCursor(user), 1);
      expect((await reader.nextPending(user))?.id, 'p1');
    },
  );

  test(
    'merges socket and push once without replacing canonical copy',
    () async {
      final changes = <NotificationStorageChange>[];
      final subscription = local.changes.listen(changes.add);
      addTearDown(subscription.cancel);
      await local.readLocal(user);
      final push = item('n1', body: 'Private preview suppressed');
      final canonical = item('n1');
      await local.upsertPush(user, push, isCurrent: () => true);
      expect(await local.applyEvent(user, event(1, canonical)), isTrue);
      await local.upsertPush(user, push, isCurrent: () => true);
      final feed = await local.readLocal(user);
      expect(feed.items.single.body, canonical.body);
      expect(feed.items.single.outingId, 'fixture-outing');
      expect(feed.items.single.messageId, 'fixture-message');
      expect(feed.unreadCount, 1);
      expect(changes.map((change) => change.items.single.body), [
        push.body,
        canonical.body,
      ]);
      expect((await local.readLocal('other-user')).items, isEmpty);
      final otherOrigin = NotificationsLocalDataSource(
        origin: 'https://different.yalla.invalid',
        database: database,
      );
      expect((await otherOrigin.readLocal(user)).items, isEmpty);
      expect(
        await local.upsertPush('other-user', push, isCurrent: () => true),
        isFalse,
      );
      expect(
        await local.upsertPush(user, item('n2'), isCurrent: () => false),
        isFalse,
      );
    },
  );

  test('publishes only newly changed rows after a background write', () async {
    await local.applyEvent(user, event(1, item('older')));
    final snapshot = await local.readLocal(user);
    final nextChange = local.changes.first;
    final background = NotificationsLocalDataSource(
      origin: origin,
      database: database,
    );
    await background.upsertPush(
      user,
      item('newer', minutes: 1),
      isCurrent: () => true,
      cursor: 3,
    );
    await local.reloadLocal(user);
    final change = await nextChange;
    expect(change.items.single.id, 'newer');
    expect(change.unreadCount, 2);
    expect(change.pushRevision, 3);
    expect(change.localRevision, greaterThan(snapshot.localRevision!));
    expect(await local.readCursor(user), 1);
    expect((await local.readLocal(user)).items.map((item) => item.id), [
      'newer',
      'older',
    ]);
  });

  test(
    'gapped realtime events show immediately and catch-up is atomic',
    () async {
      final newest = event(
        2,
        item('updated', body: 'new copy', unread: false),
        kind: NotificationSyncKind.updated,
        createdCursor: 1,
      );
      expect(await local.applyEvent(user, newest), isFalse);
      expect((await local.readLocal(user)).items.single.body, 'new copy');
      expect(await local.readCursor(user), 0);
      await expectLater(
        local.applySyncPage(
          user,
          NotificationSyncPage(events: [newest], cursor: 2, hasMore: false),
          afterCursor: 0,
        ),
        throwsFormatException,
      );
      expect(await local.readCursor(user), 0);
      await local.applySyncPage(
        user,
        NotificationSyncPage(
          events: [
            event(1, item('updated', body: 'old copy')),
            newest,
          ],
          cursor: 2,
          hasMore: false,
        ),
        afterCursor: 0,
      );
      expect(await local.readCursor(user), 2);
      expect((await local.readLocal(user)).items.single.body, 'new copy');
      expect((await local.readLocal(user)).unreadCount, 0);
      final deleted = event(
        3,
        item('updated'),
        kind: NotificationSyncKind.deleted,
      );
      await local.applyEvent(user, deleted);
      expect(
        await local.upsertPush(user, item('updated'), isCurrent: () => true),
        isFalse,
      );
      expect((await local.readLocal(user)).items, isEmpty);
      expect(await local.readCursor(user), 3);
    },
  );

  test('older deletion replay preserves a newer canonical revision', () async {
    final fixture = item('replaced');
    await local.applyEvent(user, event(1, fixture));
    await local.applyEvent(user, event(3, fixture, createdCursor: 3));
    await local.applyEvent(
      user,
      event(2, fixture, kind: NotificationSyncKind.deleted),
    );
    expect((await local.readLocal(user)).items.single.id, 'replaced');
    expect(await local.readCursor(user), 2);
  });

  test(
    'mark-all persists cutoff and queues known push-only IDs separately',
    () async {
      await local.applyEvent(user, event(1, item('first')));
      await local.upsertPush(user, item('push'), isCurrent: () => true);
      await local.queueMarkAllRead(user);
      final recovered = NotificationsLocalDataSource(
        origin: origin,
        database: database,
      );
      expect((await recovered.readLocal(user)).unreadCount, 0);
      expect(await recovered.nextPending(user), (id: null, throughCursor: 1));
      await recovered.applyEvent(user, event(2, item('after', minutes: 1)));
      expect(
        (await recovered.readLocal(user)).items
            .where((item) => item.unread)
            .single
            .id,
        'after',
      );
      await recovered.acknowledgeRead(
        user,
        id: null,
        throughCursor: 1,
        missing: false,
      );
      await recovered.applyEvent(
        user,
        event(
          3,
          item('first', body: 'Updated before acknowledgement'),
          kind: NotificationSyncKind.updated,
          createdCursor: 1,
        ),
      );
      final first = (await recovered.readLocal(user)).items
          .singleWhere((item) => item.id == 'first');
      expect(first.unread, isFalse);
      expect(first.body, 'Updated before acknowledgement');
      expect(await recovered.nextPending(user), (id: 'push', throughCursor: 0));
      await recovered.acknowledgeRead(
        user,
        id: 'push',
        throughCursor: 0,
        missing: false,
      );
      expect(await recovered.nextPending(user), isNull);
      expect((await recovered.readLocal(user)).unreadCount, 1);
    },
  );

  test(
    'a stale preferences read cannot overwrite a newer successful write',
    () async {
      final remote = _RemotePreferences();
      final repository = NotificationsRepositoryImpl(
        remote: remote,
        networkInfo: _Online(),
        local: local,
        activeUserId: () => user,
      );
      final changed = <NotificationStorageChange>[];
      final subscription = repository.changes.listen(changed.add);
      addTearDown(subscription.cancel);
      final refresh = repository.refreshPreferences(
        user,
        isCurrent: () => true,
      );
      expect(
        (await repository.updatePreferences({'pushEnabled': false})).isRight(),
        isTrue,
      );
      remote.beforePatch.complete({'pushEnabled': true});
      await refresh;
      expect(
        (await repository.readLocal(user)).preferences['pushEnabled'],
        isFalse,
      );
      expect(changed.single.preferences?['pushEnabled'], isFalse);
    },
  );
}

class _Online implements NetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

class _RemotePreferences extends Fake
    implements
        NotificationsRemoteDataSource,
        NotificationPreferencesRemoteDataSource {
  final beforePatch = Completer<Map<String, bool>>();

  @override
  Future<Map<String, bool>> getPreferences(String userId) => beforePatch.future;

  @override
  Future<Map<String, bool>> updatePreferences(
    String userId,
    Map<String, bool> patch,
  ) async => patch;
}
