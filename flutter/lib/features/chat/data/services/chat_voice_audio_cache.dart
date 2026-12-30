import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

/// Account-scoped LRU disk cache for downloaded private chat voice notes.
///
/// Keyed by `(uid, mediaAssetId)` so rotating signed URLs never trigger
/// redundant downloads and signing out wipes another user's cached audio.
class ChatVoiceAudioCache {
  ChatVoiceAudioCache({
    Dio? dio,
    Future<Directory> Function()? cacheDirectoryProvider,
    this.maxBytes = 50 * 1024 * 1024,
    this.maxFiles = 100,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
               followRedirects: true,
             ),
           ),
       _cacheDirectoryProvider = cacheDirectoryProvider ?? _defaultCacheRoot;

  /// Process-wide cache configured in `AppDependencies.create`.
  static ChatVoiceAudioCache? active;

  static const int _minValidAudioBytes = 17;
  static const int _maxSingleFileBytes = 10 * 1024 * 1024;

  final Dio _dio;
  final Future<Directory> Function() _cacheDirectoryProvider;
  final int maxBytes;
  final int maxFiles;
  final _inflight = <String, Future<File>>{};

  static Future<Directory> _defaultCacheRoot() async {
    final temp = await getTemporaryDirectory();
    return Directory('${temp.path}${Platform.pathSeparator}yalla_voice_cache');
  }

  static String _sanitize(String raw) =>
      raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  Future<Directory> _accountDir(String uid) async {
    final root = await _cacheDirectoryProvider();
    return Directory('${root.path}${Platform.pathSeparator}${_sanitize(uid)}');
  }

  Future<File> _fileFor(String uid, String assetId) async {
    final dir = await _accountDir(uid);
    return File(
      '${dir.path}${Platform.pathSeparator}${_sanitize(assetId)}.m4a',
    );
  }

  /// Returns the cached audio file if present and larger than 16 bytes,
  /// touching its modified timestamp for LRU eviction.
  Future<File?> getCached(String uid, String assetId) async {
    if (uid.trim().isEmpty || assetId.trim().isEmpty) return null;
    try {
      final file = await _fileFor(uid, assetId);
      if (!await file.exists()) return null;
      final size = await file.length();
      if (size < _minValidAudioBytes) {
        await _deleteQuietly(file);
        return null;
      }
      try {
        await file.setLastModified(DateTime.now());
      } catch (_) {
        // Non-fatal on filesystems with read-only metadata.
      }
      return file;
    } catch (_) {
      return null;
    }
  }

  /// Atomically copies a verified local recording into the account-scoped
  /// cache so the sender's raw temp file can be cleaned up safely.
  Future<File?> putLocalFile({
    required String uid,
    required String assetId,
    required String sourcePath,
  }) async {
    if (uid.trim().isEmpty || assetId.trim().isEmpty || sourcePath.isEmpty) {
      return null;
    }
    try {
      final source = File(sourcePath);
      if (!await source.exists()) return null;
      final size = await source.length();
      if (size < _minValidAudioBytes || size > _maxSingleFileBytes) {
        return null;
      }
      final dir = await _accountDir(uid);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final target = await _fileFor(uid, assetId);
      final tempFile = File(
        '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await source.copy(tempFile.path);
      if (await target.exists()) {
        await target.delete();
      }
      final saved = await tempFile.rename(target.path);
      await _evictIfNeeded(dir);
      return saved;
    } catch (_) {
      return null;
    }
  }

  /// Downloads [url] atomically into `<cache>/<uid>/<assetId>.m4a`,
  /// deduplicating concurrent requests for the same asset.
  Future<File> downloadAndCache({
    required String uid,
    required String assetId,
    required String url,
    Dio? dio,
  }) {
    final key = '$uid:$assetId';
    final existing = _inflight[key];
    if (existing != null) return existing;
    final work =
        _download(
          uid: uid,
          assetId: assetId,
          url: url,
          dio: dio ?? _dio,
        ).whenComplete(() {
          _inflight.remove(key);
        });
    _inflight[key] = work;
    return work;
  }

  Future<File> _download({
    required String uid,
    required String assetId,
    required String url,
    required Dio dio,
  }) async {
    final dir = await _accountDir(uid);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final target = await _fileFor(uid, assetId);
    final tempFile = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    IOSink? sink;
    try {
      final response = await dio.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 300,
        ),
      );
      if (response.statusCode == null ||
          response.statusCode! < 200 ||
          response.statusCode! >= 300 ||
          response.data == null) {
        throw DioException(
          requestOptions: response.requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
        );
      }
      sink = tempFile.openWrite();
      var written = 0;
      await for (final chunk in response.data!.stream) {
        written += chunk.length;
        if (written > _maxSingleFileBytes) {
          throw const FormatException('Voice note exceeds maximum cache size');
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (!await tempFile.exists() || written < _minValidAudioBytes) {
        throw const FormatException(
          'Downloaded voice note is empty or invalid',
        );
      }
      if (await target.exists()) {
        await target.delete();
      }
      final saved = await tempFile.rename(target.path);
      await _evictIfNeeded(dir);
      return saved;
    } catch (_) {
      await sink?.close();
      await _deleteQuietly(tempFile);
      rethrow;
    }
  }

  Future<void> _evictIfNeeded(Directory dir) async {
    try {
      if (!await dir.exists()) return;
      final entries = <({File file, int size, DateTime modified})>[];
      var totalBytes = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.m4a')) continue;
        final stat = await entity.stat();
        totalBytes += stat.size;
        entries.add((file: entity, size: stat.size, modified: stat.modified));
      }
      if (entries.length <= maxFiles && totalBytes <= maxBytes) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      var count = entries.length;
      for (final entry in entries) {
        if (count <= maxFiles && totalBytes <= maxBytes) break;
        await _deleteQuietly(entry.file);
        totalBytes -= entry.size;
        count -= 1;
      }
    } catch (_) {
      // Best-effort LRU pruning.
    }
  }

  /// Removes all cached private voice notes for [uid].
  Future<void> clearForAccount(String uid) async {
    try {
      final dir = await _accountDir(uid);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup on logout/account switch.
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Ignore cleanup errors.
    }
  }
}
