import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/firebase_options.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_local_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/services/fcm_messaging_service.dart';
import 'package:yalla_5roga/features/notifications/data/services/notification_background_runtime.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';

/// Top-level background handler required by [FirebaseMessaging.onBackgroundMessage].
///
/// Keep this minimal. Do not navigate or touch UI here.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    if (FcmMessagingService.isCatalogUpdate(message)) {
      await FcmMessagingService.recordBackgroundCatalogSignal();
      return;
    }
    final payload = PushNotificationPayload.fromRemoteMessage(message);
    final auth = FirebaseAuth.instance;
    await auth.authStateChanges().first.timeout(const Duration(seconds: 5));
    if (!await FcmMessagingService.persistInbox(
      payload,
      NotificationsLocalDataSource(
        origin: AppConfig.fromEnvironment().apiBaseUrl,
      ),
      () => auth.currentUser?.uid,
    )) {
      return;
    }
    // The OS owns visible alert presentation in background. Only data-only
    // controls (and older Android data messages) use the local renderer here.
    if (!kIsWeb &&
        message.notification == null &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS && payload.isControl)) {
      final runtime = await NotificationBackgroundRuntime.create();
      try {
        await runtime.local.showFromPayload(payload);
      } finally {
        runtime.client.dio.close();
      }
    }
  } catch (_) {
    debugPrint('[FCM][background] Processing deferred');
  }
}
