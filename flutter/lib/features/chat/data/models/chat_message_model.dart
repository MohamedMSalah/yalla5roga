import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';

class ChatMessageModel extends ChatMessage {
  const ChatMessageModel({
    required super.id,
    required super.sender,
    required super.text,
    required super.time,
    required super.isMine,
    super.outingId,
    super.avatar,
    super.senderId,
    super.clientMessageId,
    super.sentAt,
    super.deliveryStatus,
    super.failureReason,
    super.messageType,
    super.audioUrl,
    super.audioDurationMs,
    super.audioWaveform,
    super.localAudioPath,
    super.replyToMessageId,
    super.replyTo,
    super.totalRecipients,
    super.deliveredCount,
    super.readCount,
  });

  factory ChatMessageModel.fromEntity(ChatMessage message) {
    return ChatMessageModel(
      id: message.id,
      outingId: message.outingId,
      sender: message.sender,
      text: message.text,
      time: message.time,
      isMine: message.isMine,
      avatar: message.avatar,
      senderId: message.senderId,
      clientMessageId: message.clientMessageId,
      sentAt: message.sentAt,
      deliveryStatus: message.deliveryStatus,
      failureReason: message.failureReason,
      messageType: message.messageType,
      audioUrl: message.audioUrl,
      audioDurationMs: message.audioDurationMs,
      audioWaveform: message.audioWaveform,
      localAudioPath: message.localAudioPath,
      replyToMessageId: message.replyToMessageId,
      replyTo: message.replyTo,
      totalRecipients: message.totalRecipients,
      deliveredCount: message.deliveredCount,
      readCount: message.readCount,
    );
  }

  factory ChatMessageModel.fromJson(
    Map<dynamic, dynamic> json, {
    String? outingId,
  }) {
    final sentAtRaw =
        apiString(json['sent_at']) ??
        apiString(json['sentAt']) ??
        apiString(json['createdAt']);
    final typeRaw =
        apiString(json['message_type']) ?? apiString(json['messageType']);
    final rawDuration = json['audio_duration_ms'] ?? json['audioDurationMs'];
    final durationMs = rawDuration is num ? rawDuration.toInt() : null;
    final rawWaveform = json['audio_waveform'] ?? json['audioWaveform'];
    final waveform = <int>[
      if (rawWaveform is List)
        for (final value in rawWaveform.take(64))
          if (value is num && value.isFinite) value.round().clamp(0, 100),
    ];
    final rawReply = json['reply_to'] ?? json['replyTo'];
    final replyTo = rawReply is Map
        ? ChatReplyReference.fromJson(rawReply)
        : null;
    final totalRecipients = json['total_recipients'] ?? json['totalRecipients'];
    final deliveredCount = json['delivered_count'] ?? json['deliveredCount'];
    final readCount = json['read_count'] ?? json['readCount'];

    return ChatMessageModel(
      id: apiString(json['id']) ?? '',
      outingId:
          apiString(json['outing_id']) ??
          apiString(json['outingId']) ??
          outingId,
      sender: apiString(json['sender']) ?? '',
      text: apiString(json['text']) ?? '',
      time: apiString(json['time']) ?? '',
      isMine: apiBool(json['isMine']),
      avatar: apiString(json['avatar']),
      senderId: apiString(json['sender_id']) ?? apiString(json['senderId']),
      clientMessageId:
          apiString(json['client_message_id']) ??
          apiString(json['clientMessageId']),
      sentAt: DateTime.tryParse(sentAtRaw ?? ''),
      deliveryStatus: parseDeliveryStatus(
        apiString(json['delivery_status']) ?? apiString(json['deliveryStatus']),
      ),
      failureReason: ChatMessageFailureReason.tryParse(
        json['failureReason'] ?? json['failure_reason'],
      ),
      messageType: switch (typeRaw) {
        'voice' => ChatMessageType.voice,
        'image' => ChatMessageType.image,
        'video' => ChatMessageType.video,
        _ => ChatMessageType.text,
      },
      audioUrl: apiString(json['audio_url']) ?? apiString(json['audioUrl']),
      audioDurationMs: durationMs,
      audioWaveform: List.unmodifiable(waveform),
      localAudioPath:
          apiString(json['localAudioPath']) ??
          apiString(json['local_audio_path']),
      replyToMessageId:
          apiString(json['reply_to_message_id']) ??
          apiString(json['replyToMessageId']) ??
          replyTo?.id,
      replyTo: replyTo,
      totalRecipients: totalRecipients is num ? totalRecipients.toInt() : 0,
      deliveredCount: deliveredCount is num ? deliveredCount.toInt() : 0,
      readCount: readCount is num ? readCount.toInt() : 0,
    );
  }
}
