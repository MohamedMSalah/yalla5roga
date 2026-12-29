enum MessageDeliveryStatus { pending, failed, sent, delivered, seen }

enum ChatMessageType { text, voice }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.time,
    required this.isMine,
    this.outingId,
    this.avatar,
    this.senderId,
    this.clientMessageId,
    this.sentAt,
    this.deliveryStatus = MessageDeliveryStatus.sent,
    this.messageType = ChatMessageType.text,
    this.audioUrl,
    this.audioDurationMs,
    this.audioWaveform = const [],
    this.localAudioPath,
  });

  final String id;
  final String? outingId;
  final String sender;
  final String text;

  /// Display time string (or format [sentAt] in UI when available).
  final String time;
  final bool isMine;
  final String? avatar;
  final String? senderId;
  final String? clientMessageId;
  final DateTime? sentAt;
  final MessageDeliveryStatus deliveryStatus;
  final ChatMessageType messageType;
  final String? audioUrl;
  final int? audioDurationMs;
  final List<int> audioWaveform;

  /// Transient local recording path used for instant playback before reload.
  final String? localAudioPath;

  bool get isVoice => messageType == ChatMessageType.voice;

  bool get isDeleted => isVoice
      ? (audioUrl == null || audioUrl!.isEmpty) &&
            (localAudioPath == null || localAudioPath!.isEmpty)
      : text.isEmpty;

  DateTime? get editDeadline => sentAt?.add(const Duration(minutes: 1));

  bool canEditAt(DateTime now) =>
      !isVoice &&
      text.isNotEmpty &&
      !id.startsWith('local_') &&
      editDeadline?.isAfter(now) == true;

  ChatMessage copyWith({
    String? id,
    String? outingId,
    String? sender,
    String? text,
    String? time,
    bool? isMine,
    String? avatar,
    String? senderId,
    String? clientMessageId,
    DateTime? sentAt,
    MessageDeliveryStatus? deliveryStatus,
    ChatMessageType? messageType,
    String? audioUrl,
    int? audioDurationMs,
    List<int>? audioWaveform,
    String? localAudioPath,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      outingId: outingId ?? this.outingId,
      sender: sender ?? this.sender,
      text: text ?? this.text,
      time: time ?? this.time,
      isMine: isMine ?? this.isMine,
      avatar: avatar ?? this.avatar,
      senderId: senderId ?? this.senderId,
      clientMessageId: clientMessageId ?? this.clientMessageId,
      sentAt: sentAt ?? this.sentAt,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      messageType: messageType ?? this.messageType,
      audioUrl: audioUrl ?? this.audioUrl,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      audioWaveform: audioWaveform ?? this.audioWaveform,
      localAudioPath: localAudioPath ?? this.localAudioPath,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'outingId': outingId,
    'sender': sender,
    'text': text,
    'time': time,
    'isMine': isMine,
    'avatar': avatar,
    'senderId': senderId,
    'clientMessageId': clientMessageId,
    'sentAt': sentAt?.toIso8601String(),
    'deliveryStatus': deliveryStatus.name,
    'messageType': messageType.name,
    if (audioUrl != null) 'audioUrl': audioUrl,
    if (audioDurationMs != null) 'audioDurationMs': audioDurationMs,
    if (audioWaveform.isNotEmpty) 'audioWaveform': audioWaveform,
    if (localAudioPath != null) 'localAudioPath': localAudioPath,
  };
}
