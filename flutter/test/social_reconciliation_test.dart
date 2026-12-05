import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/domain/entities/outing_chat_read_result.dart';
import 'package:yalla_5roga/features/chat/domain/repositories/outing_chat_repository.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

void main() {
  test(
    'REST history and an explicit chat read work while the socket reconnects',
    () async {
      final repository = _Chat();
      final socket = _DisconnectedSocket();
      final provider = OutingChatProvider(
        repository: repository,
        socketClient: socket,
      );
      addTearDown(provider.dispose);

      await provider.subscribe('outing', userId: 'member');

      expect(provider.messagesFor('outing').single.id, 'message');
      expect(repository.readOutings, isEmpty);
      await provider.markRead('outing');

      expect(repository.readOutings, ['outing']);
      expect(provider.unreadFor('outing'), 2);
    },
  );

  test('a superseded inbox response cannot finish a newer refresh', () async {
    final repository = _Inbox();
    final provider = NotificationsProvider(repository: repository);
    addTearDown(provider.dispose);

    final first = provider.refresh();
    final latest = provider.refresh(forceRefresh: true);
    repository.complete(0, unread: 4);
    await first;

    expect(provider.isInitialLoading, isTrue);
    expect(provider.isLoading, isTrue);
    expect(provider.unreadCount, 0);

    repository.complete(1, unread: 2);
    await latest;
    expect(provider.hasLoaded, isTrue);
    expect(provider.unreadCount, 2);
  });

  test(
    'an inbox response from the previous session cannot mark the inbox loaded',
    () async {
      final repository = _Inbox();
      final provider = NotificationsProvider(repository: repository);
      addTearDown(provider.dispose);

      final request = provider.refresh();
      provider.clear();
      repository.complete(0, unread: 4);
      await request;

      expect(provider.hasLoaded, isFalse);
      expect(provider.unreadCount, 0);
    },
  );
}

class _DisconnectedSocket extends OutingChatSocketClient {
  _DisconnectedSocket()
    : super(
        baseUrl: 'http://test',
        tokenProvider: ({bool forceRefresh = false}) async => null,
      );

  @override
  Future<void> joinOuting(String outingId) async {}
}

class _Chat implements OutingChatRepository {
  final readOutings = <String>[];

  @override
  List<ChatMessage> cachedMessages(String outingId) => const [];

  @override
  Future<Either<Failure, List<ChatMessage>>> getMessages(
    String outingId, {
    bool forceRefresh = false,
  }) async => const Right([
    ChatMessage(
      id: 'message',
      sender: 'Organizer',
      senderId: 'organizer',
      text: 'Meet at the entrance',
      time: '12:00',
      isMine: false,
    ),
  ]);

  @override
  Future<Either<Failure, OutingChatReadResult>> markRead(
    String outingId,
  ) async {
    readOutings.add(outingId);
    return Right(
      OutingChatReadResult(
        outingId: outingId,
        unreadCount: 2,
        unreadChatCount: 1,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Inbox implements NotificationsRepository {
  final _requests = <Completer<Either<Failure, NotificationsFeed>>>[];

  @override
  Future<Either<Failure, NotificationsFeed>> getNotifications({
    bool forceRefresh = false,
  }) {
    final request = Completer<Either<Failure, NotificationsFeed>>();
    _requests.add(request);
    return request.future;
  }

  void complete(int index, {required int unread}) {
    _requests[index].complete(
      Right(NotificationsFeed(unreadCount: unread, items: const [])),
    );
  }

  @override
  void clearCache() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
