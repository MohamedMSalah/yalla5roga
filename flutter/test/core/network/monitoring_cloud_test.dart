import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics_interceptor.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/network/remote_guard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';

class _Online implements NetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

void main() {
  test('split debug frames keep symbol metadata without arbitrary text', () {
    final event = CrashlyticsService.sanitized(
      StateError('private'),
      StackTrace.fromString(
        "build_id: '00112233445566778899aabbccddeeff'\nisolate_dso_base: 1234\n#00 abs 00000000ff00 private",
      ),
      true,
    );
    expect(event.debugMeta?.images.single.debugId, isNotNull);
    expect(
      event.exceptions!.single.stackTrace!.frames.single.instructionAddr,
      '0x00000000ff00',
    );
    expect(jsonEncode(event.toJson()), isNot(contains('private')));
  });
  test('redact data and group independently of line numbers', () {
    SentryEvent make(String method, int line) => CrashlyticsService.sanitized(
      StateError('OTP 123456 secret payload'),
      StackTrace.fromString(
        '#0      $method (package:yalla_5roga/features/test/fixture.dart:$line:8)',
      ),
      false,
    );
    final event = make('first', 10);
    expect(jsonEncode(event.toJson()), isNot(contains('123456')));
    expect(event.fingerprint, make('first', 29).fingerprint);
    expect(event.fingerprint, isNot(make('other', 10).fingerprint));
  });
  test(
    'explicit Sentry Cloud Flutter smoke through app fatal handler',
    () async {
      final monitor = CrashlyticsService.instance;
      await monitor.start();
      expect(Sentry.isEnabled, isTrue);
      const port = int.fromEnvironment('OBS_LOOPBACK_PORT');
      if (port > 0) {
        final dio = Dio()
          ..interceptors.add(RequestDiagnosticsInterceptor(firebase: false));
        final response = await dio.get(
          'http://127.0.0.1:$port/',
          options: Options(followRedirects: false),
        );
        final trace = response.requestOptions.headers['sentry-trace'] as String;
        expect(response.statusCode, 200);
        expect(trace, matches(RegExp(r'^[a-f0-9]{32}-[a-f0-9]{16}-1$')));
        dio.close();
      }
      final result = await guardRemote<void>(_Online(), () async {
        throw FormatException('isolated fixture');
      });
      expect(result.isLeft(), isTrue);
      try {
        throw StateError('isolated fixture');
      } catch (error, stack) {
        await monitor.recordFlutterFatalError(
          FlutterErrorDetails(exception: error, stack: stack),
        );
      }
      await Future<void>.delayed(const Duration(seconds: 4));
      await Sentry.close();
    },
    skip: !const bool.fromEnvironment('OBS_CLOUD_SMOKE'),
  );
}
