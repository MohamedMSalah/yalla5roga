import 'package:firebase_messaging/firebase_messaging.dart';

enum NotificationDestination {
  group,
  groupMembers,
  meetupStartingLocation,
  meetupResults,
  outing,
  placeVoting,
  attendance,
  chat,
  inbox,
  invitation,
}

enum NotificationActionType { accept, decline, reply, markRead }

class PushNotificationPayload {
  PushNotificationPayload.fromData(Map<String, dynamic> data)
    : data = {
        for (final entry in data.entries)
          if (entry.value is String) entry.key: entry.value as String,
      },
      type = _type(data),
      outingId =
          _pick(data, 'outingId') ??
          _pick(data, 'outing_id') ??
          _pick(data, 'chatId'),
      groupId = _pick(data, 'groupId') ?? _pick(data, 'group_id'),
      messageId = _pick(data, 'messageId'),
      invitationId = _pick(data, 'invitationId'),
      pushId = _pick(data, 'pushId'),
      eventId = _pick(data, 'eventId'),
      notificationId = _pick(data, 'notificationId'),
      recipientUserId = _pick(data, 'recipientUserId'),
      title = _pick(data, 'title'),
      body = _pick(data, 'body'),
      actionType = _parseActionType(_pick(data, 'actionType')),
      replyText = _pick(data, 'replyText');

  factory PushNotificationPayload.fromRemoteMessage(RemoteMessage message) =>
      PushNotificationPayload.fromData({
        ...message.data,
        'pushId': message.data['pushId'] ?? message.messageId,
        'title': message.notification?.title ?? message.data['title'],
        'body': message.notification?.body ?? message.data['body'],
      });

  factory PushNotificationPayload.fromLocalData(Map<String, dynamic> data) {
    // Older local notifications stored the Firebase transport ID here.
    if (data['pushId'] == null &&
        data['notificationId'] == null &&
        data['messageId'] != null &&
        data['type'] != 'chat_message') {
      return PushNotificationPayload.fromData({
        ...data,
        'pushId': data['messageId'],
        'messageId': null,
      });
    }
    return PushNotificationPayload.fromData(data);
  }

  final String type;
  final Map<String, String> data;
  final String? eventId;
  final String? outingId;
  final String? groupId;
  final String? messageId;
  final String? invitationId;
  final String? pushId;
  final String? notificationId;
  final String? recipientUserId;
  final String? title;
  final String? body;
  final NotificationActionType? actionType;
  final String? replyText;

  String? get deduplicationId => eventId ?? notificationId ?? pushId;
  String? get clientMessageId => data['clientMessageId'];
  DateTime? get createdAt => DateTime.tryParse(data['createdAt'] ?? '');
  bool get isMention => data['mention'] == 'true';
  bool get lockScreenPreview => data['lockScreenPreview'] == 'true';

  bool get isInteractiveAction => actionType != null;

  bool get isControl => const {
    'catalog_update',
    'conversation_read',
    'invitation_resolved',
    'chat_deleted',
    'chat_updated',
  }.contains(type);

  /// Android resource names come from known event types, never from push data.
  String get androidSmallIcon => switch (type) {
    'chat' || 'chat_message' || 'chat_updated' => 'ic_notification_message',
    'invitation' ||
    'group_invite' ||
    'group_invite_cancelled' ||
    'group_invite_expired' ||
    'outing_invite' => 'ic_notification_invitation',
    'membership_activated' ||
    'member_joined' ||
    'outing_invite_accepted' => 'ic_notification_completed',
    'group_invite_declined' ||
    'outing_invite_declined' => 'ic_notification_error',
    'alert' ||
    'outing_cancelled' ||
    'smart_meetup_cancelled' ||
    'meetup_location_requested' => 'ic_notification_alert',
    'voting_deadline_approaching' ||
    'rsvp_deadline_approaching' ||
    'outing_reminder' ||
    'venue_reminder' ||
    'arrival_reminder' ||
    'departure_reminder' => 'ic_notification_reminder',
    'vote' ||
    'place_vote' ||
    'attendance_vote' ||
    'voting_started' ||
    'voting_deadline_updated' ||
    'voting_closed' ||
    'voting_closed_early' ||
    'voting_deadline_reached' ||
    'winner_selected' ||
    'tie_break_selected' => 'ic_notification_voting',
    'outing' ||
    'outing_created' ||
    'outing_updated' ||
    'outing_confirmed' ||
    'rsvp_opened' ||
    'attendance_changed' ||
    'arrival_changed' ||
    'smart_meetup' ||
    'smart_meetup_changed' ||
    'smart_meetup_results' => 'ic_notification_outing',
    _ => 'ic_notification',
  };

  NotificationDestination get destination => switch (type) {
    'smart_meetup_results' => NotificationDestination.meetupResults,
    'meetup_location_requested' =>
      NotificationDestination.meetupStartingLocation,
    'chat' || 'chat_message' => NotificationDestination.chat,
    'voting_started' ||
    'voting_deadline_updated' ||
    'voting_deadline_approaching' ||
    'voting_closed' ||
    'place_vote' ||
    'vote' ||
    'voting_closed_early' ||
    'voting_deadline_reached' ||
    'winner_selected' ||
    'tie_break_selected' => NotificationDestination.placeVoting,
    'rsvp_opened' ||
    'rsvp_deadline_approaching' ||
    'arrival_reminder' ||
    'arrival_changed' ||
    'attendance_vote' ||
    'attendance_changed' => NotificationDestination.attendance,
    'member_joined' ||
    'member_left' ||
    'member_removed' => NotificationDestination.group,
    'group' ||
    'group_invite_declined' ||
    'group_created' ||
    'membership_activated' ||
    'group_updated' => NotificationDestination.group,
    'invitation' when outingId != null => NotificationDestination.invitation,
    'group_invite' ||
    'group_invite_cancelled' ||
    'group_invite_expired' ||
    'invitation' => NotificationDestination.invitation,
    'outing' ||
    'outing_created' ||
    'outing_updated' ||
    'outing_reminder' ||
    'outing_confirmed' ||
    'outing_cancelled' ||
    'outing_invite_accepted' ||
    'outing_invite_declined' ||
    'departure_reminder' ||
    'venue_reminder' => NotificationDestination.outing,
    'outing_invite' => NotificationDestination.invitation,
    _ when outingId != null => NotificationDestination.outing,
    _ when groupId != null => NotificationDestination.group,
    _ => NotificationDestination.inbox,
  };

  bool get hasDisplayContent => title != null || body != null;

  String get channelKey {
    if (type == 'smart_meetup_cancelled') return 'groups';
    if (type.contains('reminder') || type.contains('approaching'))
      return 'reminders';
    return switch (destination) {
      NotificationDestination.chat => isMention ? 'mentions' : 'chat',
      NotificationDestination.invitation => 'invitations',
      NotificationDestination.group ||
      NotificationDestination.groupMembers ||
      NotificationDestination.meetupStartingLocation ||
      NotificationDestination.meetupResults => 'groups',
      NotificationDestination.placeVoting => 'voting',
      _ => 'outings',
    };
  }

  bool get highPriority =>
      const {'mentions', 'invitations', 'reminders'}.contains(channelKey);
  String get iosCategory => type == 'smart_meetup_cancelled'
      ? 'smart_meetup'
      : const {'group_invite_cancelled', 'group_invite_expired'}.contains(type)
      ? 'activity'
      : switch (destination) {
          NotificationDestination.chat => 'outing_chat',
          NotificationDestination.inbox => 'activity',
          NotificationDestination.invitation => 'invitations',
          NotificationDestination.placeVoting => 'voting',
          NotificationDestination.meetupStartingLocation ||
          NotificationDestination.meetupResults => 'smart_meetup',
          _ =>
            channelKey == 'reminders'
                ? 'reminders'
                : channelKey == 'groups'
                ? 'activity'
                : 'outings',
        };

  Map<String, String> toLocalPayloadMap() {
    final map = <String, String>{...data, 'type': type};
    if (outingId != null) map['outingId'] = outingId!;
    if (groupId != null) map['groupId'] = groupId!;
    if (messageId != null) map['messageId'] = messageId!;
    if (invitationId != null) map['invitationId'] = invitationId!;
    if (pushId != null) map['pushId'] = pushId!;
    if (eventId != null) map['eventId'] = eventId!;
    if (notificationId != null) map['notificationId'] = notificationId!;
    if (recipientUserId != null) map['recipientUserId'] = recipientUserId!;
    if (title != null) map['title'] = title!;
    if (body != null) map['body'] = body!;
    return map;
  }

  static String _type(Map<String, dynamic> data) {
    final type = (_pick(data, 'notificationType') ?? _pick(data, 'type'))
        ?.toLowerCase();
    if (type != null && type != 'unknown') return type;
    return _pick(data, 'notification_type')?.toLowerCase() ?? '';
  }

  static String? _pick(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  static NotificationActionType? _parseActionType(String? value) {
    if (value == null) return null;
    return switch (value.toLowerCase()) {
      'accept' => NotificationActionType.accept,
      'decline' => NotificationActionType.decline,
      'reply' => NotificationActionType.reply,
      'mark_read' || 'markread' => NotificationActionType.markRead,
      _ => null,
    };
  }
}
