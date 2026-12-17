import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/di/startup_task.dart';

/// The backend owns the rollout mode. Never persist or log attestation tokens.
class AppAttestation extends Interceptor {
  AppAttestation(String baseUrl) : origin = Uri.parse(baseUrl).origin;
  final String origin;
  static final _activation = StartupTask<void>();
  static bool _ready = false;
  static Future<void> activate() async {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return;
    try {
      await _activation.run(
        () => FirebaseAppCheck.instance.activate(
          providerAndroid: const AndroidPlayIntegrityProvider(),
          providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
        ),
        const Duration(seconds: 4),
      );
      _ready = true;
    } catch (_) {
      // A later proof request can join or retry the native activation.
    }
  }

  static Future<String?> proof() async {
    if (!_ready) await activate();
    if (!_ready) return null;
    try {
      return await FirebaseAppCheck.instance.getToken().timeout(
        const Duration(seconds: 4),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.uri.origin != origin) {
      handler.reject(
        DioException(requestOptions: options, type: DioExceptionType.cancel),
      );
      return;
    }
    options.followRedirects = false;
    final value = await proof();
    if (value != null) options.headers['X-Firebase-AppCheck'] = value;
    handler.next(options);
  }
}
