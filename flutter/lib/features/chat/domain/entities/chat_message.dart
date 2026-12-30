enum MessageDeliveryStatus { pending, failed, sent, delivered, read }

extension MessageDeliveryStatusRank on MessageDeliveryStatus {
  /// Monotonic progression rank for server-confirmed statuses.
  /// `failed` is represented as -1 so any persisted status supersedes it.
  int get rank => switch (this) {
    MessageDeliveryStatus.failed => -1,
    MessageDeliveryStatus.pending => 0,
    MessageDeliveryStatus.sent => 1,
    MessageDeliveryStatus.delivered => 2,
    MessageDeliveryStatus.read => 3,
  };
}

enum ChatMessageType { text, voice, image, video }

enum ChatMessageFailureReason {
  recordingFailed,
  audioFileInvalid,
  uploadFailed,
  uploadTimeout,
  authFailed,
  storageUnavailable,
  persistenceFailed,
  socketAckTimeout,
  deliveryFailed,
  networkFailed,
  chatClosed,
  forbidden,
  unknown;

  static ChatMessageFailureReason? tryParse(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    for (final value in ChatMessageFailureReason.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

class ChatReplyReference {
  const ChatReplyReference({
    required this.id,
    required this.senderId,
    required this.sender,
    required this.messageType,
    required this.text,
    this.audioDurationMs,
    this.isDeleted = false,
  });

  final String id;
  final String senderId;
  final String sender;
  final ChatMessageType messageType;
  final String text;
  final int? audioDurationMs;
  final bool isDeleted;

  bool get isVoice => messageType == ChatMessageType.voice;

  factory ChatReplyReference.fromMessage(ChatMessage message) {
    return ChatReplyReference(
      id: message.id,
      senderId: message.senderId ?? '',
      sender: message.sender,
      messageType: message.messageType,
      text: message.text,
      audioDurationMs: message.audioDurationMs,
      isDeleted: message.isDeleted,
    );
  }

  factory ChatReplyReference.fromJson(Map<dynamic, dynamic> json) {
    final typeRaw =
        (json['message_type'] ?? json['messageType'])?.toString() ?? 'text';
    final durationRaw = json['audio_duration_ms'] ?? json['audioDurationMs'];
    return ChatReplyReference(
      id: '${json['id'] ?? ''}',
      senderId: '${json['sender_id'] ?? json['senderId'] ?? ''}',
      sender: '${json['sender'] ?? ''}',
      messageType: _parseMessageType(typeRaw),
      text: '${json['text'] ?? ''}',
      audioDurationMs: durationRaw is num ? durationRaw.toInt() : null,
      isDeleted: json['is_deleted'] == true || json['isDeleted'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sender_id': senderId,
    'sender': sender,
    'message_type': messageType.name,
    'text': text,
    if (audioDurationMs != null) 'audio_duration_ms': audioDurationMs,
    'is_deleted': isDeleted,
  };
}

class ChatMessageStatusUpdate {
  const ChatMessageStatusUpdate({
    required this.messageId,
    required this.deliveryStatus,
    required this.totalRecipients,
    required this.deliveredCount,
    required this.readCount,
  });

  final String messageId;
  final MessageDeliveryStatus deliveryStatus;
  final int totalRecipients;
  final int deliveredCount;
  final int readCount;

  static ChatMessageStatusUpdate? tryFromJson(Map<dynamic, dynamic> json) {
    final id = (json['message_id'] ?? json['messageId'])?.toString() ?? '';
    if (id.isEmpty) return null;
    final rawStatus =
        (json['delivery_status'] ?? json['deliveryStatus'])?.toString() ?? '';
    final status = parseDeliveryStatus(rawStatus);
    final total = json['total_recipients'] ?? json['totalRecipients'];
    final delivered = json['delivered_count'] ?? json['deliveredCount'];
    final read = json['read_count'] ?? json['readCount'];
    return ChatMessageStatusUpdate(
      messageId: id,
      deliveryStatus: status,
      totalRecipients: total is num ? total.toInt() : 0,
      deliveredCount: delivered is num ? delivered.toInt() : 0,
      readCount: read is num ? read.toInt() : 0,
    );
  }
}

class ChatMessageReceiptDetail {
  const ChatMessageReceiptDetail({
    required this.recipientId,
    required this.name,
    this.avatar,
    this.deliveredAt,
    this.readAt,
  });

  final String recipientId;
  final String name;
  final String? avatar;
  final DateTime? deliveredAt;
  final DateTime? readAt;

  factory ChatMessageReceiptDetail.fromJson(Map<dynamic, dynamic> json) {
    return ChatMessageReceiptDetail(
      recipientId: '${json['recipient_id'] ?? json['recipientId'] ?? ''}',
      name: '${json['name'] ?? ''}',
      avatar: json['avatar']?.toString(),
      deliveredAt: DateTime.tryParse(
        '${json['delivered_at'] ?? json['deliveredAt'] ?? ''}',
      ),
      readAt: DateTime.tryParse('${json['read_at'] ?? json['readAt'] ?? ''}'),
    );
  }
}

ChatMessageType _parseMessageType(String? raw) => switch (raw) {
  'voice' => ChatMessageType.voice,
  'image' => ChatMessageType.image,
  'video' => ChatMessageType.video,
  _ => ChatMessageType.text,
};

MessageDeliveryStatus parseDeliveryStatus(String? raw) => switch (raw) {
  'pending' => MessageDeliveryStatus.pending,
  'failed' => MessageDeliveryStatus.failed,
  'delivered' => MessageDeliveryStatus.delivered,
  'read' || 'seen' => MessageDeliveryStatus.read,
  _ => MessageDeliveryStatus.sent,
};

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
    this.failureReason,
    this.messageType = ChatMessageType.text,
    this.audioUrl,
    this.audioDurationMs,
    this.audioWaveform = const [],
    this.localAudioPath,
    this.replyToMessageId,
    this.replyTo,
    this.totalRecipients = 0,
    this.deliveredCount = 0,
    this.readCount = 0,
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
  final ChatMessageFailureReason? failureReason;
  final ChatMessageType messageType;
  final String? audioUrl;
  final int? audioDurationMs;
  final List<int> audioWaveform;

  /// Transient local recording path used for instant playback / retry before reload.
  final String? localAudioPath;

  final String? replyToMessageId;
  final ChatReplyReference? replyTo;
  final int totalRecipients;
  final int deliveredCount;
  final int readCount;

  bool get isVoice => messageType == ChatMessageType.voice;
  bool get isImage => messageType == ChatMessageType.image;
  bool get isVideo => messageType == ChatMessageType.video;

  bool get isDeleted => switch (messageType) {
    ChatMessageType.voice =>
      (audioUrl == null || audioUrl!.isEmpty) &&
          (localAudioPath == null || localAudioPath!.isEmpty),
    ChatMessageType.image || ChatMessageType.video => false,
    ChatMessageType.text => text.isEmpty,
  };

  DateTime? get editDeadline => sentAt?.add(const Duration(minutes: 1));

  bool canEditAt(DateTime now) =>
      messageType == ChatMessageType.text &&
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
    ChatMessageFailureReason? failureReason,
    bool clearFailureReason = false,
    ChatMessageType? messageType,
    String? audioUrl,
    int? audioDurationMs,
    List<int>? audioWaveform,
    String? localAudioPath,
    bool clearLocalAudioPath = false,
    String? replyToMessageId,
    ChatReplyReference? replyTo,
    int? totalRecipients,
    int? deliveredCount,
    int? readCount,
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
      failureReason: clearFailureReason
          ? null
          : (failureReason ?? this.failureReason),
      messageType: messageType ?? this.messageType,
      audioUrl: audioUrl ?? this.audioUrl,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      audioWaveform: audioWaveform ?? this.audioWaveform,
      localAudioPath: clearLocalAudioPath
          ? null
          : (localAudioPath ?? this.localAudioPath),
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyTo: replyTo ?? this.replyTo,
      totalRecipients: totalRecipients ?? this.totalRecipients,
      deliveredCount: deliveredCount ?? this.deliveredCount,
      readCount: readCount ?? this.readCount,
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
    if (failureReason != null) 'failureReason': failureReason!.name,
    'messageType': messageType.name,
    if (audioUrl != null) 'audioUrl': audioUrl,
    if (audioDurationMs != null) 'audioDurationMs': audioDurationMs,
    if (audioWaveform.isNotEmpty) 'audioWaveform': audioWaveform,
    if (localAudioPath != null) 'localAudioPath': localAudioPath,
    if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
    if (replyTo != null) 'replyTo': replyTo!.toJson(),
    if (totalRecipients > 0) 'totalRecipients': totalRecipients,
    if (deliveredCount > 0) 'deliveredCount': deliveredCount,
    if (readCount > 0) 'readCount': readCount,
  };
}
