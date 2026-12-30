import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:yalla_5roga/features/chat/data/models/chat_message_model.dart';
import 'package:yalla_5roga/features/chat/data/models/outing_chat_read_result_model.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/domain/entities/outing_chat_read_result.dart';

abstract class OutingChatDataSource {
  Future<({List<ChatMessage> messages, String? nextCursor})> getMessages(
    String outingId, {
    String? before,
    String? messageId,
  });
  Future<ChatMessage> sendMessage({
    required String outingId,
    required String text,
    required String senderId,
    required String senderName,
    required String clientMessageId,
    String? replyToMessageId,
  });
  Future<ChatMessage> sendVoiceMessage({
    required String outingId,
    required String audioMediaId,
    required int audioDurationMs,
    required List<int> audioWaveform,
    required String senderId,
    required String senderName,
    required String clientMessageId,
    String? replyToMessageId,
  });
  Future<OutingChatReadResult> markRead(String outingId);
  Future<List<ChatMessageStatusUpdate>> markMessagesDelivered(
    String outingId,
    List<String> messageIds,
  );
  Future<List<ChatMessageStatusUpdate>> markMessagesRead(
    String outingId,
    List<String> messageIds,
  );
  Future<List<ChatMessageReceiptDetail>> getMessageReceipts(
    String outingId,
    String messageId,
  );
}

class OutingChatRemoteDataSourceImpl implements OutingChatDataSource {
  const OutingChatRemoteDataSourceImpl(this._client);

  final ApiClient _client;

  @override
  Future<({List<ChatMessage> messages, String? nextCursor})> getMessages(
    String outingId, {
    String? before,
    String? messageId,
  }) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.outingChatMessages(outingId),
        queryParameters: messageId == null
            ? {'limit': 40, 'before': ?before}
            : {'messageId': messageId},
      );
      final items = apiObjectList(
        response.data,
        aliases: const ['messages', 'items'],
      );
      return (
        messages: [
          for (final item in items)
            ChatMessageModel.fromJson(item, outingId: outingId),
        ],
        nextCursor: apiString(response.data?['next_cursor']),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<ChatMessage> sendMessage({
    required String outingId,
    required String text,
    required String senderId,
    required String senderName,
    required String clientMessageId,
    String? replyToMessageId,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.outingChatMessages(outingId),
        data: {
          'text': text,
          'clientMessageId': clientMessageId,
          if (replyToMessageId != null && replyToMessageId.isNotEmpty)
            'replyToMessageId': replyToMessageId,
        },
        options: Options(extra: {expectedUserIdKey: senderId}),
      );
      final payload = apiPayload(response.data);
      return ChatMessageModel.fromJson(payload, outingId: outingId).copyWith(
        sender: senderName,
        text: apiString(payload['text']) ?? text,
        isMine: true,
        senderId:
            apiString(payload['sender_id']) ??
            apiString(payload['senderId']) ??
            senderId,
        sentAt:
            DateTime.tryParse(
              apiString(payload['sent_at']) ??
                  apiString(payload['sentAt']) ??
                  '',
            ) ??
            DateTime.now(),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<ChatMessage> sendVoiceMessage({
    required String outingId,
    required String audioMediaId,
    required int audioDurationMs,
    required List<int> audioWaveform,
    required String senderId,
    required String senderName,
    required String clientMessageId,
    String? replyToMessageId,
  }) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.outingChatMessages(outingId),
        data: {
          'messageType': 'voice',
          'audioMediaId': audioMediaId,
          'audioDurationMs': audioDurationMs,
          'audioWaveform': audioWaveform,
          'clientMessageId': clientMessageId,
          if (replyToMessageId != null && replyToMessageId.isNotEmpty)
            'replyToMessageId': replyToMessageId,
        },
        options: Options(extra: {expectedUserIdKey: senderId}),
      );
      final payload = apiPayload(response.data);
      return ChatMessageModel.fromJson(payload, outingId: outingId).copyWith(
        sender: senderName,
        isMine: true,
        messageType: ChatMessageType.voice,
        senderId:
            apiString(payload['sender_id']) ??
            apiString(payload['senderId']) ??
            senderId,
        sentAt:
            DateTime.tryParse(
              apiString(payload['sent_at']) ??
                  apiString(payload['sentAt']) ??
                  '',
            ) ??
            DateTime.now(),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingChatReadResult> markRead(
    String outingId, {
    String? throughMessageId,
    String? expectedUid,
  }) async {
    try {
      final response = await _client.patch<Map<String, dynamic>>(
        ApiConstants.outingChatRead(outingId),
        data: throughMessageId == null
            ? null
            : {'through_message_id': throughMessageId},
        options: expectedUid == null
            ? null
            : Options(extra: {expectedUserIdKey: expectedUid}),
      );
      final payload = apiPayload(response.data);
      return OutingChatReadResultModel.fromJson(payload, outingId: outingId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<List<ChatMessageStatusUpdate>> markMessagesDelivered(
    String outingId,
    List<String> messageIds,
  ) => _postReceiptAck(
    ApiConstants.outingChatMessagesDelivered(outingId),
    messageIds,
  );

  @override
  Future<List<ChatMessageStatusUpdate>> markMessagesRead(
    String outingId,
    List<String> messageIds,
  ) => _postReceiptAck(
    ApiConstants.outingChatMessagesRead(outingId),
    messageIds,
  );

  Future<List<ChatMessageStatusUpdate>> _postReceiptAck(
    String path,
    List<String> messageIds,
  ) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        path,
        data: {'messageIds': messageIds},
      );
      final raw = response.data?['data'];
      if (raw is! List) return const [];
      final updates = <ChatMessageStatusUpdate>[];
      for (final item in raw) {
        if (item is Map) {
          final parsed = ChatMessageStatusUpdate.tryFromJson(item);
          if (parsed != null) updates.add(parsed);
        }
      }
      return updates;
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<List<ChatMessageReceiptDetail>> getMessageReceipts(
    String outingId,
    String messageId,
  ) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.outingChatMessageReceipts(outingId, messageId),
        useSnapshots: false,
      );
      final raw = response.data?['data'];
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map) ChatMessageReceiptDetail.fromJson(item),
      ];
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  Future<ChatMessage> mutateMessage(
    String outingId,
    String messageId, {
    String? text,
  }) async {
    try {
      final path = '${ApiConstants.outingChatMessages(outingId)}/$messageId';
      final response = text == null
          ? await _client.delete<Map<String, dynamic>>(path)
          : await _client.patch<Map<String, dynamic>>(
              path,
              data: {'text': text},
            );
      return ChatMessageModel.fromJson(
        apiPayload(response.data),
        outingId: outingId,
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  AppException _unwrap(DioException error) {
    if (error.error is AppException) return error.error as AppException;
    return ServerException(error.message ?? 'Server error');
  }
}
