import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';

bool isLocalPendingMessageId(String id) => id.startsWith('local_');

/// Upserts [message] into [items] by server id and drops matching optimistic
/// `local_*` rows so REST + socket delivery cannot double-render.
/// Prevents delivery status regressions (`sent < delivered < read`) and
/// preserves reply metadata and local audio paths across partial updates.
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

  ChatMessage? existingMatch;
  String? preservedLocalPath = message.localAudioPath;
  for (final item in items) {
    final matches =
        item.id == message.id ||
        (isServer &&
            isLocalPendingMessageId(item.id) &&
            _sameOptimistic(item, message));
    if (!matches) continue;
    if (item.id == message.id) existingMatch = item;
    if (isServer &&
        !message.isDeleted &&
        preservedLocalPath == null &&
        item.localAudioPath != null &&
        item.localAudioPath!.isNotEmpty) {
      preservedLocalPath = item.localAudioPath;
    }
  }

  var mergedMessage = message;
  if (preservedLocalPath != null &&
      preservedLocalPath != mergedMessage.localAudioPath) {
    mergedMessage = mergedMessage.copyWith(localAudioPath: preservedLocalPath);
  }
  if (isServer &&
      existingMatch != null &&
      !isLocalPendingMessageId(existingMatch.id)) {
    final higherStatus =
        existingMatch.deliveryStatus.rank > mergedMessage.deliveryStatus.rank
        ? existingMatch.deliveryStatus
        : mergedMessage.deliveryStatus;
    final total = mergedMessage.totalRecipients > existingMatch.totalRecipients
        ? mergedMessage.totalRecipients
        : existingMatch.totalRecipients;
    final delivered =
        mergedMessage.deliveredCount > existingMatch.deliveredCount
        ? mergedMessage.deliveredCount
        : existingMatch.deliveredCount;
    final read = mergedMessage.readCount > existingMatch.readCount
        ? mergedMessage.readCount
        : existingMatch.readCount;
    final replyToId =
        mergedMessage.replyToMessageId ?? existingMatch.replyToMessageId;
    final replyTo = mergedMessage.isDeleted
        ? null
        : (mergedMessage.replyTo ?? existingMatch.replyTo);
    mergedMessage = mergedMessage.copyWith(
      deliveryStatus: higherStatus,
      totalRecipients: total,
      deliveredCount: delivered,
      readCount: read,
      replyToMessageId: replyToId,
      replyTo: replyTo,
    );
  }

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
