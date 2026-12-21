import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/domain/entities/outing_chat_read_result.dart';
import 'package:yalla_5roga/features/chat/domain/repositories/outing_chat_repository.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_typing.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';

class _FakeChatRepository implements OutingChatRepository {
  @override
  List<ChatMessage> cachedMessages(String outingId) => const [];

  @override
  Future<void> clearCache() async {}

  @override
  Future<Either<Failure, ChatMessage>> getMessage(
    String outingId,
    String messageId,
  ) async => const Left(CacheFailure('none'));

  @override
  Future<Either<Failure, List<ChatMessage>>> getMessages(
    String outingId, {
    bool forceRefresh = false,
  }) async => const Right([]);

  @override
  Future<Either<Failure, List<ChatMessage>>> getOlderMessages(
    String outingId,
  ) async => const Right([]);

  @override
  bool hasOlderMessages(String outingId) => false;

  @override
  Future<Either<Failure, OutingChatReadResult>> markRead(
    String outingId,
  ) async => Right(
    OutingChatReadResult(
      outingId: outingId,
      unreadCount: 0,
      unreadChatCount: 0,
    ),
  );

  @override
  Future<Either<Failure, ChatMessage>> mutateMessage(
    String outingId,
    String messageId, {
    String? text,
  }) async => const Left(CacheFailure('none'));

  @override
  Future<Either<Failure, ChatMessage>> retryMessage(
    ChatMessage message,
  ) async => Right(message);

  @override
  Future<Either<Failure, ChatMessage>> sendMessage({
    required String outingId,
    required String text,
    required String senderId,
    required String senderName,
    String? avatar,
  }) async => const Left(CacheFailure('none'));
}

void main() {
  test('formatTypingIndicator matches English and Arabic copy rules', () {
    final en = L10n(const Locale('en'));
    final ar = L10n(const Locale('ar'));

    expect(formatTypingIndicator(en, const []), isNull);
    expect(formatTypingIndicator(en, const ['Ahmed']), 'Ahmed is typing...');
    expect(
      formatTypingIndicator(en, const ['Ahmed', 'Mohamed']),
      'Ahmed and Mohamed are typing...',
    );
    expect(
      formatTypingIndicator(en, const ['Ahmed', 'Mohamed', 'Sara']),
      'Several people are typing...',
    );

    expect(formatTypingIndicator(ar, const []), isNull);
    expect(formatTypingIndicator(ar, const ['أحمد']), 'أحمد يكتب الآن...');
    expect(
      formatTypingIndicator(ar, const ['أحمد', 'محمد']),
      'أحمد ومحمد يكتبان الآن...',
    );
    expect(
      formatTypingIndicator(ar, const ['أحمد', 'محمد', 'سارة']),
      'عدة أشخاص يكتبون الآن...',
    );
  });

  test(
    'ChatTypingController throttles local updates and stops on inactivity or clear',
    () async {
      final emitted = <(String, bool)>[];
      var clock = DateTime(2026, 12, 21, 10, 0, 0);
      final controller = ChatTypingController(
        emitInterval: const Duration(milliseconds: 120),
        inactivityTimeout: const Duration(milliseconds: 180),
        remoteExpiry: const Duration(milliseconds: 220),
        now: () => clock,
        onEmit: (outingId, isTyping) => emitted.add((outingId, isTyping)),
        onChanged: () {},
      );
      addTearDown(controller.dispose);

      controller.notifyTextChanged('o1', 'H');
      clock = clock.add(const Duration(milliseconds: 50));
      controller.notifyTextChanged('o1', 'He');
      clock = clock.add(const Duration(milliseconds: 50));
      controller.notifyTextChanged('o1', 'Hel');
      expect(emitted, [('o1', true)]);

      clock = clock.add(const Duration(milliseconds: 40));
      controller.notifyTextChanged('o1', 'Hell');
      expect(emitted, [('o1', true), ('o1', true)]);

      controller.notifyTextChanged('o1', '   ');
      expect(emitted, [('o1', true), ('o1', true), ('o1', false)]);

      controller.notifyTextChanged('o1', 'Again');
      expect(emitted.last, ('o1', true));
      await Future<void>.delayed(const Duration(milliseconds: 240));
      expect(emitted.last, ('o1', false));
    },
  );

  test(
    'ChatTypingController expires remote typing without flicker and excludes self',
    () async {
      var changes = 0;
      final controller = ChatTypingController(
        remoteExpiry: const Duration(milliseconds: 160),
        onEmit: (_, _) {},
        onChanged: () => changes++,
      );
      addTearDown(controller.dispose);

      controller.handleRemoteEvent(
        const OutingChatTypingSocketEvent(
          outingId: 'o1',
          userId: 'me',
          displayName: 'Self',
          isTyping: true,
        ),
        currentUserId: 'me',
      );
      expect(controller.typingUsersFor('o1', excludeUserId: 'me'), isEmpty);

      controller.handleRemoteEvent(
        const OutingChatTypingSocketEvent(
          outingId: 'o1',
          userId: 'u1',
          displayName: 'Ahmed',
          isTyping: true,
        ),
        currentUserId: 'me',
      );
      expect(changes, 1);

      // Refresh before expiry: should keep user active without flickering or duplicate notify.
      await Future<void>.delayed(const Duration(milliseconds: 90));
      controller.handleRemoteEvent(
        const OutingChatTypingSocketEvent(
          outingId: 'o1',
          userId: 'u1',
          displayName: 'Ahmed',
          isTyping: true,
        ),
        currentUserId: 'me',
      );
      expect(changes, 1);
      expect(
        controller.typingUsersFor('o1', excludeUserId: 'me').single.displayName,
        'Ahmed',
      );

      // Auto-expires once updates stop arriving.
      await Future<void>.delayed(const Duration(milliseconds: 210));
      expect(controller.typingUsersFor('o1', excludeUserId: 'me'), isEmpty);
      expect(changes, 2);

      // Explicit stop and message-arrival clear remove immediately.
      controller.handleRemoteEvent(
        const OutingChatTypingSocketEvent(
          outingId: 'o1',
          userId: 'u2',
          displayName: 'Mohamed',
          isTyping: true,
        ),
        currentUserId: 'me',
      );
      controller.clearRemoteUser('o1', 'u2');
      expect(controller.typingUsersFor('o1'), isEmpty);
    },
  );

  test(
    'ChatTypingController clears stale state on clearOuting, clearAll, and dispose',
    () async {
      var changes = 0;
      final emitted = <(String, bool)>[];
      final controller = ChatTypingController(
        remoteExpiry: const Duration(milliseconds: 120),
        onEmit: (outingId, isTyping) => emitted.add((outingId, isTyping)),
        onChanged: () => changes++,
      );

      controller.notifyTextChanged('o1', 'typing');
      controller.handleRemoteEvent(
        const OutingChatTypingSocketEvent(
          outingId: 'o1',
          userId: 'u1',
          displayName: 'Ahmed',
          isTyping: true,
        ),
      );
      controller.handleRemoteEvent(
        const OutingChatTypingSocketEvent(
          outingId: 'o2',
          userId: 'u2',
          displayName: 'Sara',
          isTyping: true,
        ),
      );

      controller.clearOuting('o1', emitStop: true);
      expect(controller.typingUsersFor('o1'), isEmpty);
      expect(controller.typingUsersFor('o2').length, 1);
      expect(emitted.last, ('o1', false));

      final changesBeforeDispose = changes;
      controller.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(changes, changesBeforeDispose);
    },
  );

  test('OutingChatProvider emits stop on unsubscribe and disposes cleanly', () async {
    final emitted = <(String, bool)>[];
    final provider = OutingChatProvider(
      repository: _FakeChatRepository(),
      typingEmitInterval: const Duration(milliseconds: 50),
      typingInactivityTimeout: const Duration(seconds: 10),
      emitTypingOverride: (outingId, isTyping) =>
          emitted.add((outingId, isTyping)),
    );

    await provider.subscribe('o1', userId: 'me');
    provider.notifyTyping('o1', 'Hello');
    expect(emitted, [('o1', true)]);

    await provider.unsubscribe('o1');
    expect(emitted, [('o1', true), ('o1', false)]);

    // Inactive outing does not emit.
    provider.notifyTyping('o1', 'After leave');
    expect(emitted.length, 2);

    provider.dispose();
  });
}
