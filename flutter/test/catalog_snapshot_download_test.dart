import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot_download_io.dart';

Future<void> _stalledTransfer(
  (String, CatalogSnapshotDescriptor, List<int>) args,
) async {
  final (path, file, prefix) = args;
  final body = StreamController<List<int>>()..add(prefix);
  await prepareCatalogArtifact(
    file,
    (_, _, _) async => (
      bytes: body.stream,
      contentLength: file.byteCount,
      status: 200,
      contentRange: null,
      etag: '"original"',
    ),
    scope: 'test',
    generation: 'g1',
    revision: '4',
    cacheDirectory: path,
  );
}

void main() {
  final origin = Uri.parse('https://catalog.example/manifest.json');
  final records = [
    {'schema_version': 1},
    {'kind': 'place'},
  ];
  final bytes = gzip.encode(
    utf8.encode('${records.map(jsonEncode).join('\n')}\n'),
  );
  const version = '4';
  const generation = 'g1';
  const recordRecoveryMetrics = bool.fromEnvironment(
    'DISCOVER_RECOVERY_METRICS',
  );

  CatalogSnapshotDescriptor descriptor({
    String? hash,
    String url = 'catalog.1.ndjson.gz',
  }) => CatalogSnapshotDescriptor.fromJson({
    'url': url,
    'record_count': 1,
    'place_count': 1,
    'byte_count': bytes.length,
    'compression': 'gzip',
    'sha256': hash ?? sha256.convert(bytes).toString(),
    'governorate_ids': ['giza'],
  }, origin);

  CatalogSnapshotResponse response({
    int offset = 0,
    int? end,
    int? status,
    String? range,
    String? etag = '"original"',
    Stream<List<int>>? body,
  }) => (
    bytes: body ?? Stream.value(bytes.sublist(offset, end)),
    contentLength: bytes.length - offset,
    status: status ?? (offset == 0 ? 200 : 206),
    contentRange:
        range ??
        (offset == 0
            ? null
            : 'bytes $offset-${bytes.length - 1}/${bytes.length}'),
    etag: etag,
  );

  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('catalog-range-');
    addTearDown(() => directory.delete(recursive: true));
  });

  Future<CatalogPreparedArtifact> prepare(
    CatalogArtifactFetch fetch, {
    CatalogSnapshotDescriptor? file,
    Future<void>? cancelled,
    CatalogArtifactProgress? onProgress,
    bool delta = false,
  }) => prepareCatalogArtifact(
    file ?? descriptor(),
    fetch,
    scope: 'test',
    generation: generation,
    revision: version,
    cacheDirectory: directory.path,
    cancelled: cancelled,
    onProgress: onProgress,
    delta: delta,
  );

  for (final percent in [10, 25, 50, 75, 99]) {
    test(
      'resumes a persisted $percent% checkpoint and reuses a completed file',
      () async {
        final cut = bytes.length * percent ~/ 100;
        await expectLater(
          prepare((offset, etag, progress) async {
            expect(offset, 0);
            return response(end: cut);
          }),
          throwsA(isA<CatalogTransferInterrupted>()),
        );
        final journal = jsonDecode(
          await File('${directory.path}/full.json').readAsString(),
        ) as Map;
        expect(journal['generation'], generation);
        expect(journal['revision'], version);
        expect(journal['etag'], '"original"');
        expect(journal['bytes'], cut);
        expect(journal['total'], bytes.length);
        expect(journal['phase'], 'retryPending');
        expect(journal['attempts'], 1);

        // A process may write bytes to disk before the next durable checkpoint.
        await File('${directory.path}/full.partial')
            .writeAsBytes([1, 2], mode: FileMode.append, flush: true);
        final received = <(CatalogArtifactPhase, int)>[];
        final recovery = Stopwatch()..start();
        final resumed = await prepare((offset, etag, progress) async {
          expect(offset, cut);
          expect(etag, '"original"');
          return response(offset: offset);
        }, onProgress: (phase, bytes) => received.add((phase, bytes)));
        expect(received.first, (CatalogArtifactPhase.resumed, cut));
        expect(await resumed.records().toList(), records);
        if (recordRecoveryMetrics) {
          // ignore: avoid_print
          print(
            jsonEncode({
              'target_percent': percent,
              'reused_bytes': cut,
              'new_bytes': bytes.length - cut,
              'verification_and_decode_ms': recovery.elapsedMicroseconds / 1000,
            }),
          );
        }

        final completed = await prepare(
          (_, _, _) async => fail('already downloaded'),
        );
        expect(await completed.records().toList(), records);
        await completed.discard();
        expect(await directory.list().toList(), isEmpty);
      },
    );
  }

  test(
    'a stalled body survives abrupt termination at a timed checkpoint',
    () async {
      final cut = bytes.length ~/ 2;
      final exited = ReceivePort();
      final worker = await Isolate.spawn(_stalledTransfer, (
        directory.path,
        descriptor(),
        bytes.take(cut).toList(),
      ), onExit: exited.sendPort);
      final saved = File('${directory.path}/full.json');
      final watch = Stopwatch()..start();
      var checkpointed = 0;
      try {
        while (watch.elapsed < const Duration(seconds: 5) &&
            checkpointed < cut) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          if (await saved.exists()) {
            final data = jsonDecode(await saved.readAsString()) as Map;
            checkpointed = data['bytes'] as int;
          }
        }
      } finally {
        worker.kill(priority: Isolate.immediate);
        await exited.first.timeout(const Duration(seconds: 5));
        exited.close();
      }
      expect(checkpointed, cut);
      final prepared = await prepare((offset, etag, _) async {
        expect(offset, cut);
        expect(etag, '"original"');
        return response(offset: offset);
      });
      expect(await prepared.records().toList(), records);
      await prepared.discard();
    },
  );

  test(
    'changing the artifact URL restarts without appending stale bytes',
    () async {
      await expectLater(
        prepare((_, _, _) async => response(end: bytes.length ~/ 2)),
        throwsA(isA<CatalogTransferInterrupted>()),
      );
      final prepared = await prepare((offset, etag, _) async {
        expect(offset, 0);
        expect(etag, isNull);
        return response();
      }, file: descriptor(url: 'replacement.ndjson.gz'));
      expect(await prepared.records().toList(), records);
    },
  );

  test('corruption of a durable partial file restarts safely', () async {
    await expectLater(
      prepare((_, _, _) async => response(end: bytes.length ~/ 2)),
      throwsA(isA<CatalogTransferInterrupted>()),
    );
    final corrupt = bytes.take(bytes.length ~/ 2).toList()..[2] ^= 1;
    await File('${directory.path}/full.partial')
        .writeAsBytes(corrupt, flush: true);
    final prepared = await prepare((offset, etag, _) async {
      expect(offset, 0);
      return response();
    });
    expect(await prepared.records().toList(), records);
  });

  for (final status in [200, 206, 416]) {
    test(
      'safely restarts an unsupported or stale range response ($status)',
      () async {
        final cut = bytes.length ~/ 2;
        await expectLater(
          prepare((_, _, _) async => response(end: cut)),
          throwsA(isA<CatalogTransferInterrupted>()),
        );
        final requests = <int>[];
        final prepared = await prepare((offset, etag, _) async {
          requests.add(offset);
          if (offset == 0 || status == 200) return response();
          return response(offset: offset, status: status, etag: '"changed"');
        });
        expect(requests, status == 200 ? [cut] : [cut, 0]);
        expect(await prepared.records().toList(), records);
      },
    );
  }

  test('an interrupted delta and full download have separate lanes', () async {
    final cut = bytes.length ~/ 2;
    await expectLater(
      prepare((_, _, _) async => response(end: cut), delta: true),
      throwsA(isA<CatalogTransferInterrupted>()),
    );
    final full = await prepare((offset, _, _) async {
      expect(offset, 0);
      return response();
    });
    await full.discard();
    final delta = await prepare((offset, _, _) async {
      expect(offset, cut);
      return response(offset: offset);
    }, delta: true);
    expect(await delta.records().toList(), records);
  });

  test(
    'a requested pause flushes the partial and stops the response stream',
    () async {
      final cancelled = Completer<void>();
      final stream = StreamController<List<int>>();
      final cut = bytes.length ~/ 2;
      stream.add(bytes.take(cut).toList());
      await expectLater(
        prepare(
          (_, _, _) async => response(body: stream.stream),
          cancelled: cancelled.future,
          onProgress: (_, written) {
            if (written == cut && !cancelled.isCompleted) cancelled.complete();
          },
        ),
        throwsA(isA<CatalogTransferCancelled>()),
      );
      await stream.close();
      final prepared = await prepare((offset, _, _) async {
        expect(offset, cut);
        return response(offset: offset);
      });
      expect(await prepared.records().toList(), records);
    },
  );

  test('rejects checksum mismatches before exposing catalog rows', () async {
    await expectLater(
      prepare(
        (_, _, _) async => response(),
        file: descriptor(hash: List.filled(64, '0').join()),
      ),
      throwsFormatException,
    );
    expect(await directory.list().toList(), isEmpty);
  });

  test('builds a contiguous CDN delta chain from an installed revision', () {
    Map<String, dynamic> file() => {
      'url': 'catalog.ndjson.gz',
      'record_count': 1,
      'place_count': 1,
      'byte_count': bytes.length,
      'compression': 'gzip',
      'sha256': sha256.convert(bytes).toString(),
      'governorate_ids': ['giza'],
    };
    final json = <String, dynamic>{
      'schema_version': 1,
      'generation': 'g1',
      'revision': '7',
      'cursor': 'cursor-7',
      'full': file(),
      'deltas': [
        {...file(), 'from_revision': '2', 'to_revision': '4'},
        {...file(), 'from_revision': '4', 'to_revision': '7'},
      ],
    };
    CatalogSnapshotManifest parse() => CatalogSnapshotManifest.fromJson(
      json,
      manifestUri: origin,
      expectedGeneration: 'g1',
      headRevision: '8',
    );
    expect(parse().deltaChain('2').map((delta) => delta.toRevision), [
      '4',
      '7',
    ]);
    expect(parse().deltaChain('3'), isEmpty);
    (json['deltas'] as List).last['from_revision'] = '5';
    expect(parse().deltaChain('2'), isEmpty);
    expect(parse().file.recordCount, 1);
  });
}
