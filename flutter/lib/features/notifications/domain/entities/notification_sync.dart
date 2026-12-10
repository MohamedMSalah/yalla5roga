import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';

enum NotificationSyncKind { newItem, updated, deleted }

class NotificationSyncEvent {
  const NotificationSyncEvent({
    required this.cursor,
    required this.kind,
    required this.userId,
    required this.notificationId,
    this.notification,
    this.revision,
    this.createdCursor,
  });

  final int cursor;
  final NotificationSyncKind kind;
  final String userId;
  final String notificationId;
  final NotificationItem? notification;
  final int? revision;
  final int? createdCursor;
}

class NotificationSyncPage {
  const NotificationSyncPage({
    required this.events,
    required this.cursor,
    required this.hasMore,
  });

  final List<NotificationSyncEvent> events;
  final int cursor;
  final bool hasMore;
}

class NotificationStorageChange {
  const NotificationStorageChange({
    required this.userId,
    required this.items,
    required this.deletedIds,
    required this.unreadCount,
    this.preferences,
    this.pendingMutation = false,
    this.pushRevision,
    this.localRevision,
  });

  final String userId;
  final List<NotificationItem> items;
  final List<String> deletedIds;
  final int unreadCount;
  final Map<String, bool>? preferences;
  final bool pendingMutation;
  final int? pushRevision;
  final int? localRevision;
}
