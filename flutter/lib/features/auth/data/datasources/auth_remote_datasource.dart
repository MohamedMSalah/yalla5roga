import 'dart:developer' as developer;

import 'package:yalla_5roga/features/auth/domain/entities/whatsapp_failure.dart';
import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/error/exception_mapper.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/features/auth/data/models/auth_session_model.dart';
import 'package:yalla_5roga/features/auth/data/models/user_model.dart';
import 'package:yalla_5roga/features/auth/domain/entities/phone_verification.dart';

/// Backend auth/profile APIs.
///
/// Phone/password sessions are established by Neon, then exchanged for Firebase tokens.
abstract class AuthRemoteDataSource {
  Future<void> deleteAccount({
    String? currentPassword,
    String? phoneVerificationToken,
  });

  Future<Map<String, dynamic>> recovery(String path, Map<String, dynamic> body);

  Future<AuthSessionModel> login({
    required String phone,
    required String password,
  });

  Future<AuthSessionModel> signup({
    required String name,
    required String password,
    required String phone,
    required String phoneVerificationToken,
  });

  /// Creates / syncs the PostgreSQL `users` row after Firebase social/phone auth.
  /// Body is optional bootstrap fields; UID is taken from the Bearer token.
  Future<UserModel> syncUser({
    String? name,
    String? phone,
    String? imageUrl,
    String? phoneVerificationToken,
  });

  /// PATCH profile with only the fields that changed.
  Future<UserModel> updateProfile({
    String? name,
    String? phone,
    String? imageUrl,
  });

  /// GET current Neon profile (`created_at`, `has_password`, …).
  Future<UserModel> getProfile();

  /// Confirm Neon password without changing it.
  Future<void> verifyPassword({required String password});

  /// Change Neon `password_hash`.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  const AuthRemoteDataSourceImpl(this._client);

  final ApiClient _client;

  Future<WhatsAppFailure> _connectionFailure() async {
    try {
      if (await _client.networkInfo?.isConnected == false) {
        return WhatsAppFailure.offline;
      }
    } catch (_) {
      // Interface information may be unavailable on this platform.
    }
    return WhatsAppFailure.unreachable;
  }

  @override
  Future<void> deleteAccount({
    String? currentPassword,
    String? phoneVerificationToken,
  }) async {
    try {
      await _client.delete<Map<String, dynamic>>(
        ApiConstants.profile,
        data: {
          'currentPassword': ?currentPassword,
          'phoneVerificationToken': ?phoneVerificationToken,
        },
      );
    } on DioException catch (error) {
      _mapDio(error);
    }
  }

  @override
  Future<Map<String, dynamic>> recovery(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        path,
        data: body,
      );
      return apiPayload(response.data);
    } on DioException catch (error) {
      if (path.startsWith('/api/auth/whatsapp')) {
        final response = error.response;
        final body = response?.data;
        final failure = switch (error.type) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout => WhatsAppFailure.timeout,
          DioExceptionType.connectionError => await _connectionFailure(),
          DioExceptionType.cancel => WhatsAppFailure.session,
          _ => WhatsAppFailure.response(
            response?.statusCode,
            body is Map ? body['code'] : null,
          ),
        };
        final id = response?.headers.value('x-request-id');
        final safe = id != null && RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(id)
            ? id
            : 'none';
        developer.log(
          'reason=${failure.name} requestId=$safe',
          name: 'verification',
        );
        if (failure == WhatsAppFailure.limited) {
          final delay = VerificationCooldown.parse(
            response?.headers.value('retry-after'),
            body is Map ? body['code'] : null,
          );
          if (delay != null) throw VerificationCooldown(delay);
        }
        throw failure;
      }
      _mapDio(error);
    }
  }

  @override
  Future<AuthSessionModel> login({
    required String phone,
    required String password,
  }) {
    return _postSession(ApiConstants.login, {
      'phone': phone.trim(),
      'password': password,
    });
  }

  @override
  Future<AuthSessionModel> signup({
    required String name,
    required String password,
    required String phone,
    required String phoneVerificationToken,
  }) {
    return _postSession(ApiConstants.signup, {
      'name': name.trim(),
      'password': password,
      'phone': phone.trim(),
      'phoneVerificationToken': phoneVerificationToken,
    });
  }

  @override
  Future<UserModel> syncUser({
    String? name,
    String? phone,
    String? imageUrl,
    String? phoneVerificationToken,
  }) {
    return _postUser(ApiConstants.syncUser, {
      'name': ?name,
      'phone': ?phone,
      'image_url': ?imageUrl,
      'phoneVerificationToken': ?phoneVerificationToken,
    });
  }

  @override
  Future<UserModel> updateProfile({
    String? name,
    String? phone,
    String? imageUrl,
  }) async {
    final data = <String, dynamic>{
      'name': ?name,
      'phone': ?phone,
      'image_url': ?imageUrl,
    };
    if (data.isEmpty) {
      throw const ServerException('No profile fields to update');
    }
    try {
      final response = await _client.patch<Map<String, dynamic>>(
        ApiConstants.profile,
        data: data,
      );
      return UserModel.fromJson(apiPayload(response.data));
    } on DioException catch (error) {
      throw _mapDio(error);
    }
  }

  @override
  Future<UserModel> getProfile() async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.profile,
      );
      return UserModel.fromJson(apiPayload(response.data));
    } on DioException catch (error) {
      throw _mapDio(error);
    }
  }

  @override
  Future<void> verifyPassword({required String password}) async {
    try {
      await _client.post<Map<String, dynamic>>(
        ApiConstants.verifyPassword,
        data: {'password': password},
      );
    } on DioException catch (error) {
      throw _mapDio(error, authCredentials: true);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _client.post<Map<String, dynamic>>(
        ApiConstants.changePassword,
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      );
    } on DioException catch (error) {
      throw _mapDio(error, authCredentials: true);
    }
  }

  Future<AuthSessionModel> _postSession(
    String path,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        path,
        data: data,
      );
      final session = AuthSessionModel.fromJson(apiPayload(response.data));
      if (session.customToken.isEmpty || session.uid.isEmpty) {
        throw const ServerException('Auth session missing customToken or uid');
      }
      return session;
    } on DioException catch (error) {
      throw _mapDio(error, authCredentials: path == ApiConstants.login);
    }
  }

  Future<UserModel> _postUser(String path, Map<String, dynamic> data) async {
    try {
      final response = await _client.post<Map<String, dynamic>>(
        path,
        data: data,
      );
      return UserModel.fromJson(apiPayload(response.data));
    } on DioException catch (error) {
      throw _mapDio(error);
    }
  }

  Never _mapDio(DioException error, {bool authCredentials = false}) {
    final app = error.error is AppException
        ? error.error as AppException
        : ExceptionMapper.appExceptionFromDio(error);

    if (authCredentials &&
        (error.response?.statusCode == 401 ||
            app is AuthException ||
            app.statusCode == 401)) {
      throw AuthException(
        app.message.isNotEmpty
            ? app.message
            : 'Incorrect phone number or password',
        AuthErrorCodes.invalidCredential,
        app.statusCode ?? 401,
        app.httpMethod,
        app.endpoint,
        app.responseBody,
      ); // preserves Dio metadata for blueprint logging
    }
    throw app;
  }
}
