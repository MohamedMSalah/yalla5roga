import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/push_notification_payload.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/push_messaging_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';

class _Messaging implements PushMessagingRepository {
  final _refreshed = Completer<String?>();
  int refreshCalls = 0;

  void complete(String? token) => _refreshed.complete(token);

  @override
  Future<void> initialize({
    required void Function(PushNotificationPayload) onOpened,
  }) async {}

  @override
  String? get token => null;

  @override
  Stream<String?> get tokenStream => const Stream.empty();

  @override
  Future<PushNotificationPayload?> takeInitialMessage() async => null;

  @override
  Future<String?> refreshToken() {
    refreshCalls++;
    return _refreshed.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('concurrent token refreshes share one platform read', () async {
    final messaging = _Messaging();
    final provider = FcmProvider(messaging: messaging);
    addTearDown(provider.dispose);

    final first = provider.refreshToken();
    final second = provider.refreshToken();

    expect(identical(first, second), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(messaging.refreshCalls, 1);

    messaging.complete('token-1');

    expect(await first, 'token-1');
    expect(await second, 'token-1');
    expect(provider.token, 'token-1');
    expect(messaging.refreshCalls, 1);
  });

  test('a refresh after completion starts a new platform read', () async {
    final messaging = _Messaging();
    final provider = FcmProvider(messaging: messaging);
    addTearDown(provider.dispose);

    final first = provider.refreshToken();
    messaging.complete('token-1');
    await first;

    await provider.refreshToken();

    expect(messaging.refreshCalls, 2);
    expect(provider.token, 'token-1');
  });
}
