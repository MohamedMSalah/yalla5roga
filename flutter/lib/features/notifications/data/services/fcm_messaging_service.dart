import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_local_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/models/fcm_inbox_notification.dart';
import 'package:yalla_5roga/features/notifications/data/models/notification_model.dart';
import 'package:yalla_5roga/features/notifications/data/services/local_notifications_service.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';

typedef PushMessageCallback = void Function(PushNotificationPayload payload);

/// Owns native push delivery, inbox ingress, and notification opens.
class FcmMessagingService {
  FcmMessagingService({
    required this._prefs,
    required this._localNotifications,
    required this._inbox,
    required this._currentUserId,
    FirebaseMessaging? messaging,
  }) : _messaging = messaging ?? FirebaseMessaging.instance;

  final SharedPreferences _prefs;
  final LocalNotificationsService _localNotifications;
  final NotificationsLocalDataSource _inbox;
  final String? Function() _currentUserId;
  final FirebaseMessaging _messaging;
  static const _catalogSignalKey = 'catalog.fcm.background_signal';
  static const _catalogHandledKey = 'catalog.fcm.handled_signal';
  static final _catalogSignalStore = SharedPreferencesAsync();

  final _tokenController = StreamController<String?>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  var _initialized = false;
  Future<void>? _initializing;
  Timer? _apnsRetry;
  int _apnsAttempts = 0;
  int _tokenEpoch = 0;
  String? _token;
  String? _previousToken;
  int _catalogHandledSignal = 0;
  PushMessageCallback? onOpenedFromNotification;
  VoidCallback? onCatalogUpdate;

  String? get token => _token;
  String? get previousToken => _previousToken;
  Stream<String?> get tokenStream => _tokenController.stream;
  bool get isInitialized => _initialized;

  static bool isCatalogUpdate(RemoteMessage message) =>
      message.notification == null && message.data['type'] == 'catalog_update';

  static Future<void> recordBackgroundCatalogSignal() => _catalogSignalStore
      .setInt(_catalogSignalKey, DateTime.now().millisecondsSinceEpoch);

  Future<void> recoverCatalogSignal() async {
    final check = onCatalogUpdate;
    if (check == null) return;
    try {
      final signal = await _catalogSignalStore.getInt(_catalogSignalKey);
      if (signal == null ||
          signal <= _catalogHandledSignal ||
          signal <= (_prefs.getInt(_catalogHandledKey) ?? 0)) {
        return;
      }
      _catalogHandledSignal = signal;
      check();
      await _prefs.setInt(_catalogHandledKey, signal);
    } catch (_) {
      // Startup, resume and active polling cover unavailable FCM storage.
    }
  }

  Future<void> initialize({required PushMessageCallback onOpened}) {
    onOpenedFromNotification = onOpened;
    return _initializing ??= _initialize().whenComplete(
      () => _initializing = null,
    );
  }

  Future<void> _initialize() async {
    if (_initialized) return;

    try {
      await _localNotifications.initialize(
        onTap: (payload) => unawaited(_open(payload)),
      );

      // The local service presents foreground messages on both platforms.
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      _subscriptions.add(
        FirebaseMessaging.onMessage.listen(_onForegroundMessage),
      );
      _subscriptions.add(
        FirebaseMessaging.onMessageOpenedApp.listen(_onMessageOpenedApp),
      );
      _subscriptions.add(_messaging.onTokenRefresh.listen(_onTokenRefresh));

      final settings = await _messaging.getNotificationSettings();
      _token =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional
          ? _prefs.getString(AppConstants.fcmTokenKey)
          : null;
      if (_token != null) {
        _tokenController.add(_token);
      }

      _initialized = true;
    } catch (_) {
      for (final sub in _subscriptions) {
        await sub.cancel();
      }
      _subscriptions.clear();
      debugPrint('[FCM] Initialization deferred');
    }
  }

  /// Requests notification permission (where applicable) and refreshes the token.
  Future<AuthorizationStatus> requestPermission() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await refreshToken();
      }
      return settings.authorizationStatus;
    } catch (error, stack) {
      unawaited(CrashlyticsService.instance.recordError(error, stack));
      debugPrint('[FCM] requestPermission failed: ${error.runtimeType}');
      return AuthorizationStatus.notDetermined;
    }
  }

  Future<String?> refreshToken() async {
    final epoch = _tokenEpoch;
    try {
      final settings = await _messaging.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return null;
      }
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.iOS &&
          await _messaging.getAPNSToken() == null) {
        if (epoch == _tokenEpoch && _apnsAttempts < 5 && _apnsRetry == null) {
          _apnsAttempts++;
          _apnsRetry = Timer(Duration(seconds: 2 * _apnsAttempts), () {
            _apnsRetry = null;
            if (epoch == _tokenEpoch) unawaited(refreshToken());
          });
        }
        return null;
      }
      final next = await _messaging.getToken();
      if (epoch != _tokenEpoch) return null;
      _apnsAttempts = 0;
      await _storeToken(next);
      return next;
    } catch (_) {
      debugPrint('[FCM] Token refresh deferred');
      return null;
    }
  }

  Future<void> forgetToken() {
    _tokenEpoch++;
    _apnsRetry?.cancel();
    _apnsRetry = null;
    _apnsAttempts = 0;
    _previousToken = null;
    return _storeToken(null);
  }

  /// Cold-start: user launched the app by tapping a notification.
  Future<PushNotificationPayload?> takeInitialMessage() async {
    try {
      final local = await _localNotifications.takeInitialMessage();
      if (local != null) {
        await _persistInbox(local);
        return local;
      }
    } catch (error) {
      debugPrint('[FCM] local launch details failed: ${error.runtimeType}');
    }

    try {
      final message = await _messaging.getInitialMessage();
      if (message == null) return null;
      if (_handleCatalogSignal(message)) return null;
      final payload = PushNotificationPayload.fromRemoteMessage(message);
      await _persistInbox(payload);
      return payload;
    } catch (error, stack) {
      unawaited(CrashlyticsService.instance.recordError(error, stack));
      debugPrint('[FCM] getInitialMessage failed: ${error.runtimeType}');
      return null;
    }
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    if (_handleCatalogSignal(message)) return;
    final payload = PushNotificationPayload.fromRemoteMessage(message);
    if (!await _persistInbox(payload)) return;
    try {
      await _localNotifications.showFromPayload(payload);
    } catch (_) {
      debugPrint('[FCM] System display deferred');
    }
  }

  void _onMessageOpenedApp(RemoteMessage message) {
    if (_handleCatalogSignal(message)) return;
    unawaited(_open(PushNotificationPayload.fromRemoteMessage(message)));
  }

  Future<void> _open(PushNotificationPayload payload) async {
    await _persistInbox(payload);
    onOpenedFromNotification?.call(payload);
  }

  Future<bool> _persistInbox(PushNotificationPayload payload) =>
      persistInbox(payload, _inbox, _currentUserId);

  static Future<bool> persistInbox(
    PushNotificationPayload payload,
    NotificationsLocalDataSource inbox,
    String? Function() currentUserId,
  ) async {
    final uid = currentUserId();
    if (uid == null || payload.recipientUserId != uid) return false;
    final record = FcmInboxNotification.fromPayload(payload, uid);
    if (record == null) return true;
    try {
      return await inbox.upsertPush(
        uid,
        NotificationModel.fromJson(record.json),
        cursor: record.cursor,
        isCurrent: () => currentUserId() == uid,
      );
    } catch (_) {
      debugPrint('[FCM] Inbox persistence deferred');
      return currentUserId() == uid;
    }
  }

  bool _handleCatalogSignal(RemoteMessage message) {
    if (!isCatalogUpdate(message)) return false;
    onCatalogUpdate?.call();
    return true;
  }

  Future<void> _onTokenRefresh(String token) async {
    if (_currentUserId() == null) return;
    await _storeToken(token);
  }

  Future<void> _storeToken(String? token) async {
    if (token != null && _token != null && _token != token)
      _previousToken = _token;
    _token = token;
    if (token == null || token.isEmpty) {
      await _prefs.remove(AppConstants.fcmTokenKey);
    } else {
      await _prefs.setString(AppConstants.fcmTokenKey, token);
    }
    if (!_tokenController.isClosed) {
      _tokenController.add(token);
    }
    if (kDebugMode && token != null && token.isNotEmpty) {
      debugPrint('[FCM] token refreshed');
    }
  }

  Future<void> dispose() async {
    _apnsRetry?.cancel();
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    await _tokenController.close();
  }
}
