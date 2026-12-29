import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';

bool isLocalPendingMessageId(String id) => id.startsWith('local_');

/// Upserts [message] into [items] by server id and drops matching optimistic
/// `local_*` rows so REST + socket delivery cannot double-render.
List<ChatMessage> upsertOutingChatMessage(
  List<ChatMessage> items,
  ChatMessage message,
) {
  final isServer = !isLocalPendingMessageId(message.id);
  // Deletion is terminal. A delayed send response/socket echo cannot restore it.
  if (isServer &&
      !message.isDeleted &&
      items.any((item) => item.id == message.id && item.isDeleted)) {
    return items;
  }
  if (!isServer &&
      items.any(
        (item) =>
            !isLocalPendingMessageId(item.id) && _sameOptimistic(message, item),
      )) {
    return items;
  }

  String? preservedLocalPath = message.localAudioPath;
  if (isServer && !message.isDeleted && preservedLocalPath == null) {
    for (final item in items) {
      final matches =
          item.id == message.id ||
          (isLocalPendingMessageId(item.id) && _sameOptimistic(item, message));
      if (matches &&
          item.localAudioPath != null &&
          item.localAudioPath!.isNotEmpty) {
        preservedLocalPath = item.localAudioPath;
        break;
      }
    }
  }

  final mergedMessage =
      preservedLocalPath != null && preservedLocalPath != message.localAudioPath
      ? message.copyWith(localAudioPath: preservedLocalPath)
      : message;

  final without = <ChatMessage>[
    for (final item in items)
      if (item.id != mergedMessage.id &&
          !(isServer &&
              isLocalPendingMessageId(item.id) &&
              _sameOptimistic(item, mergedMessage)))
        item,
  ];

  final next = [...without, mergedMessage]
    ..sort((a, b) {
      final aTime = a.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final byTime = aTime.compareTo(bTime);
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id);
    });
  return next;
}

bool _sameOptimistic(ChatMessage local, ChatMessage server) {
  if (local.clientMessageId != null || server.clientMessageId != null) {
    return local.clientMessageId != null &&
        local.clientMessageId == server.clientMessageId;
  }
  if (local.messageType != server.messageType) return false;
  if (local.audioDurationMs != server.audioDurationMs) return false;
  if (local.text != server.text) return false;
  if ((local.senderId ?? '') != (server.senderId ?? '')) return false;
  if (local.outingId != null &&
      server.outingId != null &&
      local.outingId != server.outingId) {
    return false;
  }
  return true;
}
