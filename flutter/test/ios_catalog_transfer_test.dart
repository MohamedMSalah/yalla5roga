import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/discover/data/datasources/ios_catalog_transfer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yalla5roga/catalog_transfer');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final url = Uri.https('cdn.example.test', 'catalog.gz');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'streams only the uncommitted part of a staged native response',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'catalog-response-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = await File('${directory.path}/response')
          .writeAsBytes([19, 20, 21, 22]);
      messenger.setMockMethodCallHandler(channel, (call) async {
        return {
          'status': 206,
          'path': file.path,
          'readOffset': 2,
          'contentLength': 2,
          'contentRange': 'bytes 2-3/4',
          'etag': '"version-1"',
        };
      });

      final response = await fetchIosCatalogResponse(
        url,
        offset: 2,
        etag: '"version-1"',
        expectedBytes: 4,
        sha256: 'a' * 64,
        cancelToken: CancelToken(),
      );

      expect(response.status, 206);
      expect(response.etag, '"version-1"');
      expect(response.contentRange, 'bytes 2-3/4');
      expect(await response.bytes.expand((chunk) => chunk).toList(), [21, 22]);
      expect(await file.exists(), true);
    },
  );

  test('cancellation waits for the background task to checkpoint', () async {
    final response = Completer<Object?>();
    final cancellation = Completer<MethodCall>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'fetch') return response.future;
      if (call.method == 'cancel') cancellation.complete(call);
      return null;
    });
    final token = CancelToken();
    final fetch = fetchIosCatalogResponse(
      url,
      offset: 8,
      etag: '"version-1"',
      expectedBytes: 100,
      sha256: 'a' * 64,
      cancelToken: token,
    );
    final failure = expectLater(
      fetch,
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );

    token.cancel();
    final cancel = await cancellation.future;
    expect((cancel.arguments as Map)['offset'], 8);
    response.completeError(PlatformException(code: 'catalog_canceled'));
    await failure;
  });
}
