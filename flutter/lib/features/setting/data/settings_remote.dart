import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/core/network/dio_interceptors.dart';

class SettingsRemote {
  const SettingsRemote(this.api);
  final ApiClient api;
  Future<Map<String, dynamic>> post(
    String account,
    Map<String, dynamic> body,
  ) async {
    final response = await api.post<Map<String, dynamic>>(
      '/api/users/me/feedback',
      data: body,
      options: Options(
        extra: {expectedUserIdKey: account, 'skip_request_telemetry': true},
      ),
    );
    return apiPayload(response.data);
  }
}
