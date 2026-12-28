import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/fcm_token_remote_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/services/fcm_messaging_service.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_authorization_status.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/push_messaging_repository.dart';

class PushMessagingRepositoryImpl implements PushMessagingRepository {
  PushMessagingRepositoryImpl({
    required this.messaging,
    this.tokenRemote,
    this.currentUserId,
    this.onRendererVersionRegistered,
  });

  final FcmMessagingService messaging;
  final FcmTokenRemoteDataSource? tokenRemote;
  final String? Function()? currentUserId;
  final Future<void> Function(int acceptedVersion)? onRendererVersionRegistered;
  final _registrations = <String, Future<void>>{};
  Future<void> _registrationQueue = Future.value();
  String? _registeredKey;
  String? _registeredToken;
  Timer? _retry;
  int _retryCount = 0;
  int _accountEpoch = 0;
  bool _initialized = false;
  bool _registrationPaused = false;
  StreamSubscription<String?>? _tokenSubscription;

  @override
  Future<void> initialize({
    required void Function(PushNotificationPayload) onOpened,
  }) async {
    if (_initialized) return;
    await messaging.initialize(onOpened: onOpened);
    if (!messaging.isInitialized)
      throw StateError('Push initialization deferred');
    _initialized = true;
    _tokenSubscription = messaging.tokenStream.listen(_syncTokenQuietly);
    final current = messaging.token;
    if (current != null) {
      unawaited(_syncTokenQuietly(current));
    }
  }

  @override
  String? get token => messaging.token;

  @override
  Stream<String?> get tokenStream => messaging.tokenStream;

  @override
  Future<PushAuthorizationStatus> requestPermission() async {
    final status = await messaging.requestPermission();
    return switch (status) {
      AuthorizationStatus.authorized => PushAuthorizationStatus.authorized,
      AuthorizationStatus.provisional => PushAuthorizationStatus.provisional,
      AuthorizationStatus.denied => PushAuthorizationStatus.denied,
      _ => PushAuthorizationStatus.notDetermined,
    };
  }

  @override
  Future<String?> refreshToken() async {
    final token = await messaging.refreshToken();
    if (token != null) {
      await _syncTokenQuietly(token);
    }
    return token;
  }

  @override
  Future<PushNotificationPayload?> takeInitialMessage() =>
      messaging.takeInitialMessage();

  Future<void> _syncTokenQuietly(String? token) async {
    final remote = tokenRemote;
    final uid = currentUserId?.call();
    if (_registrationPaused ||
        remote == null ||
        uid == null ||
        token == null ||
        token.isEmpty) {
      return;
    }
    final epoch = _accountEpoch;
    final language = await remote.notificationLanguage();
    if (currentUserId?.call() != uid ||
        epoch != _accountEpoch ||
        token != messaging.token) {
      return;
    }
    final key = '$uid|$token|$language';
    if (_registeredKey == key) return;
    final pendingKey = '$epoch|$key';
    return _registrations.putIfAbsent(
      pendingKey,
      () => _registrationQueue = _registrationQueue
          .then((_) async {
            if (currentUserId?.call() == uid &&
                epoch == _accountEpoch &&
                token == messaging.token) {
              await _register(remote, token, uid, key, language, epoch);
            }
          })
          .whenComplete(() {
            _registrations.remove(pendingKey);
          }),
    );
  }

  Future<void> _register(
    FcmTokenRemoteDataSource remote,
    String token,
    String uid,
    String key,
    String language,
    int epoch,
  ) async {
    try {
      final acceptedVersion = await remote.register(
        token,
        expectedUserId: uid,
        previousToken: messaging.previousToken ?? _registeredToken,
        language: language,
      );
      if (currentUserId?.call() == uid && epoch == _accountEpoch) {
        _registeredKey = key;
        _registeredToken = token;
        _retryCount = 0;
        _retry?.cancel();
        _retry = null;
        try {
          await onRendererVersionRegistered?.call(acceptedVersion);
        } catch (_) {
          debugPrint('[FCM] Channel migration deferred');
        }
      }
    } catch (_) {
      debugPrint('[FCM] Device registration deferred');
      if (currentUserId?.call() == uid &&
          epoch == _accountEpoch &&
          _retryCount < 5 &&
          _retry == null) {
        _retry = Timer(Duration(seconds: 5 * (1 << _retryCount++)), () {
          _retry = null;
          if (currentUserId?.call() == uid && epoch == _accountEpoch) {
            unawaited(_syncTokenQuietly(messaging.token));
          }
        });
      }
    }
  }

  void resetRegistration() {
    _registrationPaused = false;
    _resetRegistrationTracking();
  }

  Future<void> pauseRegistrationForLogout() {
    _registrationPaused = true;
    _resetRegistrationTracking();
    return _registrationQueue;
  }

  void _resetRegistrationTracking() {
    _accountEpoch++;
    _registeredKey = null;
    _registeredToken = null;
    _retryCount = 0;
    _retry?.cancel();
    _retry = null;
  }

  Future<void> refreshRegistration() => _syncTokenQuietly(messaging.token);

  Future<void> dispose() async {
    _registrationPaused = true;
    _resetRegistrationTracking();
    await _tokenSubscription?.cancel();
    await messaging.dispose();
  }
}
