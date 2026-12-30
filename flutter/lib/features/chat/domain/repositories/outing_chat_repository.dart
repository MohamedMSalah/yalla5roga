import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/domain/entities/outing_chat_read_result.dart';

abstract class OutingChatRepository {
  List<ChatMessage> cachedMessages(String outingId);

  Future<Either<Failure, List<ChatMessage>>> getMessages(
    String outingId, {
    bool forceRefresh = false,
  });

  Future<Either<Failure, ChatMessage>> getMessage(
    String outingId,
    String messageId,
  );

  bool hasOlderMessages(String outingId);
  Future<Either<Failure, List<ChatMessage>>> getOlderMessages(String outingId);

  Future<Either<Failure, ChatMessage>> sendMessage({
    required String outingId,
    required String text,
    required String senderId,
    required String senderName,
    String? avatar,
    String? replyToMessageId,
    ChatReplyReference? replyTo,
  });

  Future<Either<Failure, ChatMessage>> sendVoiceMessage({
    required String outingId,
    required String audioMediaId,
    required int audioDurationMs,
    required List<int> audioWaveform,
    required String senderId,
    required String senderName,
    required String clientMessageId,
    String? avatar,
    String? replyToMessageId,
    ChatReplyReference? replyTo,
  }) async => const Left(CacheFailure('Voice messages are not configured'));

  Future<Either<Failure, OutingChatReadResult>> markRead(String outingId);

  Future<Either<Failure, List<ChatMessageStatusUpdate>>> markMessagesDelivered(
    String outingId,
    List<String> messageIds,
  ) async => const Right([]);

  Future<Either<Failure, List<ChatMessageStatusUpdate>>> markMessagesRead(
    String outingId,
    List<String> messageIds,
  ) async => const Right([]);

  Future<Either<Failure, List<ChatMessageReceiptDetail>>> getMessageReceipts(
    String outingId,
    String messageId,
  ) async => const Right([]);

  Future<Either<Failure, ChatMessage>> mutateMessage(
    String outingId,
    String messageId, {
    String? text,
  });
  Future<Either<Failure, ChatMessage>> retryMessage(ChatMessage message);

  Future<Either<Failure, ChatMessage>> enqueueVoiceMessage(
    ChatMessage message,
  ) async => Right(message);

  Future<void> updateQueuedVoiceMessage(ChatMessage message) async {}

  Future<void> removeQueuedVoiceMessage(String clientMessageId) async {}

  void markVoiceSendActive(String clientMessageId) {}

  void markVoiceSendInactive(String clientMessageId) {}

  Future<void> clearCache();
}
