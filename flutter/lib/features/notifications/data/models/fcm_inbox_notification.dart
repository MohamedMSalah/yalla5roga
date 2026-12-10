import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';

/// The inbox record available in the FCM envelope before server catch-up.
class FcmInboxNotification {
  const FcmInboxNotification._(this.json, this.cursor);

  final Map<String, dynamic> json;
  final int? cursor;

  static FcmInboxNotification? fromPayload(
    PushNotificationPayload payload,
    String? accountId,
  ) {
    final id = payload.notificationId;
    final createdAt = payload.createdAt;
    if (accountId == null ||
        payload.recipientUserId != accountId ||
        id == null ||
        createdAt == null ||
        payload.isControl) {
      return null;
    }
    final data = payload.data;
    final coarseType = switch (payload.destination) {
      NotificationDestination.chat => 'chat',
      NotificationDestination.invitation => 'invitation',
      NotificationDestination.group ||
      NotificationDestination.groupMembers => 'group',
      NotificationDestination.meetupResults ||
      NotificationDestination.meetupStartingLocation => 'smart_meetup',
      NotificationDestination.placeVoting => 'vote',
      _ when payload.type == 'departure_reminder' => 'departure_reminder',
      _ when payload.outingId != null => 'outing',
      _ => 'system',
    };
    final actionRequired = switch (data['actionRequired']) {
      'true' => true,
      'false' => false,
      _ => const {'group_invite', 'outing_invite'}.contains(payload.type),
    };
    return FcmInboxNotification._({
      'id': id,
      'user_id': accountId,
      'type': data['inboxType'] ?? coarseType,
      'eventType': payload.type,
      'title': payload.title ?? '',
      'body': payload.body ?? '',
      'created_at': data['createdAt'],
      'updated_at': data['updatedAt'] ?? data['createdAt'],
      'created_cursor': data['createdCursor'],
      'is_read': data['isRead'] == 'true',
      'action_required': actionRequired,
      'outing_id': payload.outingId,
      'group_id': payload.groupId,
      'messageId': payload.messageId,
      'invitationId': payload.invitationId,
      'sessionId': data['sessionId'],
      'expiresAt': data['expiresAt'],
      'data': {
        for (final key in const [
          'invitationId',
          'sessionId',
          'requesterId',
          'messageId',
          'inputVersion',
          'calculationAttempt',
          'expiresAt',
          'roundNumber',
          'destination',
        ])
          if (data[key] != null) key: data[key],
      },
    }, int.tryParse(data['revision'] ?? ''));
  }
}
