import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale, WidgetsBinding;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/cache/private_notification_store.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';

import 'notification_background_runtime.dart';

typedef LocalNotificationTapCallback = void Function(
  PushNotificationPayload payload,
);

abstract class NotificationActionIds {
  static const accept = 'accept_action', decline = 'decline_action';
  static const reply = 'reply_action',
      markRead = 'mark_read_action',
      retry = 'retry_action';
}

/// Renders foreground FCM and legacy or control data messages.
class LocalNotificationsService {
  LocalNotificationsService({
    this.client,
    this.currentUserId,
    this.language,
    PrivateNotificationStore? store,
  }) : _store = store ?? PrivateNotificationStore();
  final ApiClient? client;
  final String? Function()? currentUserId;
  final String Function()? language;
  final _plugin = FlutterLocalNotificationsPlugin();
  final PrivateNotificationStore _store;
  final _presenting = <(String, String)>{};
  final _pendingRemovals = <String, Set<String>>{};
  var _initialized = false;
  SharedPreferences? _preferences;
  L10n get _l10n => L10n(
    Locale(
      language?.call() ??
          _preferences?.getString(AppConstants.localeKey) ??
          (WidgetsBinding.instance.platformDispatcher.locale.languageCode ==
                  'ar'
              ? 'ar'
              : 'en'),
    ),
  );
  static const chatCategory = 'outing_chat';
  static const invitationCategory = 'invitations';
  static const _nativeActions = MethodChannel(
    'yalla5roga/chat_notification_actions',
  );
  static const channelVersion = 2;
  static String channelIdFor(String key, {int version = channelVersion}) =>
      'yalla_${key}_v$version';
  static const _channels = <String, String>{
    'chat': 'Chat messages',
    'mentions': 'Direct mentions',
    'invitations': 'Invitations',
    'groups': 'Group activity',
    'outings': 'Outings',
    'voting': 'Voting',
    'reminders': 'Reminders',
  };
  String _channelLabel(String key) {
    if (_l10n.locale.languageCode != 'ar') return _channels[key]!;
    return const {
      'chat': 'رسائل المحادثة',
      'mentions': 'الإشارات إليك',
      'invitations': 'الدعوات',
      'groups': 'نشاط المجموعات',
      'outings': 'الخروجات',
      'voting': 'التصويت',
      'reminders': 'التذكيرات',
    }[key]!;
  }

  LocalNotificationTapCallback? onNotificationTap;
  Future<void> Function(PushNotificationPayload)? onAction;
  bool get isInitialized => _initialized;
  static String _prefix(String uid) =>
      'system_display.${base64Url.encode(utf8.encode(uid))}.';
  static String _pushEnabledKey(String uid) =>
      'system_push_enabled.${base64Url.encode(utf8.encode(uid))}';
  static String _remotePrefix(String uid) =>
      'push.${sha256.convert(utf8.encode(uid)).toString().substring(0, 16)}.';
  static int systemId(PushNotificationPayload p) =>
      int.parse(
        sha256
            .convert(
              utf8.encode(
                '${p.recipientUserId}|${p.notificationId ?? p.deduplicationId}',
              ),
            )
            .toString()
            .substring(0, 8),
        radix: 16,
      ) &
      0x7fffffff;

  Future<void> initialize({LocalNotificationTapCallback? onTap}) async {
    if (onTap != null) onNotificationTap = onTap;
    if (_initialized) return;
    _preferences = await SharedPreferences.getInstance();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      _nativeActions.setMethodCallHandler((call) async {
        if (call.method == 'chatAction' && call.arguments is Map) {
          final payload = PushNotificationPayload.fromData(
            Map<String, dynamic>.from(call.arguments as Map),
          );
          await _respond(payload);
        }
      });
    }
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        DarwinNotificationCategory(
          invitationCategory,
          actions: [
            DarwinNotificationAction.plain(
              NotificationActionIds.accept,
              _l10n.accept,
              options: {
                DarwinNotificationActionOption.foreground,
                DarwinNotificationActionOption.authenticationRequired,
              },
            ),
            DarwinNotificationAction.plain(
              NotificationActionIds.decline,
              _l10n.decline,
              options: {
                DarwinNotificationActionOption.foreground,
                DarwinNotificationActionOption.authenticationRequired,
              },
            ),
          ],
        ),
        for (final category in [
          'outings',
          'voting',
          'reminders',
          'smart_meetup',
          'activity',
        ])
          DarwinNotificationCategory(category),
        DarwinNotificationCategory(
          chatCategory,
          actions: [
            DarwinNotificationAction.text(
              NotificationActionIds.reply,
              _l10n.reply,
              buttonTitle: _l10n.sendMessage,
              placeholder: _l10n.writeMessage,
              options: {
                DarwinNotificationActionOption.foreground,
                DarwinNotificationActionOption.authenticationRequired,
              },
            ),
            DarwinNotificationAction.plain(
              NotificationActionIds.markRead,
              _l10n.markAsRead,
              options: {
                DarwinNotificationActionOption.foreground,
                DarwinNotificationActionOption.authenticationRequired,
              },
            ),
          ],
        ),
      ],
    );
    final ok = await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_notification'),
        iOS: darwin,
      ),
      onDidReceiveNotificationResponse: (response) {
        final p = decodeResponse(response);
        if (p != null) unawaited(_respond(p));
      },
      onDidReceiveBackgroundNotificationResponse:
          notificationActionBackgroundHandler,
    );
    if (ok == false) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final entry in _channels.entries) {
      await android?.createNotificationChannel(
        AndroidNotificationChannel(
          channelIdFor(entry.key),
          _channelLabel(entry.key),
          description: _channelLabel(entry.key),
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );
    }
    _initialized = true;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _nativeActions.invokeMethod<void>('actionsReady');
    }
    final uid = currentUserId?.call();
    final pending = _pendingRemovals.remove(uid);
    if (uid != null && pending != null) {
      for (final id in pending) {
        await removeInboxNotification(uid, id);
      }
    }
  }

  /// Ensures legacy v1 channels exist when an older backend rejects v3 tokens.
  Future<void> ensureLegacyChannels() async {
    if (!_initialized) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final entry in _channels.entries) {
      await android?.createNotificationChannel(
        AndroidNotificationChannel(
          channelIdFor(entry.key, version: 1),
          _channelLabel(entry.key),
          description: _channelLabel(entry.key),
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );
    }
  }

  /// Removes superseded v1 channels after the backend confirms v2 channel routing.
  Future<void> deleteLegacyChannels() async {
    if (!_initialized) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final key in _channels.keys) {
      await android?.deleteNotificationChannel(
        channelId: channelIdFor(key, version: 1),
      );
    }
  }

  Future<void> _respond(PushNotificationPayload payload) async {
    if (payload.isInteractiveAction && onAction != null) {
      await onAction!(payload);
    } else {
      onNotificationTap?.call(payload);
    }
  }

  List<AndroidNotificationAction> _actions(PushNotificationPayload p) {
    if (p.data['actionRetry'] == 'true')
      return [
        AndroidNotificationAction(
          NotificationActionIds.retry,
          _l10n.retry,
          cancelNotification: false,
        ),
      ];
    if ((p.type == 'group_invite' && p.invitationId != null) ||
        (p.type == 'outing_invite' && p.outingId != null))
      return [
        AndroidNotificationAction(
          NotificationActionIds.accept,
          _l10n.accept,
          cancelNotification: false,
        ),
        AndroidNotificationAction(
          NotificationActionIds.decline,
          _l10n.decline,
          cancelNotification: false,
        ),
      ];
    if (p.destination == NotificationDestination.chat && p.outingId != null)
      return [
        if (p.data['chatOpen'] != 'false')
          AndroidNotificationAction(
            NotificationActionIds.reply,
            _l10n.reply,
            cancelNotification: false,
            semanticAction: SemanticAction.reply,
            inputs: [AndroidNotificationActionInput(label: _l10n.writeMessage)],
          ),
        AndroidNotificationAction(
          NotificationActionIds.markRead,
          _l10n.markAsRead,
          cancelNotification: false,
          semanticAction: SemanticAction.markAsRead,
        ),
      ];
    return [];
  }

  Future<void> showFromPayload(PushNotificationPayload incoming) async {
    if (!_initialized) return;
    final uid = currentUserId?.call();
    if (uid == null || incoming.recipientUserId != uid) return;
    final count = int.tryParse(incoming.data['unreadCount'] ?? '');
    if (count != null) await _store.setInt('${_prefix(uid)}unread', count);
    final control = incoming.type;
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        const {
          'conversation_read',
          'invitation_resolved',
          'chat_deleted',
        }.contains(control)) {
      await _nativeActions.invokeMethod<void>(
        'clearRemoteNotifications',
        incoming.toLocalPayloadMap(),
      );
    }
    if (control == 'meetup_location_requested' ||
        control == 'smart_meetup_results') {
      final expiresAt = DateTime.tryParse(incoming.data['expiresAt'] ?? '');
      if (expiresAt != null && !expiresAt.isAfter(DateTime.now())) return;
    }
    if (control == 'conversation_read') {
      if (incoming.notificationId != null) {
        await _cancel(incoming);
        await _cancelWhere(
          uid,
          (p) => p.notificationId == incoming.notificationId,
        );
        return;
      }
      if (incoming.data['readAll'] == 'true') {
        final through = incoming.data['readThroughCursor'];
        if (through != null) {
          final cursor = int.tryParse(through);
          if (cursor == null || cursor <= 0) return;
          await _cancelWhere(uid, (p) {
            final created = int.tryParse(p.data['createdCursor'] ?? '');
            return created != null && created > 0 && created <= cursor;
          });
          return;
        }
        final cutoff = incoming.createdAt ?? DateTime.now();
        await _cancelWhere(uid, (p) => p.createdAt?.isAfter(cutoff) != true);
        return;
      }
      if (incoming.outingId == null) return;
      await _cancelWhere(
        uid,
        (p) =>
            p.outingId == incoming.outingId &&
            p.destination == NotificationDestination.chat &&
            (p.createdAt?.isAfter(
                  DateTime.tryParse(incoming.data['readAt'] ?? '') ??
                      DateTime.now(),
                ) !=
                true),
      );
      return;
    }
    if (control == 'invitation_resolved') {
      if (incoming.notificationId != null) await _cancel(incoming);
      if (incoming.invitationId != null)
        await _cancelWhere(uid, (p) => p.invitationId == incoming.invitationId);
      else if (incoming.outingId != null)
        await _cancelWhere(
          uid,
          (p) =>
              p.outingId == incoming.outingId &&
              p.destination == NotificationDestination.invitation,
        );
      return;
    }
    if (control == 'chat_deleted') {
      await _cancelWhere(uid, (p) => p.messageId == incoming.messageId);
      return;
    }
    final update = control == 'chat_updated';
    final notificationId = incoming.notificationId;
    if (notificationId == null) return;
    final key = (uid, notificationId);
    if (!update && !_presenting.add(key)) return;
    try {
      await _presentInboxAlert(incoming, uid, notificationId, update: update);
    } finally {
      if (!update) _presenting.remove(key);
    }
  }

  Future<void> _presentInboxAlert(
    PushNotificationPayload incoming,
    String uid,
    String notificationId, {
    required bool update,
  }) async {
    // An open chat or meetup still receives its eligible system alerts.
    if (await _store.getBool(_pushEnabledKey(uid)) == false) {
      await _cancel(incoming);
      return;
    }
    var payload = incoming;
    if (!update && await _hasRemoteAlert(uid, notificationId)) return;
    final savedKey = '${_prefix(uid)}$notificationId';
    if (update && await _store.getString(savedKey) == null) return;
    if (update &&
        !(await _plugin.getActiveNotifications()).any(
          (n) => n.id == systemId(incoming),
        )) {
      await _cancel(incoming);
      return;
    }
    final seenKey = '${_prefix(uid)}seen.$notificationId';
    if (!update && await _store.getBool(seenKey) == true) return;
    // A queued payload can be stale after an edit, deletion or membership removal.
    // Prefer authoritative content. Offline display contains no private message text.
    try {
      final response = await client?.get<Map<String, dynamic>>(
        '/api/notifications/$notificationId/system-payload',
        options: Options(extra: {expectedUserIdKey: uid}),
      );
      if (currentUserId?.call() != uid) return;
      final result = apiPayload(response?.data);
      if (result['available'] != true || result['payload'] is! Map) {
        await _cancel(payload);
        return;
      }
      final verified = Map<String, dynamic>.from(result['payload'] as Map);
      final type = update ? 'chat_message' : verified['type'] ?? incoming.type;
      payload = PushNotificationPayload.fromData({
        ...verified,
        'eventId': incoming.eventId ?? incoming.pushId ?? '',
        if (incoming.data['createdCursor'] != null)
          'createdCursor': incoming.data['createdCursor']!,
        'type': type,
        'notificationType': type,
      });
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (update || status == 401 || status == 403 || status == 404) {
        await _cancel(payload);
        return;
      }
      payload = PushNotificationPayload.fromData({
        ...incoming.toLocalPayloadMap(),
        'title': AppConstants.appName,
        'body': _l10n.notifications,
        'redacted': 'true',
        'lockScreenPreview': 'false',
      });
    }
    if (currentUserId?.call() != uid) return;
    await _render(payload, silent: update);
    await _store.setBool(seenKey, true);
    // Bounded persisted deduplication; display records are pruned on resume.
    final seen = (await _store.getKeys())
        .where((k) => k.startsWith('${_prefix(uid)}seen.'))
        .toList();
    for (final key in seen.take((seen.length - 300).clamp(0, seen.length))) {
      await _store.remove(key);
    }
  }

  Future<bool> _hasRemoteAlert(String uid, String id) async {
    if (kIsWeb) return false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final tag = '${_remotePrefix(uid)}$id';
      return (await _plugin.getActiveNotifications()).any((n) => n.tag == tag);
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _nativeActions.invokeMethod<bool>('hasRemoteNotification', {
            'recipientUserId': uid,
            'notificationId': id,
          }) ??
          false;
    }
    return false;
  }

  String _category(PushNotificationPayload p) => p.channelKey;

  String? _notificationGroup(PushNotificationPayload p) {
    final uid = p.recipientUserId;
    if (uid == null) return null;
    if (p.destination == NotificationDestination.chat) {
      return p.outingId == null ? null : 'chat.$uid.${p.outingId}';
    }
    final resource =
        p.invitationId ?? p.data['sessionId'] ?? p.outingId ?? p.groupId;
    return resource == null ? null : '${_category(p)}.$uid.$resource';
  }

  ({String title, String body}) _displayCopy(PushNotificationPayload p) {
    final title = p.title ?? AppConstants.appName;
    final body = p.body ?? '';
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _l10n.locale.languageCode != 'ar' ||
        p.data['redacted'] == 'true' ||
        p.data['actionFailure'] == 'true' ||
        p.data['localized'] == 'true') {
      return (title: title, body: body);
    }

    final localizedTitle = switch (p.type) {
      'group_invite' => 'دعوة للانضمام إلى مجموعة',
      'departure_reminder' => 'حان وقت الاستعداد',
      'smart_meetup_results' ||
      'meetup_location_requested' => _l10n.smartMeetup,
      _ => title,
    };
    final localizedBody = switch (p.type) {
      'group_invite' => switch ((p.data['inviterName'], p.data['groupName'])) {
        (final String inviter, final String group) =>
          'دعاك $inviter للانضمام إلى $group.',
        _ => 'لديك دعوة جديدة للانضمام إلى مجموعة.',
      },
      'outing_invite' => 'لديك دعوة جديدة لهذه الخروجة.',
      'group_invite_declined' ||
      'outing_invite_declined' => 'رفض أحد الأشخاص الدعوة.',
      'outing_invite_accepted' => 'قبل أحد الأشخاص الدعوة.',
      'membership_activated' => 'انضممت إلى المجموعة.',
      'member_joined' => 'انضم عضو جديد إلى المجموعة.',
      'member_left' => 'غادر عضو المجموعة.',
      'group_created' => 'تم إنشاء المجموعة.',
      'group_updated' => 'تم تحديث المجموعة.',
      'outing_created' => 'تم إنشاء خروجة جديدة.',
      'outing_updated' => 'تم تحديث تفاصيل الخروجة.',
      'outing_confirmed' => 'تم تأكيد الخروجة.',
      'outing_cancelled' => 'تم إلغاء الخروجة.',
      'voting_started' => 'بدأ التصويت لاختيار مكان الخروجة.',
      'voting_deadline_approaching' => 'ينتهي التصويت خلال ساعة.',
      'voting_closed' || 'voting_closed_early' || 'voting_deadline_reached' =>
        'انتهى التصويت. افتح الخروجة للاطلاع على النتائج.',
      'winner_selected' || 'tie_break_selected' => 'نتيجة التصويت جاهزة.',
      'rsvp_opened' => 'أكّد حضورك لهذه الخروجة.',
      'attendance_changed' => 'تم تحديث تأكيدات الحضور.',
      'arrival_changed' => 'تم تحديث تسجيل الوصول.',
      'arrival_reminder' => 'بدأت الخروجة. سجّل وصولك عند الوصول.',
      'outing_reminder' => 'تبدأ الخروجة خلال ساعة.',
      'venue_reminder' => switch (p.data['venueName']) {
        final String venue => 'مكان اللقاء هو $venue.',
        null => 'افتح الخروجة لمعرفة مكان اللقاء.',
      },
      'departure_reminder' => 'افتح الخروجة لمعرفة الوقت المقدّر للمغادرة.',
      'smart_meetup_results' => 'نتائج سمارت ميت أب الجديدة جاهزة.',
      'meetup_location_requested' =>
        'شارك نقطة البداية للمساعدة في تحديد مكان اللقاء.',
      _ => body,
    };
    return (
      title: p.data['titleAr'] ?? localizedTitle,
      body: p.data['bodyAr'] ?? localizedBody,
    );
  }

  Future<void> _render(PushNotificationPayload p, {bool silent = false}) async {
    final uid = p.recipientUserId;
    if (uid == null || currentUserId?.call() != uid) return;
    if (await _store.getBool(_pushEnabledKey(uid)) == false) return;
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.areNotificationsEnabled() ==
            false)
      return;
    final category = _category(p),
        chat = p.destination == NotificationDestination.chat;
    final (:title, :body) = _displayCopy(p);
    final hideIosPreview =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        !p.lockScreenPreview;
    final when =
        DateTime.tryParse(p.data['messageSentAt'] ?? '') ??
        p.createdAt ??
        DateTime.now();
    final redacted = p.data['redacted'] == 'true';
    final unread =
        int.tryParse(p.data['unreadCount'] ?? '') ??
        await _store.getInt('${_prefix(uid)}unread') ??
        1;
    await _plugin.show(
      id: systemId(p),
      title: hideIosPreview ? AppConstants.appName : title,
      body: hideIosPreview ? _l10n.notifications : body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelIdFor(category),
          _channelLabel(category),
          icon: p.data['actionFailure'] == 'true'
              ? 'ic_notification_error'
              : p.androidSmallIcon,
          color: AppColors.brand600,
          importance: Importance.high,
          priority: Priority.high,
          groupKey: _notificationGroup(p),
          groupAlertBehavior: GroupAlertBehavior.children,
          category: chat ? AndroidNotificationCategory.message : null,
          styleInformation: chat && !redacted
              ? MessagingStyleInformation(
                  Person(name: _l10n.you),
                  conversationTitle: p.data['conversationTitle'] ?? title,
                  groupConversation: true,
                  messages: [
                    Message(
                      body,
                      when,
                      Person(
                        name: p.data['senderName'] ?? title,
                        key: p.data['senderId'],
                      ),
                    ),
                  ],
                )
              : BigTextStyleInformation(body),
          when: when.millisecondsSinceEpoch,
          number: unread,
          onlyAlertOnce: true,
          silent: silent,
          visibility: p.lockScreenPreview
              ? NotificationVisibility.public
              : NotificationVisibility.secret,
          actions: redacted ? [] : _actions(p),
        ),
        iOS: DarwinNotificationDetails(
          categoryIdentifier: p.iosCategory,
          threadIdentifier: _notificationGroup(p),
          badgeNumber: unread,
          presentAlert: !silent,
          presentBanner: !silent,
          presentList: true,
          presentBadge: true,
          presentSound: !silent,
        ),
      ),
      payload: jsonEncode(p.toLocalPayloadMap()),
    );
    await _store.setString(
      '${_prefix(uid)}${p.notificationId}',
      jsonEncode(p.toLocalPayloadMap()),
    );
    await _updateGroupSummary(p);
    // Recheck after asynchronous native display so an account switch cannot leak it.
    if (currentUserId?.call() != uid ||
        await _store.getBool(_pushEnabledKey(uid)) == false) {
      await _cancel(p);
    }
  }

  Future<void> _cancel(PushNotificationPayload p) async {
    await _plugin.cancel(id: systemId(p));
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        p.recipientUserId != null &&
        p.notificationId != null) {
      await _plugin.cancel(
        id: 0,
        tag: '${_remotePrefix(p.recipientUserId!)}${p.notificationId}',
      );
    }
    if (p.recipientUserId != null && p.notificationId != null)
      await _store.remove('${_prefix(p.recipientUserId!)}${p.notificationId}');
    await _updateGroupSummary(p);
  }

  Future<void> _updateGroupSummary(PushNotificationPayload p) async {
    final group = _notificationGroup(p);
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        group == null) {
      return;
    }
    final uid = p.recipientUserId!;
    final chat = p.destination == NotificationDestination.chat;
    final summaryId = systemId(
      PushNotificationPayload.fromData({
        'recipientUserId': uid,
        'notificationId': chat ? 'summary:${p.outingId}' : 'summary:$group',
      }),
    );
    final tag = 'summary.$uid';
    final active = (await _plugin.getActiveNotifications())
        .map((n) => n.id)
        .toSet();
    final children = <PushNotificationPayload>[];
    for (final key in await _store.getKeys()) {
      if (!key.startsWith(_prefix(uid)) ||
          key.contains('.seen.') ||
          key.endsWith('.unread'))
        continue;
      final raw = await _store.getString(key);
      if (raw == null) continue;
      final item = PushNotificationPayload.fromData(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      if (_notificationGroup(item) == group &&
          active.contains(systemId(item))) {
        children.add(item);
      }
    }
    if (children.length < 2 || currentUserId?.call() != uid) {
      await _plugin.cancel(id: summaryId, tag: tag);
      return;
    }
    children.sort(
      (a, b) => (b.createdAt ?? DateTime(1970)).compareTo(
        a.createdAt ?? DateTime(1970),
      ),
    );
    final latest = children.first;
    final category = chat ? 'chat' : _category(latest);
    await _plugin.show(
      id: summaryId,
      title: latest.data['conversationTitle'] ?? _displayCopy(latest).title,
      body: _l10n.notifications,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelIdFor(category),
          _channelLabel(category),
          tag: tag,
          icon: latest.androidSmallIcon,
          groupKey: group,
          setAsGroupSummary: true,
          groupAlertBehavior: GroupAlertBehavior.children,
          silent: true,
          onlyAlertOnce: true,
          number: children.length,
          visibility: children.every((c) => c.lockScreenPreview)
              ? NotificationVisibility.public
              : NotificationVisibility.secret,
          styleInformation: InboxStyleInformation(
            children
                .take(5)
                .map(
                  (c) =>
                      '${c.data['senderName'] ?? _displayCopy(c).title}: ${_displayCopy(c).body}',
                )
                .toList(),
          ),
        ),
      ),
      payload: jsonEncode({
        ...latest.toLocalPayloadMap(),
        'actionType': 'open',
      }),
    );
    if (currentUserId?.call() != uid)
      await _plugin.cancel(id: summaryId, tag: tag);
  }

  Future<void> _cancelWhere(
    String uid,
    bool Function(PushNotificationPayload) predicate,
  ) async {
    for (final key in await _store.getKeys()) {
      if (!key.startsWith(_prefix(uid)) ||
          key.contains('.seen.') ||
          key.endsWith('.unread'))
        continue;
      final raw = await _store.getString(key);
      if (raw == null) continue;
      final p = PushNotificationPayload.fromData(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      if (predicate(p)) await _cancel(p);
    }
  }

  Future<void> completeAction(PushNotificationPayload p) async {
    if (p.recipientUserId != currentUserId?.call()) return;
    if (p.actionType == NotificationActionType.markRead) {
      final cutoff =
          DateTime.tryParse(
            p.data['readAt'] ?? p.data['actionStartedAt'] ?? '',
          ) ??
          p.createdAt ??
          DateTime.now();
      await _cancelWhere(
        p.recipientUserId!,
        (other) =>
            other.outingId == p.outingId &&
            other.destination == NotificationDestination.chat &&
            other.createdAt?.isAfter(cutoff) != true,
      );
    } else {
      await _cancel(p);
    }
  }

  Future<void> showActionFailure(PushNotificationPayload p) => _render(
    PushNotificationPayload.fromData({
      ...p.toLocalPayloadMap(),
      'actionFailure': 'true',
      'actionRetry': '${p.data['retryableFailure'] != 'false'}',
      'title': _l10n.unexpectedError,
      'body': p.data['retryableFailure'] == 'false'
          ? _l10n.notificationTargetUnavailable
          : _l10n.retry,
      if (p.data['retryableFailure'] == 'false') 'redacted': 'true',
      'lockScreenPreview': 'false',
    }),
    silent: true,
  );

  /// Uses the existing complete inbox sync, without making per-row API requests.
  Future<void> reconcile(
    List<NotificationItem> items,
    int unreadCount,
    Map<String, bool> preferences,
  ) async {
    final uid = currentUserId?.call();
    if (!_initialized || uid == null) return;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _nativeActions.invokeMethod<void>('setBadge', unreadCount);
      final readIds = items
          .where((item) => !item.unread)
          .map((item) => item.id);
      if (readIds.isNotEmpty || preferences['pushEnabled'] == false) {
        await _nativeActions.invokeMethod<void>('clearRemoteNotifications', {
          'recipientUserId': uid,
          if (preferences['pushEnabled'] == false) 'clearAccount': 'true',
          'notificationIds': readIds.join(','),
        });
      }
    }
    if (currentUserId?.call() != uid) return;
    await _store.setInt('${_prefix(uid)}unread', unreadCount);
    await _store.setBool(
      _pushEnabledKey(uid),
      preferences['pushEnabled'] != false,
    );
    final byId = {for (final item in items) item.id: item};
    final displayed = await _plugin.getActiveNotifications();
    for (final card in displayed) {
      final tag = card.tag;
      if (tag != null &&
          tag.startsWith(_remotePrefix(uid)) &&
          (preferences['pushEnabled'] == false ||
              byId[tag.substring(_remotePrefix(uid).length)]?.unread ==
                  false)) {
        await _plugin.cancel(id: card.id ?? 0, tag: tag);
      }
    }
    final active = displayed.map((n) => n.id).toSet();
    await _cancelWhere(
      uid,
      (p) =>
          !active.contains(systemId(p)) ||
          byId[p.notificationId]?.unread == false ||
          preferences['pushEnabled'] == false ||
          p.destination == NotificationDestination.chat &&
              (p.data['directMention'] == 'true'
                  ? preferences['mentions'] == false
                  : preferences['chatMessages'] == false),
    );
    for (final key in await _store.getKeys()) {
      if (!key.startsWith(_prefix(uid)) ||
          key.contains('.seen.') ||
          key.endsWith('.unread') ||
          currentUserId?.call() != uid)
        continue;
      final raw = await _store.getString(key);
      if (raw == null) continue;
      final p = PushNotificationPayload.fromData(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      final item = byId[p.notificationId];
      final body = p.data['redacted'] == 'true'
          ? _l10n.notifications
          : item?.body;
      final preview = preferences.containsKey('lockScreenPreview')
          ? preferences['lockScreenPreview'] == true
          : p.lockScreenPreview;
      if (item != null &&
          active.contains(systemId(p)) &&
          p.data['actionFailure'] != 'true' &&
          (body != p.body ||
              preview != p.lockScreenPreview ||
              '$unreadCount' != p.data['unreadCount'])) {
        await _render(
          PushNotificationPayload.fromData({
            ...p.toLocalPayloadMap(),
            'body': ?body,
            'lockScreenPreview': '$preview',
            'unreadCount': '$unreadCount',
          }),
          silent: true,
        );
      }
    }
  }

  Future<void> removeInboxNotification(
    String userId,
    String notificationId,
  ) async {
    if (currentUserId?.call() != userId) return;
    if (!_initialized) {
      (_pendingRemovals[userId] ??= {}).add(notificationId);
      return;
    }
    await _cancelWhere(userId, (p) => p.notificationId == notificationId);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _plugin.cancel(
        id: 0,
        tag: '${_remotePrefix(userId)}$notificationId',
      );
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _nativeActions.invokeMethod<void>('clearRemoteNotifications', {
        'recipientUserId': userId,
        'notificationId': notificationId,
      });
    }
  }

  Future<void> clearAccount(String uid) async {
    _pendingRemovals.remove(uid);
    await _store.remove(_pushEnabledKey(uid));
    await _cancelWhere(uid, (_) => true);
    for (final key in await _store.getKeys()) {
      if (key.startsWith(_prefix(uid))) await _store.remove(key);
    }
    for (final n in await _plugin.getActiveNotifications()) {
      if (n.id != null &&
          (n.tag == 'summary.$uid' ||
              n.tag?.startsWith(_remotePrefix(uid)) == true))
        await _plugin.cancel(id: n.id!, tag: n.tag);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _nativeActions.invokeMethod<void>('setBadge', 0);
      await _nativeActions.invokeMethod<void>('clearRemoteNotifications', {
        'recipientUserId': uid,
        'clearAccount': 'true',
      });
    }
  }

  Future<PushNotificationPayload?> takeInitialMessage() async {
    if (!_initialized) return null;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final data = await _nativeActions.invokeMapMethod<String, dynamic>(
        'takeInitialAction',
      );
      if (data != null) return PushNotificationPayload.fromData(data);
    }
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true &&
            details?.notificationResponse != null
        ? decodeResponse(details!.notificationResponse!)
        : null;
  }

  static PushNotificationPayload? decodeResponse(
    NotificationResponse response,
  ) {
    if (response.payload == null) return null;
    try {
      final data = Map<String, dynamic>.from(
        jsonDecode(response.payload!) as Map,
      );
      final action = switch (response.actionId) {
        NotificationActionIds.accept => 'accept',
        NotificationActionIds.decline => 'decline',
        NotificationActionIds.reply => 'reply',
        NotificationActionIds.markRead => 'mark_read',
        NotificationActionIds.retry => data['actionType'] as String?,
        _ => null,
      };
      return PushNotificationPayload.fromData({
        ...data,
        'actionType': action ?? 'open',
        if (action != null)
          'actionStartedAt': DateTime.now().toUtc().toIso8601String(),
        if (response.input?.trim().isNotEmpty == true)
          'replyText': response.input!.trim(),
      });
    } catch (_) {
      return null;
    }
  }
}
