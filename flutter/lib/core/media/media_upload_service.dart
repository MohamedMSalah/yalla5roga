import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/media/image_optimizer.dart';
import 'package:yalla_5roga/core/media/media_reference.dart';
import 'package:yalla_5roga/core/media/media_url_store.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';

export 'package:yalla_5roga/core/media/image_optimizer.dart'
    show MediaUploadException, MediaUploadFailureCode;

/// Backend media purposes. The wire value is the enum name.
enum MediaPurpose { profile, group, outing, place, chat, review }

enum MediaUploadStage { compressing, uploading, verifying }

typedef MediaUploadProgress = ({MediaUploadStage stage, double? fraction});

/// Result of a successful direct upload.
class UploadedMedia {
  const UploadedMedia({
    required this.mediaId,
    required this.reference,
    required this.visibility,
  });

  final String mediaId;
  final String reference;
  final MediaVisibility visibility;
}

/// Uploads local image and voice-note files directly to Cloudflare R2 (or the
/// backend mock storage in local development). The API validates the staged
/// object before making its stable reference available to the app.
///
/// Flow per file:
/// 1. `POST /api/media/upload-url` → pending asset + presigned PUT URL.
/// 2. `PUT` the bytes straight to object storage (no Firebase header).
/// 3. `POST /api/media/:id/confirm` → validate and publish a server-owned object.
/// 4. Return the stable `media://<id>` reference to persist on the entity.
class MediaUploadService {
  MediaUploadService({
    required this.apiClient,
    Dio? storageDio,
    this.apiBaseUrl,
    this.maxUploadBytes = 10 * 1024 * 1024,
    this.optimizer = const ImageOptimizer(),
  }) : _storageDio = storageDio ?? _createStorageDio() {
    _storageDio.interceptors.removeImplyContentTypeInterceptor();
  }

  static Dio _createStorageDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 45),
        receiveTimeout: const Duration(seconds: 20),
        followRedirects: false,
      ),
    );
    dio.interceptors.removeImplyContentTypeInterceptor();
    return dio;
  }

  static const Set<String> supportedMimeTypes = {
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
  };

  static const Set<String> supportedAudioMimeTypes = {
    'audio/mp4',
    'audio/m4a',
    'audio/aac',
    'audio/mpeg',
    'audio/ogg',
    'audio/webm',
  };

  static const int maxAudioUploadBytes = 5 * 1024 * 1024;

  final ApiClient apiClient;
  final Dio _storageDio;
  final String? apiBaseUrl;
  final int maxUploadBytes;
  final ImageOptimizer optimizer;
  final _progress = ValueNotifier<MediaUploadProgress?>(null);
  ValueListenable<MediaUploadProgress?> get progress => _progress;
  final _operations = <Object, MediaUploadProgress>{};

  void _setProgress(
    Object operation,
    MediaUploadStage stage, [
    double? fraction,
  ]) {
    _operations[operation] = (stage: stage, fraction: fraction);
    _progress.value = _operations.values.last;
  }

  /// Uploads [path] and returns the media reference to send on create/update.
  ///
  /// Pass [mediaId] to re-issue a fresh URL for a still-pending intent (e.g.
  /// after a presigned-URL expiry). Pass [entityId] when the group/outing row
  /// already exists; covers uploaded before creation omit it.
  Future<UploadedMedia> uploadLocalImage({
    required String path,
    required MediaPurpose purpose,
    String? entityId,
    String? mediaId,
  }) async {
    final operation = Object();
    String? assetId = mediaId;
    var confirmed = false;
    var cleanupOnFailure = true;
    try {
      _setProgress(operation, MediaUploadStage.compressing);
      final optimized = await optimizer.optimize(
        path,
        maxBytes: maxUploadBytes,
      );
      final bytes = optimized.bytes;
      final mimeType = optimized.mimeType;
      _setProgress(operation, MediaUploadStage.uploading, 0);
      final intent = await _requestUploadWithAuthRetry(
        purpose: purpose,
        mimeType: mimeType,
        fileSize: bytes.length,
        entityId: entityId,
        mediaId: mediaId,
      );
      assetId = intent.mediaId;
      final uploadUrl = _reachableStorageUrl(intent.uploadUrl);

      final uploadResponse = await _storageDio.put<void>(
        uploadUrl,
        data: bytes,
        onSendProgress: (sent, total) {
          _setProgress(
            operation,
            MediaUploadStage.uploading,
            total > 0 ? sent / total : null,
          );
        },
        options: Options(
          contentType: mimeType,
          headers: {
            Headers.contentTypeHeader: mimeType,
            Headers.contentLengthHeader: bytes.length,
          },
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      if (uploadResponse.statusCode == null ||
          uploadResponse.statusCode! < 200 ||
          uploadResponse.statusCode! >= 300) {
        throw MediaUploadException(
          'Storage rejected the upload',
          code: MediaUploadFailureCode.uploadFailed,
          statusCode: uploadResponse.statusCode,
        );
      }

      _setProgress(operation, MediaUploadStage.verifying);
      final confirmedAsset = await _confirmUploadWithAuthRetry(
        assetId,
        onTransientFailure: () => cleanupOnFailure = false,
      );
      confirmed = true;
      final visibility =
          MediaVisibility.parse(confirmedAsset['visibility']) ??
          MediaVisibility.private;
      return UploadedMedia(
        mediaId: assetId,
        reference: buildMediaReference(assetId),
        visibility: visibility,
      );
    } on MediaUploadException {
      rethrow;
    } on DioException catch (error) {
      throw _dioException(error);
    } catch (_) {
      throw const MediaUploadException('Image upload could not be completed');
    } finally {
      _operations.remove(operation);
      _progress.value = _operations.values.lastOrNull;
      // Orphan cleanup: a failed upload must not leave a pending row behind,
      // unless verification failed transiently after bytes reached storage.
      if (!confirmed && cleanupOnFailure && assetId != null) {
        await _bestEffortDelete(assetId);
      }
    }
  }

  /// Uploads a recorded voice note [path] for an outing chat and returns its
  /// stable `media://<id>` reference. Never deletes the caller's local file.
  Future<UploadedMedia> uploadLocalAudio({
    required String path,
    required String outingId,
    String mimeType = 'audio/mp4',
    String? traceId,
    void Function(MediaUploadProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!supportedAudioMimeTypes.contains(mimeType)) {
      throw const MediaUploadException(
        'Unsupported audio format',
        code: MediaUploadFailureCode.audioFileInvalid,
      );
    }
    final operation = Object();
    String? assetId;
    var confirmed = false;
    var cleanupOnFailure = true;
    void report(MediaUploadStage stage, [double? fraction]) {
      _setProgress(operation, stage, fraction);
      onProgress?.call((stage: stage, fraction: fraction));
    }

    try {
      final file = File(path);
      if (!await file.exists()) {
        throw const MediaUploadException(
          'Voice recording file is missing',
          code: MediaUploadFailureCode.audioFileInvalid,
        );
      }
      final fileSize = await file.length();
      if (fileSize <= 16 || fileSize > maxAudioUploadBytes) {
        throw const MediaUploadException(
          'Voice message is empty or exceeds the 5 MB limit',
          code: MediaUploadFailureCode.audioFileInvalid,
        );
      }
      final bytes = await _readAudioBytes(path);
      if (bytes.length <= 16 || bytes.length > maxAudioUploadBytes) {
        throw const MediaUploadException(
          'Voice message is empty or exceeds the 5 MB limit',
          code: MediaUploadFailureCode.audioFileInvalid,
        );
      }
      if (!hasValidAudioHeader(bytes, mimeType)) {
        throw const MediaUploadException(
          'Voice recording appears corrupted or does not match its format',
          code: MediaUploadFailureCode.audioFileInvalid,
        );
      }
      report(MediaUploadStage.uploading, 0);
      final intent = await _requestUploadWithAuthRetry(
        purpose: MediaPurpose.chat,
        mimeType: mimeType,
        fileSize: bytes.length,
        entityId: outingId,
      );
      assetId = intent.mediaId;
      final uploadUrl = _reachableStorageUrl(intent.uploadUrl);
      if (kDebugMode || kProfileMode) {
        debugPrint(
          '[VoiceNote] stage=upload_put traceId=${traceId ?? '-'} '
          'outingId=$outingId mediaId=$assetId fileBytes=${bytes.length} '
          'mimeType=$mimeType',
        );
      }
      final uploadResponse = await _storageDio.put<void>(
        uploadUrl,
        data: bytes,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          report(MediaUploadStage.uploading, total > 0 ? sent / total : null);
        },
        options: Options(
          contentType: mimeType,
          headers: {
            Headers.contentTypeHeader: mimeType,
            Headers.contentLengthHeader: bytes.length,
          },
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      if (uploadResponse.statusCode == null ||
          uploadResponse.statusCode! < 200 ||
          uploadResponse.statusCode! >= 300) {
        throw MediaUploadException(
          'Storage rejected the voice upload',
          code: MediaUploadFailureCode.uploadFailed,
          statusCode: uploadResponse.statusCode,
        );
      }
      report(MediaUploadStage.verifying);
      final confirmedAsset = await _confirmUploadWithAuthRetry(
        assetId,
        onTransientFailure: () => cleanupOnFailure = false,
      );
      confirmed = true;
      final visibility =
          MediaVisibility.parse(confirmedAsset['visibility']) ??
          MediaVisibility.private;
      return UploadedMedia(
        mediaId: assetId,
        reference: buildMediaReference(assetId),
        visibility: visibility,
      );
    } on MediaUploadException {
      rethrow;
    } on DioException catch (error) {
      throw _dioException(error, isAudio: true);
    } catch (_) {
      throw const MediaUploadException(
        'Voice upload could not be completed',
        code: MediaUploadFailureCode.uploadFailed,
      );
    } finally {
      _operations.remove(operation);
      _progress.value = _operations.values.lastOrNull;
      if (!confirmed && cleanupOnFailure && assetId != null) {
        await _bestEffortDelete(assetId);
      }
    }
  }

  static bool hasValidAudioHeader(Uint8List bytes, String mimeType) {
    switch (mimeType) {
      case 'audio/mp4':
      case 'audio/m4a':
        return bytes.length >= 12 &&
            bytes[4] == 0x66 &&
            bytes[5] == 0x74 &&
            bytes[6] == 0x79 &&
            bytes[7] == 0x70;
      case 'audio/aac':
        final hasAdts =
            bytes.length >= 4 && bytes[0] == 0xff && (bytes[1] & 0xf0) == 0xf0;
        final hasFtyp =
            bytes.length >= 12 &&
            bytes[4] == 0x66 &&
            bytes[5] == 0x74 &&
            bytes[6] == 0x79 &&
            bytes[7] == 0x70;
        return hasAdts || hasFtyp;
      case 'audio/ogg':
        return bytes.length >= 4 &&
            bytes[0] == 0x4f &&
            bytes[1] == 0x67 &&
            bytes[2] == 0x67 &&
            bytes[3] == 0x53;
      case 'audio/webm':
        return bytes.length >= 4 &&
            bytes[0] == 0x1a &&
            bytes[1] == 0x45 &&
            bytes[2] == 0xdf &&
            bytes[3] == 0xa3;
      case 'audio/mpeg':
        if (bytes.length < 4) return false;
        final isId3 = bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33;
        return isId3 || (bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0);
      default:
        return false;
    }
  }

  Future<Uint8List> _readAudioBytes(String path) => File(path).readAsBytes();

  /// Deletes an owned asset. Safe to call when replacing an image; failures
  /// are ignored because the backend cleanup job also reaps orphans.
  Future<void> deleteMediaReference(String? reference) async {
    final assetId = parseMediaId(reference);
    if (assetId == null) return;
    await _bestEffortDelete(assetId);
  }

  Future<_UploadIntent> _requestUploadWithAuthRetry({
    required MediaPurpose purpose,
    required String mimeType,
    required int fileSize,
    String? entityId,
    String? mediaId,
  }) async {
    try {
      return await _requestUpload(
        purpose: purpose,
        mimeType: mimeType,
        fileSize: fileSize,
        entityId: entityId,
        mediaId: mediaId,
      );
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      // AuthInterceptor already refreshed the Firebase token on the 401.
      // Safe to retry intent creation once with the refreshed session.
      return _requestUpload(
        purpose: purpose,
        mimeType: mimeType,
        fileSize: fileSize,
        entityId: entityId,
        mediaId: mediaId,
      );
    }
  }

  Future<_UploadIntent> _requestUpload({
    required MediaPurpose purpose,
    required String mimeType,
    required int fileSize,
    String? entityId,
    String? mediaId,
  }) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiConstants.mediaUploadUrl,
      data: {
        'purpose': purpose.name,
        'mime_type': mimeType,
        'file_size': fileSize,
        'entity_id': ?entityId,
        'media_id': ?mediaId,
      },
    );
    final data = apiPayload(response.data);
    final id = '${data['media_id'] ?? ''}';
    final url = '${data['upload_url'] ?? ''}';
    if (id.isEmpty || url.isEmpty) {
      throw const MediaUploadException(
        'Upload intent was incomplete',
        code: MediaUploadFailureCode.uploadFailed,
      );
    }
    return _UploadIntent(mediaId: id, uploadUrl: url);
  }

  Future<Map<String, dynamic>> _confirmUploadWithAuthRetry(
    String mediaId, {
    required VoidCallback onTransientFailure,
  }) async {
    try {
      return await _confirmUpload(mediaId);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        try {
          return await _confirmUpload(mediaId);
        } on DioException catch (retryError) {
          if (_isTransientFailure(retryError)) onTransientFailure();
          rethrow;
        }
      }
      if (_isTransientFailure(error)) onTransientFailure();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _confirmUpload(String mediaId) async {
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiConstants.mediaConfirm(mediaId),
    );
    return apiPayload(response.data);
  }

  bool _isTransientFailure(DioException error) {
    final status = error.response?.statusCode;
    return error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError ||
        status == 408 ||
        status == 429 ||
        status == 502 ||
        status == 503 ||
        status == 504;
  }

  Future<void> _bestEffortDelete(String mediaId) async {
    try {
      await apiClient.delete<Map<String, dynamic>>(
        ApiConstants.mediaDelete(mediaId),
      );
    } catch (_) {
      // Best effort only.
    }
  }

  /// The mock adapter advertises `http://localhost:3000/...`. On emulators a
  /// loopback host points at the device, so rewrite it to the API host (the
  /// real R2 endpoint is always reachable and never matches this case).
  String _reachableStorageUrl(String url) {
    final outbound = Uri.tryParse(url);
    final base = Uri.tryParse(apiBaseUrl ?? '');
    if (outbound == null || base == null || base.host.isEmpty) return url;
    const loopback = {'localhost', '127.0.0.1', '::1'};
    if (!loopback.contains(outbound.host) || loopback.contains(base.host)) {
      return url;
    }
    return outbound
        .replace(
          scheme: base.scheme,
          host: base.host,
          port: base.hasPort ? base.port : null,
        )
        .toString();
  }

  static String? mediaMimeTypeForPath(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return null;
    switch (path.substring(dot + 1).toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return null;
    }
  }

  static MediaUploadException _dioException(
    DioException error, {
    bool isAudio = false,
  }) {
    final kind = isAudio ? 'voice note' : 'image';
    if (error.type == DioExceptionType.cancel) {
      return MediaUploadException(
        isAudio ? 'Voice upload was cancelled.' : 'Upload was cancelled.',
        code: MediaUploadFailureCode.cancelled,
      );
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return MediaUploadException(
        isAudio
            ? 'Voice upload timed out. Check your connection and try again.'
            : 'Upload timed out. Check your connection and try again.',
        code: MediaUploadFailureCode.uploadTimeout,
      );
    }
    final status = error.response?.statusCode;
    if (status == 401) {
      return MediaUploadException(
        'Authentication failed. Please sign in again and retry.',
        code: MediaUploadFailureCode.authFailed,
        statusCode: 401,
      );
    }
    if (status == 403) {
      return MediaUploadException(
        'You do not have permission to upload this $kind',
        code: MediaUploadFailureCode.forbidden,
        statusCode: 403,
      );
    }
    if (status == 413) {
      return MediaUploadException(
        isAudio
            ? 'Voice note exceeds the 5 MB upload limit'
            : 'Selected image is too large',
        code: MediaUploadFailureCode.audioFileInvalid,
        statusCode: 413,
      );
    }
    if (status == 503) {
      return MediaUploadException(
        'Storage is temporarily unavailable. Please try again shortly.',
        code: MediaUploadFailureCode.storageUnavailable,
        statusCode: 503,
      );
    }
    if (status != null) {
      return MediaUploadException(
        isAudio ? 'Voice upload failed ($status)' : 'Upload failed ($status)',
        code: MediaUploadFailureCode.uploadFailed,
        statusCode: status,
      );
    }
    if (error.type == DioExceptionType.connectionError) {
      return MediaUploadException(
        isAudio
            ? 'Network unavailable while uploading voice note.'
            : 'Network unavailable while uploading.',
        code: MediaUploadFailureCode.networkFailed,
      );
    }
    return MediaUploadException(
      isAudio
          ? 'Voice upload failed. Check your connection and try again.'
          : 'Upload failed. Check your connection and try again.',
      code: MediaUploadFailureCode.uploadFailed,
    );
  }
}

class _UploadIntent {
  const _UploadIntent({required this.mediaId, required this.uploadUrl});

  final String mediaId;
  final String uploadUrl;
}
