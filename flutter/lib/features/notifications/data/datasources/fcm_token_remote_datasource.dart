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

  Future<void> register(
    String token, {
    String? expectedUserId,
    String? previousToken,
    String? language,
  }) async {
    await _api.post(
      ApiConstants.fcmToken,
      data: {
        'token': token,
        'notificationVersion': 2,
        if (previousToken != null && previousToken != token)
          'previousToken': previousToken,
        'language': language ?? await notificationLanguage(),
        'platform': Platform.isIOS
            ? 'ios'
            : Platform.isAndroid
            ? 'android'
            : 'other',
      },
      options: Options(
        extra: {if (expectedUserId != null) expectedUserIdKey: expectedUserId},
      ),
    );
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
