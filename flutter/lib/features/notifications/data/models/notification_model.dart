import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';

class NotificationModel extends NotificationItem {
  const NotificationModel({
    required super.id,
    required super.body,
    required super.time,
    required super.unread,
    super.image,
    super.outingId,
    super.groupId,
    super.action,
    super.createdAt,
    super.type,
    super.eventType,
    super.messageId,
    super.meetupSessionId,
    super.expiresAt,
    super.title,
    super.updatedAt,
    super.payload,
    this.userId,
    this.revision,
    this.createdCursor,
  });

  final String? userId;
  final int? revision;
  final int? createdCursor;

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    final payload = json['data'] ?? json['payload'];
    final data = payload is Map
        ? Map<String, dynamic>.from(payload)
        : const <String, dynamic>{};
    final fields = {...data, ...json};
    final created = apiString(json['created_at'] ?? json['createdAt']);
    final updated = apiString(json['updated_at'] ?? json['updatedAt']);
    return NotificationModel(
      id:
          apiString(
            json['id'] ?? json['notification_id'] ?? json['notificationId'],
          ) ??
          '',
      userId: apiString(
        json['user_id'] ?? json['userId'] ?? json['recipientUserId'],
      ),
      body: apiString(json['body']) ?? '',
      title: apiString(json['title']),
      time: apiString(json['time']) ?? created ?? '',
      unread: json.containsKey('unread')
          ? apiBool(json['unread'])
          : !apiBool(json['is_read'] ?? json['isRead']) &&
                json['read_at'] == null,
      image: apiString(
        fields['image_url'] ?? fields['image'] ?? fields['imageUrl'],
      ),
      outingId: apiString(
        fields['outing_id'] ?? fields['outingId'] ?? fields['eventId'],
      ),
      groupId: apiString(fields['group_id'] ?? fields['groupId']),
      action: apiBool(fields['action_required'] ?? fields['action']),
      type: apiString(json['inboxType'] ?? json['type']),
      eventType: apiString(fields['eventType'] ?? fields['notificationType']),
      messageId: apiString(fields['messageId'] ?? fields['message_id']),
      meetupSessionId: apiString(
        fields['sessionId'] ??
            fields['session_id'] ??
            fields['meetupSessionId'],
      ),
      expiresAt: apiString(fields['expiresAt'] ?? fields['expires_at']),
      createdAt: created == null ? null : DateTime.tryParse(created),
      updatedAt: updated == null ? null : DateTime.tryParse(updated),
      payload: Map.unmodifiable(data),
      revision: _wireCursor(json['revision']),
      createdCursor: _wireCursor(
        json['created_cursor'] ?? json['createdCursor'],
      ),
    );
  }
}

class NotificationSyncEventModel {
  static NotificationSyncEvent fromJson(Map<String, dynamic> json) {
    final cursor = _wireCursor(json['cursor']);
    final userId = apiString(json['user_id']);
    final id = apiString(json['notification_id']);
    final kind = switch (json['kind']) {
      'new' => NotificationSyncKind.newItem,
      'updated' => NotificationSyncKind.updated,
      'deleted' => NotificationSyncKind.deleted,
      _ => null,
    };
    final raw = json['notification'];
    final item = raw is Map
        ? NotificationModel.fromJson(Map<String, dynamic>.from(raw))
        : null;
    if (cursor == null ||
        cursor == 0 ||
        userId == null ||
        id == null ||
        kind == null ||
        (kind == NotificationSyncKind.deleted
            ? raw != null
            : item == null ||
                  item.id != id ||
                  item.userId != userId ||
                  item.createdAt == null ||
                  item.updatedAt == null)) {
      throw const FormatException('Invalid notification event');
    }
    return NotificationSyncEvent(
      cursor: cursor,
      kind: kind,
      userId: userId,
      notificationId: id,
      notification: item,
      revision: item?.revision,
      createdCursor: item?.createdCursor,
    );
  }
}

class NotificationSyncPageModel {
  static NotificationSyncPage fromJson(Map<String, dynamic> json) {
    final cursor = _wireCursor(json['cursor']);
    final hasMore = json['has_more'];
    final events = json['events'];
    if (cursor == null || hasMore is! bool || events is! List) {
      throw const FormatException('Invalid notification sync page');
    }
    return NotificationSyncPage(
      cursor: cursor,
      hasMore: hasMore,
      events: [
        for (final event in events)
          NotificationSyncEventModel.fromJson(
            Map<String, dynamic>.from(event as Map),
          ),
      ],
    );
  }
}

int? _wireCursor(Object? input) {
  final cursor = int.tryParse('$input');
  return cursor != null && cursor >= 0 ? cursor : null;
}
