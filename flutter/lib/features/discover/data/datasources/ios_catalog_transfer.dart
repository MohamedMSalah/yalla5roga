import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import 'catalog_snapshot.dart';
import 'ios_catalog_transfer_file.dart'
    if (dart.library.io) 'ios_catalog_transfer_file_io.dart';

const _channel = MethodChannel('yalla5roga/catalog_transfer');

String _artifactId(Uri uri, String digest, int length) =>
    sha256.convert(utf8.encode('$uri\n$digest\n$length')).toString();

/// Adapts an OS-managed HTTP response to the catalog worker's verified stream.
/// The worker remains responsible for checkpointing and archive validation.
Future<CatalogSnapshotResponse> fetchIosCatalogResponse(
  Uri url, {
  required int offset,
  required String? etag,
  required int expectedBytes,
  required String sha256,
  required CancelToken cancelToken,
  void Function(int bytes)? onProgress,
}) async {
  if (cancelToken.isCancelled) throw cancelToken.cancelError!;
  final artifact = _artifactId(url, sha256, expectedBytes);
  var pending = true;
  _channel.setMethodCallHandler((call) async {
    final data = call.arguments;
    if (call.method == 'progress' &&
        data is Map &&
        data['artifact'] == artifact &&
        data['offset'] == offset &&
        data['bytes'] is int &&
        !cancelToken.isCancelled) {
      onProgress?.call(data['bytes'] as int);
    }
  });
  final responseFuture = _channel.invokeMapMethod<String, Object?>('fetch', {
    'artifact': artifact,
    'url': url.toString(),
    'offset': offset,
    'expectedBytes': expectedBytes,
    'etag': etag,
  });
  cancelToken.whenCancel.then((_) async {
    if (pending) {
      await _channel.invokeMethod<void>('cancel', {
        'artifact': artifact,
        'offset': offset,
      });
    }
  }).ignore();
  try {
    final response = await responseFuture;
    if (cancelToken.isCancelled) throw cancelToken.cancelError!;
    if (response == null || response['status'] is! int) {
      throw const FormatException('Invalid iOS catalog response');
    }
    final path = response['path'] as String?;
    return (
      bytes: path == null
          ? const Stream<List<int>>.empty()
          : readIosCatalogTransfer(path, response['readOffset'] as int? ?? 0),
      status: response['status'] as int,
      contentLength: response['contentLength'] as int?,
      contentRange: response['contentRange'] as String?,
      etag: response['etag'] as String?,
    );
  } on PlatformException {
    if (cancelToken.isCancelled) throw cancelToken.cancelError!;
    rethrow;
  } finally {
    pending = false;
    _channel.setMethodCallHandler(null);
  }
}

Future<void> discardIosCatalogResponse(
  CatalogSnapshotDescriptor snapshot,
) async {
  try {
    await _channel.invokeMethod<void>(
      'discard',
      _artifactId(snapshot.uri, snapshot.sha256, snapshot.byteCount),
    );
  } on PlatformException {
    // Cleanup retries on the next artifact without affecting a verified archive.
  } on MissingPluginException {
    // The optional transport has no file to discard on this platform.
  }
}
