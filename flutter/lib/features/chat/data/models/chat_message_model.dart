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
    super.messageType,
    super.audioUrl,
    super.audioDurationMs,
    super.audioWaveform,
    super.localAudioPath,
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
      messageType: message.messageType,
      audioUrl: message.audioUrl,
      audioDurationMs: message.audioDurationMs,
      audioWaveform: message.audioWaveform,
      localAudioPath: message.localAudioPath,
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
      deliveryStatus: MessageDeliveryStatus.values.firstWhere(
        (status) =>
            status.name ==
            (apiString(json['delivery_status']) ??
                apiString(json['deliveryStatus'])),
        orElse: () => MessageDeliveryStatus.sent,
      ),
      messageType: typeRaw == 'voice'
          ? ChatMessageType.voice
          : ChatMessageType.text,
      audioUrl: apiString(json['audio_url']) ?? apiString(json['audioUrl']),
      audioDurationMs: durationMs,
      audioWaveform: List.unmodifiable(waveform),
      localAudioPath:
          apiString(json['localAudioPath']) ??
          apiString(json['local_audio_path']),
    );
  }
}
