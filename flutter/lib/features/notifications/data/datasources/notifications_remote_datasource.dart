import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';
import 'package:yalla_5roga/features/notifications/data/models/notification_model.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';

abstract interface class NotificationsRemoteDataSource {
  Future<NotificationSyncPage> getSyncPage(String userId, int afterCursor);

  Future<void> markAllRead(String userId, int throughCursor);

  Future<({bool missing, NotificationModel? item})> markRead(
    String userId,
    String id,
  );
}

abstract interface class NotificationPreferencesRemoteDataSource {
  Future<Map<String, bool>> getPreferences(String userId);

  Future<Map<String, bool>> updatePreferences(
    String userId,
    Map<String, bool> patch,
  );
}

class NotificationsRemoteDataSourceImpl
    implements
        NotificationsRemoteDataSource,
        NotificationPreferencesRemoteDataSource {
  const NotificationsRemoteDataSourceImpl(this._client);

  final ApiClient _client;

  static Options _bound(String userId) =>
      Options(extra: {expectedUserIdKey: userId});

  @override
  Future<NotificationSyncPage> getSyncPage(
    String userId,
    int afterCursor,
  ) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.notificationsSync,
        queryParameters: {'cursor': '$afterCursor', 'limit': 100},
        options: _bound(userId),
        useSnapshots: false,
      );
      return NotificationSyncPageModel.fromJson(apiPayload(response.data));
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<Map<String, bool>> getPreferences(String userId) async {
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.notificationPreferences,
        options: _bound(userId),
        useSnapshots: false,
      );
      return Map<String, bool>.from(apiPayload(response.data));
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<Map<String, bool>> updatePreferences(
    String userId,
    Map<String, bool> patch,
  ) async {
    try {
      final response = await _client.patch<Map<String, dynamic>>(
        ApiConstants.notificationPreferences,
        data: patch,
        options: _bound(userId),
      );
      return Map<String, bool>.from(apiPayload(response.data));
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<void> markAllRead(String userId, int throughCursor) async {
    try {
      await _client.patch<Map<String, dynamic>>(
        ApiConstants.notificationsReadAll,
        data: {'through_cursor': '$throughCursor'},
        options: _bound(userId),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<({bool missing, NotificationModel? item})> markRead(
    String userId,
    String id,
  ) async {
    try {
      final response = await _client.patch<Map<String, dynamic>>(
        ApiConstants.notificationRead(id),
        options: _bound(userId),
      );
      final item = NotificationModel.fromJson(apiPayload(response.data));
      if (item.id != id || item.userId != userId || item.unread) {
        throw const FormatException('Invalid notification read response');
      }
      return (missing: false, item: item);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 404 || status == 403) return (missing: true, item: null);
      throw _unwrap(error);
    }
  }

  AppException _unwrap(DioException error) {
    final cause = error.error;
    if (cause is AppException) return cause;
    return ServerException(
      error.message ?? 'Server error',
      null,
      error.response?.statusCode,
    );
  }
}
