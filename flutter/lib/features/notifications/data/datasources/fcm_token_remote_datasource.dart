import 'dart:io';

import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';

class FcmTokenRemoteDataSource {
  FcmTokenRemoteDataSource(this._api, {this.language});

  final ApiClient _api;
  final String Function()? language;

  Future<String> notificationLanguage() async =>
      (language?.call() ??
              (await SharedPreferences.getInstance()).getString(
                AppConstants.localeKey,
              )) ==
          'ar'
      ? 'ar'
      : 'en';

  Future<int> register(
    String token, {
    String? expectedUserId,
    String? previousToken,
    String? language,
  }) async {
    final resolvedLanguage = language ?? await notificationLanguage();
    final platform = Platform.isIOS
        ? 'ios'
        : Platform.isAndroid
        ? 'android'
        : 'other';
    final options = Options(
      extra: {if (expectedUserId != null) expectedUserIdKey: expectedUserId},
    );
    Future<void> post(int version) => _api.post(
      ApiConstants.fcmToken,
      data: {
        'token': token,
        'notificationVersion': version,
        if (previousToken != null && previousToken != token)
          'previousToken': previousToken,
        'language': resolvedLanguage,
        'platform': platform,
      },
      options: options,
    );
    try {
      await post(3);
      return 3;
    } on DioException catch (error) {
      if (error.response?.statusCode != 400) rethrow;
      await post(2);
      return 2;
    }
  }

  Future<void> unregister(String token, {String? expectedUserId}) async {
    await _api.delete(
      ApiConstants.fcmToken,
      data: {'token': token},
      options: Options(
        extra: {if (expectedUserId != null) expectedUserIdKey: expectedUserId},
      ),
    );
  }
}
