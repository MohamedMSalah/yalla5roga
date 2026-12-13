import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// The backend owns the rollout mode. Never persist or log attestation tokens.
class AppAttestation extends Interceptor {
  AppAttestation(String baseUrl) : origin = Uri.parse(baseUrl).origin;
  final String origin;
  static Future<void>? _activation;
  static Future<void> activate() async {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) return;
    try {
      await (_activation ??= FirebaseAppCheck.instance.activate(
        providerAndroid: const AndroidPlayIntegrityProvider(),
        providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
      )).timeout(const Duration(seconds: 4));
    } catch (_) {
      _activation = null;
    }
  }

  static Future<String?> proof() async {
    if (_activation == null) return null;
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
