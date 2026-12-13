import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/features/auth/data/models/user_model.dart';

abstract class AuthLocalDataSource {
  Future<void> cacheUser(UserModel user);

  Future<UserModel> getCachedUser();

  Future<void> clear();
}

class AuthLocalDataSourceImpl implements AuthLocalDataSource {
  const AuthLocalDataSourceImpl(this._prefs);

  final SharedPreferences _prefs;

  @override
  Future<void> cacheUser(UserModel user) async {
    await _prefs.setString(
      AppConstants.userCacheKey,
      jsonEncode(user.toJson()),
    );
    // Firebase owns the credential and refreshes it in memory. Remove the
    // legacy preference on every cache write so upgrades revoke stale copies.
    await _prefs.remove(AppConstants.tokenKey);
  }

  @override
  Future<UserModel> getCachedUser() async {
    if (_prefs.containsKey(AppConstants.tokenKey)) {
      await _prefs.remove(AppConstants.tokenKey);
    }
    final raw = _prefs.getString(AppConstants.userCacheKey);
    if (raw == null) {
      throw const CacheException('No cached user');
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const CacheException('No cached user');
      }
      final profile = Map<String, dynamic>.from(decoded);
      const credentialKeys = {
        'token',
        'accessToken',
        'idToken',
        'refreshToken',
        'customToken',
        'access_token',
        'id_token',
        'refresh_token',
        'custom_token',
      };
      final containsCredential = credentialKeys.any(profile.containsKey);
      profile.removeWhere((key, _) => credentialKeys.contains(key));
      final user = UserModel.fromJson(profile, fromCache: true);
      if (containsCredential) await cacheUser(user);
      return user;
    } on CacheException {
      rethrow;
    } catch (_) {
      throw const CacheException('No cached user');
    }
  }

  @override
  Future<void> clear() async {
    await _prefs.remove(AppConstants.userCacheKey);
    await _prefs.remove(AppConstants.tokenKey);
  }
}
