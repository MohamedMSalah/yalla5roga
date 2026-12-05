import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';

void main() {
  const icons = {
    'system': 'ic_notification',
    'unknown_event': 'ic_notification',
    'chat': 'ic_notification_message',
    'chat_message': 'ic_notification_message',
    'chat_updated': 'ic_notification_message',
    'group_created': 'ic_notification',
    'group_updated': 'ic_notification',
    'member_left': 'ic_notification',
    'group_invite': 'ic_notification_invitation',
    'outing_invite': 'ic_notification_invitation',
    'invitation': 'ic_notification_invitation',
    'membership_activated': 'ic_notification_completed',
    'member_joined': 'ic_notification_completed',
    'outing_invite_accepted': 'ic_notification_completed',
    'outing_invite_declined': 'ic_notification_error',
    'group_invite_declined': 'ic_notification_error',
    'outing_created': 'ic_notification_outing',
    'outing_updated': 'ic_notification_outing',
    'outing_confirmed': 'ic_notification_outing',
    'outing_cancelled': 'ic_notification_alert',
    'voting_started': 'ic_notification_voting',
    'voting_closed': 'ic_notification_voting',
    'voting_closed_early': 'ic_notification_voting',
    'voting_deadline_reached': 'ic_notification_voting',
    'winner_selected': 'ic_notification_voting',
    'tie_break_selected': 'ic_notification_voting',
    'vote': 'ic_notification_voting',
    'voting_deadline_approaching': 'ic_notification_reminder',
    'outing_reminder': 'ic_notification_reminder',
    'venue_reminder': 'ic_notification_reminder',
    'arrival_reminder': 'ic_notification_reminder',
    'departure_reminder': 'ic_notification_reminder',
    'rsvp_opened': 'ic_notification_outing',
    'attendance_changed': 'ic_notification_outing',
    'arrival_changed': 'ic_notification_outing',
    'smart_meetup_changed': 'ic_notification_outing',
    'smart_meetup_results': 'ic_notification_outing',
    'meetup_location_requested': 'ic_notification_alert',
  };
  for (final entry in icons.entries) {
    test('${entry.key} selects ${entry.value}', () {
      final payload = PushNotificationPayload.fromData({
        'notificationType': entry.key,
        'type': 'system',
        'icon': 'untrusted_resource',
      });
      expect(payload.androidSmallIcon, entry.value);
    });
  }

  const destinations = {
    'group_created': NotificationDestination.group,
    'group_updated': NotificationDestination.group,
    'outing_created': NotificationDestination.outing,
    'outing_updated': NotificationDestination.outing,
    'chat_message': NotificationDestination.chat,
    'place_vote': NotificationDestination.placeVoting,
    'attendance_vote': NotificationDestination.attendance,
    'attendance_changed': NotificationDestination.attendance,
    'member_joined': NotificationDestination.group,
    'member_left': NotificationDestination.group,
    'outing_reminder': NotificationDestination.outing,
    'outing_invite': NotificationDestination.invitation,
    'outing_invite_accepted': NotificationDestination.outing,
    'outing_invite_declined': NotificationDestination.outing,
    'group_invite_declined': NotificationDestination.group,
    'smart_meetup_results': NotificationDestination.meetupResults,
    'departure_reminder': NotificationDestination.outing,
    'group_invite': NotificationDestination.invitation,
    'winner_selected': NotificationDestination.placeVoting,
  };
  for (final entry in destinations.entries) {
    test('${entry.key} retains its destination in Firebase and local taps', () {
      final remote = PushNotificationPayload.fromRemoteMessage(
        RemoteMessage(
          messageId: 'fcm-transport-id',
          data: {
            'type': entry.key,
            'pushId': 'outbox-id',
            'notificationId': 'inbox-id',
            'recipientUserId': 'recipient',
            'groupId': 'group-id',
            'outingId': 'outing-id',
            if (entry.key == 'chat_message') 'messageId': 'chat-message-id',
          },
        ),
      );
      final local = PushNotificationPayload.fromLocalData(
        remote.toLocalPayloadMap(),
      );
      expect(remote.destination, entry.value);
      expect(local.destination, entry.value);
      expect(local.groupId, 'group-id');
      expect(local.outingId, 'outing-id');
      expect(local.recipientUserId, 'recipient');
      expect(local.deduplicationId, 'inbox-id');
      expect(local.pushId, 'outbox-id');
      expect(
        local.messageId,
        entry.key == 'chat_message' ? 'chat-message-id' : null,
      );
    });
  }

  test(
    'an explicit event ID takes precedence over inbox and transport IDs',
    () {
      final payload = PushNotificationPayload.fromLocalData({
        'eventId': 'event-id',
        'notificationId': 'inbox-id',
        'pushId': 'transport-id',
      });
      expect(payload.deduplicationId, 'event-id');
    },
  );

  test('legacy push uses snake case and separates transport from chat ID', () {
    final payload = PushNotificationPayload.fromRemoteMessage(
      const RemoteMessage(
        messageId: 'transport-id',
        data: {'notification_type': 'chat', 'outing_id': 'legacy-outing'},
      ),
    );
    expect(payload.destination, NotificationDestination.chat);
    expect(payload.outingId, 'legacy-outing');
    expect(payload.messageId, isNull);
    expect(payload.deduplicationId, 'transport-id');
  });

  test('legacy local tap reads the category and recovers the transport ID', () {
    final payload = PushNotificationPayload.fromLocalData({
      'type': 'unknown',
      'notification_type': 'chat',
      'outing_id': 'legacy-outing',
      'messageId': 'old-transport-id',
    });
    expect(payload.destination, NotificationDestination.chat);
    expect(payload.outingId, 'legacy-outing');
    expect(payload.messageId, isNull);
    expect(payload.deduplicationId, 'old-transport-id');
  });

  test('a deleted outing target does not fall back to its group', () {
    final payload = PushNotificationPayload.fromData({
      'type': 'outing_updated',
      'groupId': 'group-id',
    });
    expect(payload.destination, NotificationDestination.outing);
    expect(payload.outingId, isNull);
  });
}
