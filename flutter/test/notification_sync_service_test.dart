import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/notification_button.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';
import 'package:yalla_5roga/features/notifications/data/models/notification_model.dart';
import 'package:yalla_5roga/features/notifications/data/services/notification_sync_service.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/pages/notifications_page.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

void main() {
  test('a newer SQLite snapshot wins over buffered storage changes', () async {
    final repository = _Inbox()..hydration = Completer<NotificationsFeed>();
    final provider = NotificationsProvider(
      repository: repository,
      inbox: repository,
    );
    addTearDown(() async {
      provider.dispose();
      await repository.writes.close();
    });

    provider.bindAccount('member');
    const old = NotificationItem(
      id: 'item',
      body: 'Old',
      time: '',
      unread: true,
    );
    const read = NotificationItem(
      id: 'item',
      body: 'Read',
      time: '',
      unread: false,
    );
    repository.writes.add(
      const NotificationStorageChange(
        userId: 'member',
        items: [old],
        deletedIds: [],
        unreadCount: 1,
        localRevision: 1,
      ),
    );
    repository.hydration!.complete(
      const NotificationsFeed(items: [read], unreadCount: 0, localRevision: 2),
    );
    await Future<void>.delayed(Duration.zero);
    expect(provider.item('item')?.body, 'Read');
    expect(provider.unreadCount, 0);
  });

  testWidgets(
    'the global inbox updates badges and keyed cards without a route fetch',
    (tester) async {
      final repository = _Inbox();
      final socket = _Socket();
      final service = NotificationSyncService(
        repository: repository,
        socket: socket,
      );
      final provider = NotificationsProvider(
        repository: repository,
        inbox: repository,
      );
      addTearDown(() async {
        service.dispose();
        provider.dispose();
        await socket.dispose();
        await repository.writes.close();
        Get.reset();
      });
      provider.bindAccount('member');
      service.bindAccount('member');
      service.setNetworkAvailable(true);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: GetMaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: const [L10n.delegate],
            builder: (context, child) {
              Responsive.init(context);
              return child!;
            },
            home: const Scaffold(body: NotificationButton()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(repository.requests, [0]);

      socket.emit(_event(1, 'first', body: 'Received before opening'));
      socket.emit(
        _event(1, 'other', body: 'Private to someone else', owner: 'other'),
      );
      await tester.pumpAndSettle();
      expect(repository.rows.keys, ['first']);
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byType(NotificationButton));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsPage), findsOneWidget);
      expect(find.text('Received before opening'), findsOneWidget);
      expect(repository.requests, [0]);

      socket.emit(_event(2, 'newer', body: 'Received while open', seconds: 2));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('notification:newer'))).dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('notification:first')))
              .dy,
        ),
      );
      final unchangedRow = tester.element(
        find.byKey(const ValueKey('notification:newer')),
      );
      socket.emit(
        _event(
          3,
          'first',
          body: 'Read on another device',
          kind: 'updated',
          read: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(provider.unreadCount, 1);
      expect(find.text('Read on another device'), findsOneWidget);
      expect(
        tester.element(find.byKey(const ValueKey('notification:newer'))),
        same(unchangedRow),
      );
      expect(repository.requests, [0]);

      provider.bindAccount(null);
      service.bindAccount(null);
      socket.emit(_event(4, 'late', body: 'Previous session'));
      await tester.pumpAndSettle();
      expect(provider.unreadCount, 0);
      expect(repository.rows.containsKey('late'), isFalse);
    },
  );

  testWidgets(
    'a cursor gap keeps the live card and recovers the missing change',
    (tester) async {
      final repository = _Inbox();
      final socket = _Socket();
      final service = NotificationSyncService(
        repository: repository,
        socket: socket,
      );
      addTearDown(() async {
        service.dispose();
        await socket.dispose();
        await repository.writes.close();
      });
      service.bindAccount('member');
      service.setNetworkAvailable(true);
      await tester.pump(const Duration(milliseconds: 120));
      final missed = _event(1, 'missed', body: 'Missed while disconnected');
      final live = _event(2, 'live', body: 'Still delivered immediately');
      repository.server.addAll(
        [missed, live].map(NotificationSyncEventModel.fromJson),
      );
      socket.emit(live);
      await tester.pump();
      expect(repository.rows.keys, ['live']);
      expect(repository.cursor, 0);

      await tester.pump(const Duration(milliseconds: 120));
      expect(repository.rows.keys, unorderedEquals(['missed', 'live']));
      expect(repository.cursor, 2);
      expect(repository.requests, [0, 0]);

      repository.announcePush(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(repository.requests, [0, 0]);

      repository.server.add(
        NotificationSyncEventModel.fromJson(
          _event(3, 'push', body: 'The only indication of a missed event'),
        ),
      );
      repository.announcePush(3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 120));
      expect(repository.cursor, 3);
      expect(repository.rows.containsKey('push'), isTrue);
      expect(repository.requests, [0, 0, 2]);
    },
  );
}

Map<String, dynamic> _event(
  int cursor,
  String id, {
  required String body,
  String owner = 'member',
  String kind = 'new',
  int seconds = 0,
  bool read = false,
}) {
  final created = DateTime.utc(2026, 12, 9, 10, 0, seconds).toIso8601String();
  return {
    'cursor': '$cursor',
    'kind': kind,
    'user_id': owner,
    'notification_id': id,
    'notification': {
      'id': id,
      'user_id': owner,
      'body': body,
      'type': 'system',
      'is_read': read,
      'created_at': created,
      'updated_at': created,
      'revision': '$cursor',
    },
  };
}

class _Socket extends OutingChatSocketClient {
  _Socket()
    : super(
        baseUrl: 'http://inbox.test',
        tokenProvider: ({forceRefresh = false}) async => null,
      );

  final incoming = StreamController<NotificationSocketEvent>.broadcast();

  void emit(Map<String, dynamic> event) =>
      incoming.add((session: sessionGeneration, data: event));

  @override
  Stream<NotificationSocketEvent> get notificationChanges => incoming.stream;

  @override
  Future<void> ensureConnected() async {}

  @override
  Future<void> dispose() async {
    await incoming.close();
    await super.dispose();
  }
}

class _Inbox implements NotificationsRepository, NotificationSyncRepository {
  final writes = StreamController<NotificationStorageChange>.broadcast();
  final rows = <String, NotificationItem>{};
  final requests = <int>[];
  final server = <NotificationSyncEvent>[];
  var cursor = 0;
  Completer<NotificationsFeed>? hydration;

  int get unread => rows.values.where((item) => item.unread).length;

  void announcePush(int revision) {
    writes.add(
      NotificationStorageChange(
        userId: 'member',
        items: const [],
        deletedIds: const [],
        unreadCount: unread,
        pushRevision: revision,
      ),
    );
  }

  @override
  Stream<NotificationStorageChange> get changes => writes.stream;

  @override
  Future<NotificationsFeed> readLocal(String userId) async {
    if (hydration case final pending?) return pending.future;
    return NotificationsFeed(unreadCount: unread, items: rows.values.toList());
  }

  @override
  Future<int> readCursor(String userId) async => cursor;

  @override
  Future<bool> applyEvent(String userId, NotificationSyncEvent event) async {
    final item = event.notification!;
    rows[item.id] = item;
    writes.add(
      NotificationStorageChange(
        userId: userId,
        items: [item],
        deletedIds: const [],
        unreadCount: unread,
      ),
    );
    if (event.cursor == cursor + 1) cursor++;
    return event.cursor <= cursor;
  }

  @override
  Future<NotificationSyncPage> fetchSyncPage(
    String userId,
    int afterCursor,
  ) async {
    requests.add(afterCursor);
    final events = server.where((event) => event.cursor > afterCursor).toList();
    return NotificationSyncPage(
      events: events,
      cursor: events.isEmpty ? afterCursor : events.last.cursor,
      hasMore: false,
    );
  }

  @override
  Future<void> applySyncPage(
    String userId,
    NotificationSyncPage page, {
    required int afterCursor,
  }) async {
    for (final event in page.events) {
      await applyEvent(userId, event);
    }
  }

  @override
  Future<void> flushPending(
    String userId, {
    required bool Function() isCurrent,
  }) async {}

  @override
  Future<void> refreshPreferences(
    String userId, {
    required bool Function() isCurrent,
  }) async {}

  @override
  void clearCache() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
