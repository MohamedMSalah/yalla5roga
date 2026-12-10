import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/notifications/data/models/fcm_inbox_notification.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';

void main() {
  const alert = <String, String>{
    'recipientUserId': 'owner',
    'notificationId': 'inbox-id',
    'eventId': 'delivery-id',
    'type': 'outing_invite',
    'inboxType': 'invitation',
    'groupId': 'group-id',
    'outingId': 'outing-id',
    'invitationId': 'invitation-id',
    'createdAt': '2026-12-10T11:00:00.000Z',
    'updatedAt': '2026-12-10T11:03:00.000Z',
    'createdCursor': '20',
    'revision': '22',
    'isRead': 'false',
    'actionRequired': 'false',
    'title': 'Yalla 5roga',
    'body': 'عندك إشعار جديد',
    'redacted': 'true',
  };

  test('uses inbox identity, revision, read state, and navigation fields', () {
    final record = FcmInboxNotification.fromPayload(
      PushNotificationPayload.fromData(alert),
      'owner',
    );
    expect(record, isNotNull);
    expect(record!.cursor, 22);
    expect(record.json, containsPair('id', 'inbox-id'));
    expect(record.json, containsPair('user_id', 'owner'));
    expect(record.json, containsPair('type', 'invitation'));
    expect(record.json, containsPair('eventType', 'outing_invite'));
    expect(record.json, containsPair('created_cursor', '20'));
    expect(record.json, containsPair('is_read', false));
    expect(record.json, containsPair('action_required', false));
    expect(record.json, containsPair('updated_at', alert['updatedAt']));
    expect(record.json, containsPair('body', alert['body']));
    expect(record.json, containsPair('outing_id', 'outing-id'));
    expect(record.json, containsPair('invitationId', 'invitation-id'));
  });

  test('ignores unsigned-in and other account notification payloads', () {
    final payload = PushNotificationPayload.fromData(alert);
    expect(FcmInboxNotification.fromPayload(payload, null), isNull);
    expect(FcmInboxNotification.fromPayload(payload, 'other'), isNull);
  });

  test('a silent control can carry an inbox ID without creating an item', () {
    for (final type in [
      'catalog_update',
      'conversation_read',
      'chat_deleted',
      'chat_updated',
      'invitation_resolved',
    ]) {
      expect(
        FcmInboxNotification.fromPayload(
          PushNotificationPayload.fromData({...alert, 'type': type}),
          'owner',
        ),
        isNull,
        reason: type,
      );
    }
  });

  test(
    'legacy alerts persist without revision and never use a delivery ID',
    () {
      final legacy = Map<String, String>.of(alert)
        ..remove('revision')
        ..remove('inboxType')
        ..remove('updatedAt');
      final payload = PushNotificationPayload.fromData(legacy);
      final record = FcmInboxNotification.fromPayload(payload, 'owner');
      expect(record?.cursor, isNull);
      expect(record?.json['type'], 'invitation');
      expect(record?.json['updated_at'], alert['createdAt']);
      legacy.remove('notificationId');
      expect(
        FcmInboxNotification.fromPayload(
          PushNotificationPayload.fromData(legacy),
          'owner',
        ),
        isNull,
      );
    },
  );
}
