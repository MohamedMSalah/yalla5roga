import 'package:flutter/foundation.dart';

/// Structured diagnostic logger for the voice note lifecycle.
///
/// Logs ONLY safe correlation identifiers and technical metadata. Never pass
/// authentication tokens, signed URL query strings, API keys, or audio bytes.
class ChatVoiceDiagnostics {
  const ChatVoiceDiagnostics._();

  static void log({
    required String stage,
    String? traceId,
    String? outingId,
    String? mediaId,
    String? messageId,
    int? durationMs,
    int? fileBytes,
    String? mimeType,
    int? statusCode,
    String? errorCode,
    String? detail,
  }) {
    final fields = <String>[
      'stage=$stage',
      if (traceId != null && traceId.isNotEmpty) 'traceId=$traceId',
      if (outingId != null && outingId.isNotEmpty) 'outingId=$outingId',
      if (mediaId != null && mediaId.isNotEmpty) 'mediaId=$mediaId',
      if (messageId != null && messageId.isNotEmpty) 'messageId=$messageId',
      if (durationMs != null) 'durationMs=$durationMs',
      if (fileBytes != null) 'fileBytes=$fileBytes',
      if (mimeType != null && mimeType.isNotEmpty) 'mimeType=$mimeType',
      if (statusCode != null) 'status=$statusCode',
      if (errorCode != null && errorCode.isNotEmpty) 'errorCode=$errorCode',
      if (detail != null && detail.isNotEmpty) 'detail=${_sanitize(detail)}',
    ];
    if (kDebugMode || kProfileMode) {
      debugPrint('[VoiceNote] ${fields.join(' ')}');
    }
  }

  static String _sanitize(String raw) {
    // Strip any URL query string in case a caller accidentally passed one.
    final withoutQuery = raw.replaceAll(RegExp(r'\?[^\s]+'), '?<redacted>');
    return withoutQuery.length > 160
        ? '${withoutQuery.substring(0, 160)}...'
        : withoutQuery;
  }
}
