import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'catalog_snapshot.dart';

Future<String> _catalogTransferDirectory(String scope) async =>
    '${(await getApplicationSupportDirectory()).path}/catalog-transfers/$scope';

Future<CatalogTransferCheckpoint?> readCatalogTransferCheckpoint(
  String scope, {
  bool includeDeltas = false,
}) async {
  try {
    final directory = Directory(await _catalogTransferDirectory(scope));
    final full = await _readTransferJournal('${directory.path}/full');
    if (!includeDeltas || !await directory.exists()) return full?.checkpoint;
    var latest = full;
    final deltaFile = RegExp(r'^delta(?:-[0-9a-f]{64})?\.json$');
    await for (final item in directory.list(followLinks: false)) {
      if (item is! File || !deltaFile.hasMatch(item.uri.pathSegments.last))
        continue;
      final candidate = await _readTransferJournal(
        item.path.substring(0, item.path.length - '.json'.length),
        delta: true,
      );
      if (candidate != null &&
          (latest == null || candidate.savedAt.isAfter(latest.savedAt))) {
        latest = candidate;
      }
    }
    return latest?.checkpoint;
  } on Exception {
    // A missing support directory or unreadable journal must allow a fresh sync.
    return null;
  }
}

Future<({CatalogTransferCheckpoint checkpoint, DateTime savedAt})?>
_readTransferJournal(String path, {bool delta = false}) async {
  try {
    final checkpoint =
        jsonDecode(await File('$path.json').readAsString()) as Map;
    final bytes = checkpoint['bytes'] as int;
    final total = checkpoint['total'] as int;
    final generation = checkpoint['generation'] as String;
    final revision = checkpoint['revision'] as String;
    if (checkpoint['schema'] != 1 ||
        generation.isEmpty ||
        !RegExp(r'^[0-9]{1,20}$').hasMatch(revision) ||
        bytes < 0 ||
        total <= 0 ||
        bytes > total ||
        total > CatalogSnapshotDescriptor.maxCompressedBytes ||
        (bytes > 0 && await File('$path.partial').length() < bytes)) {
      return null;
    }
    final savedAt =
        DateTime.tryParse(checkpoint['last_checkpoint']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    if (!delta) {
      return (
        checkpoint: (
          bytes: bytes,
          total: total,
          generation: generation,
          revision: revision,
        ),
        savedAt: savedAt,
      );
    }
    final chain = checkpoint['delta_progress'];
    if (chain is! Map ||
        chain['completed_bytes'] is! int ||
        chain['total_bytes'] is! int) {
      return null;
    }
    final completedBytes = chain['completed_bytes'] as int;
    final totalBytes = chain['total_bytes'] as int;
    final target = chain['target_revision'] as String;
    if (completedBytes < 0 ||
        completedBytes + total > totalBytes ||
        !RegExp(r'^[0-9]{1,20}$').hasMatch(target) ||
        BigInt.parse(target) < BigInt.parse(revision)) {
      return null;
    }
    return (
      checkpoint: (
        bytes: completedBytes + bytes,
        total: totalBytes,
        generation: generation,
        revision: target,
      ),
      savedAt: savedAt,
    );
  } on Exception {
    return null;
  } on TypeError {
    return null;
  }
}

Future<void> pruneCommittedCatalogTransfers(
  String scope,
  CompactCatalogState state,
) async {
  final directory = Directory(await _catalogTransferDirectory(scope));
  if (!await directory.exists()) return;
  final journals = RegExp(r'^(?:full|delta(?:-[0-9a-f]{64})?)\.json$');
  await for (final journal in directory.list(followLinks: false)) {
    if (journal is! File || !journals.hasMatch(journal.uri.pathSegments.last)) {
      continue;
    }
    final data = jsonDecode(await journal.readAsString()) as Map;
    final revision = BigInt.tryParse(data['revision']?.toString() ?? '');
    if (data['generation'] != state.generation ||
        revision == null ||
        revision > BigInt.parse(state.revision)) {
      continue;
    }
    final path = journal.path.substring(
      0,
      journal.path.length - '.json'.length,
    );
    for (final file in [File('$path.partial'), File('$path.next'), journal]) {
      if (await file.exists()) await file.delete();
    }
  }
}

Future<void> retainCatalogDeltaTransfers(
  String scope,
  Set<String> digests,
) async {
  final directory = Directory(await _catalogTransferDirectory(scope));
  if (!await directory.exists()) return;
  final filenames = RegExp(r'^delta-([0-9a-f]{64})\.(?:json|partial|next)$');
  await for (final file in directory.list(followLinks: false)) {
    if (file is! File) continue;
    final digest = filenames.firstMatch(file.uri.pathSegments.last)?.group(1);
    if (digest != null && !digests.contains(digest)) await file.delete();
  }
}

Future<CatalogPreparedArtifact> prepareCatalogArtifact(
  CatalogSnapshotDescriptor snapshot,
  CatalogArtifactFetch fetch, {
  required String scope,
  required String generation,
  required String revision,
  bool delta = false,
  CatalogDeltaProgress? deltaProgress,
  String? cacheDirectory,
  Future<void>? cancelled,
  CatalogArtifactProgress? onProgress,
}) async {
  final directory = Directory(
    cacheDirectory ?? await _catalogTransferDirectory(scope),
  );
  try {
    await directory.create(recursive: true);
    var lane = 'full';
    if (delta) {
      final legacy = File('${directory.path}/delta.json');
      lane =
          await _readMatchingCheckpoint(
                legacy,
                snapshot,
                generation,
                revision,
              ) !=
              null
          ? 'delta'
          : 'delta-${snapshot.sha256}';
    }
    final artifact = _CatalogArtifact(
      '${directory.path}/$lane',
      snapshot,
      generation: generation,
      revision: revision,
      deltaProgress: deltaProgress,
    );
    await artifact.restore();
    try {
      await artifact.download(fetch, cancelled, onProgress);
      return artifact;
    } catch (error) {
      if (error is! CatalogTransferCancelled &&
          (error is! FileSystemException || !_diskFull(error))) {
        await artifact.retry();
      }
      rethrow;
    }
  } on FileSystemException catch (error) {
    if (_diskFull(error)) throw const CatalogStorageFull();
    rethrow;
  }
}

Future<Map?> _readMatchingCheckpoint(
  File journal,
  CatalogSnapshotDescriptor snapshot,
  String generation,
  String revision,
) async {
  if (!await journal.exists()) return null;
  final Object? data;
  try {
    data = jsonDecode(await journal.readAsString());
  } on FormatException {
    return null;
  }
  if (data is! Map ||
      data['schema'] != 1 ||
      data['url'] != snapshot.uri.toString() ||
      data['generation'] != generation ||
      data['revision'] != revision ||
      data['sha256'] != snapshot.sha256 ||
      data['total'] != snapshot.byteCount) {
    return null;
  }
  return data;
}

bool _diskFull(FileSystemException error) =>
    const {28, 39, 112}.contains(error.osError?.errorCode);

class _CatalogArtifact implements CatalogPreparedArtifact {
  _CatalogArtifact(
    String path,
    this.snapshot, {
    required this.generation,
    required this.revision,
    this.deltaProgress,
  }) : partial = File('$path.partial'),
       journal = File('$path.json'),
       journalNext = File('$path.next');

  final File partial, journal, journalNext;
  final CatalogSnapshotDescriptor snapshot;
  final String generation, revision;
  final CatalogDeltaProgress? deltaProgress;
  final _segments = <(int, String)>[];
  int _offset = 0;
  int _attempts = 0;
  String? _etag;

  Future<void> restore() async {
    if (await journalNext.exists()) await journalNext.delete();
    if (!await journal.exists() || !await partial.exists()) {
      await discard();
      return;
    }
    try {
      final data = await _readMatchingCheckpoint(
        journal,
        snapshot,
        generation,
        revision,
      );
      if (data == null) {
        await discard();
        return;
      }
      final length = await partial.length();
      final segments = (data['segments'] as List).map((entry) {
        final pair = entry as List;
        return (pair[0] as int, pair[1] as String);
      }).toList();
      final bytes = data['bytes'] as int;
      if (bytes < 0 ||
          bytes > snapshot.byteCount ||
          length < bytes ||
          (segments.lastOrNull?.$1 ?? 0) != bytes) {
        throw const FormatException('Invalid partial catalog checkpoint');
      }
      if (bytes < snapshot.byteCount &&
          !await _verifySegments(partial.path, segments)) {
        throw const FormatException('Partial catalog was modified');
      }
      if (length > bytes) {
        final output = await partial.open(mode: FileMode.append);
        try {
          await output.truncate(bytes);
          await output.flush();
        } finally {
          await output.close();
        }
      }
      _segments.addAll(segments);
      _offset = bytes;
      _etag = _strongEtag(data['etag'] as String?);
      _attempts = data['attempts'] as int;
    } on FormatException {
      await discard();
    } on TypeError {
      await discard();
    } on RangeError {
      await discard();
    }
  }

  Future<void> download(
    CatalogArtifactFetch fetch,
    Future<void>? cancelled,
    CatalogArtifactProgress? onProgress,
  ) async {
    var stopped = false;
    unawaited(cancelled?.then((_) => stopped = true));
    void checkCancelled() {
      if (stopped) throw const CatalogTransferCancelled();
    }

    checkCancelled();
    final initialOffset = _offset;
    if (_offset < snapshot.byteCount) {
      onProgress?.call(
        _offset > 0
            ? CatalogArtifactPhase.resumed
            : CatalogArtifactPhase.downloading,
        _offset,
      );
      var reported = _offset;

      Future<CatalogSnapshotResponse> request() async {
        final start = _offset;
        final response = await fetch(start, _etag, (responseBytes) {
          final bytes = (start + responseBytes).clamp(0, snapshot.byteCount);
          if (!stopped && bytes > reported) {
            reported = bytes;
            onProgress?.call(CatalogArtifactPhase.downloading, bytes);
          }
        });
        if (stopped) {
          await _cancelBody(response);
          checkCancelled();
        }
        return response;
      }

      var response = await request();
      if (_offset > 0) {
        if (response.status == 200) {
          await discard();
          reported = 0;
          onProgress?.call(CatalogArtifactPhase.downloading, 0);
        } else if (!_validResponse(response)) {
          await _cancelBody(response);
          await discard();
          reported = 0;
          onProgress?.call(CatalogArtifactPhase.downloading, 0);
          response = await request();
        }
      }
      if (!_validResponse(response)) {
        await _cancelBody(response);
        throw const FormatException('Invalid catalog download range');
      }
      _etag = _strongEtag(response.etag);
      final iterator = StreamIterator(
        response.bytes.timeout(const Duration(seconds: 45)),
      );
      unawaited(cancelled?.then((_) => iterator.cancel()).catchError((_) {}));
      RandomAccessFile? output;
      var written = _offset;
      final clock = Stopwatch()..start();
      Future<void> save() async {
        final file = output;
        if (file == null || written == _offset) return;
        await file.flush();
        await file.close();
        output = null;
        final stable = _segments.length < 2
            ? 0
            : _segments[_segments.length - 2].$1;
        final coalesce = _segments.isNotEmpty && written - stable <= 64 * 1024;
        final digest = await sha256
            .bind(partial.openRead(coalesce ? stable : _offset, written))
            .single;
        if (coalesce) _segments.removeLast();
        _segments.add((written, digest.toString()));
        _offset = written;
        await checkpoint(CatalogArtifactPhase.downloading);
        clock.reset();
      }

      try {
        await checkpoint(CatalogArtifactPhase.downloading);
        var next = iterator.moveNext();
        while (true) {
          if (written > _offset) {
            final advanced = await _pollDownload(next, clock.elapsed);
            if (advanced == null) {
              await save();
              continue;
            }
            if (!advanced) break;
          } else if (!await next) {
            break;
          }
          checkCancelled();
          final bytes = iterator.current;
          if (written + bytes.length > snapshot.byteCount) {
            throw const FormatException(
              'Catalog download exceeds manifest size',
            );
          }
          final file = output ??= await partial.open(
            mode: written == 0 ? FileMode.write : FileMode.append,
          );
          await file.writeFrom(bytes);
          written += bytes.length;
          if (written > reported) {
            reported = written;
            onProgress?.call(CatalogArtifactPhase.downloading, written);
          }
          if (written - _offset >= 256 * 1024 ||
              clock.elapsedMilliseconds >= 1000) {
            await save();
          }
          next = iterator.moveNext();
        }
        checkCancelled();
      } finally {
        try {
          await iterator.cancel();
          await save();
        } finally {
          await output?.close();
        }
      }
    }
    checkCancelled();
    if (_offset != snapshot.byteCount) {
      throw const CatalogTransferInterrupted();
    }
    if (initialOffset != _offset) {
      await checkpoint(CatalogArtifactPhase.downloaded);
      onProgress?.call(CatalogArtifactPhase.downloaded, _offset);
    }
    await checkpoint(CatalogArtifactPhase.verifying);
    onProgress?.call(CatalogArtifactPhase.verifying, _offset);
    final digest = await _fileSha256(partial.path);
    checkCancelled();
    if (digest != snapshot.sha256) {
      await discard();
      throw const FormatException('Catalog checksum mismatch');
    }
  }

  bool _validResponse(CatalogSnapshotResponse response) {
    if (response.contentLength != null &&
        response.contentLength != snapshot.byteCount - _offset) {
      return false;
    }
    if (_offset == 0 && response.status == 200) return true;
    return response.status == 206 &&
        response.contentRange ==
            'bytes $_offset-${snapshot.byteCount - 1}/${snapshot.byteCount}' &&
        (_etag == null || _etag == _strongEtag(response.etag));
  }

  @override
  Future<void> checkpoint(CatalogArtifactPhase phase) async {
    try {
      await journalNext.writeAsString(
        jsonEncode({
          'schema': 1,
          'generation': generation,
          'revision': revision,
          'url': snapshot.uri.toString(),
          'file': partial.uri.pathSegments.last,
          'sha256': snapshot.sha256,
          'total': snapshot.byteCount,
          'bytes': _offset,
          if (deltaProgress case final progress?)
            'delta_progress': {
              'completed_bytes': progress.completedBytes,
              'total_bytes': progress.totalBytes,
              'target_revision': progress.targetRevision,
            },
          'etag': _etag,
          'segments': [
            for (final (end, sha) in _segments) [end, sha],
          ],
          'phase': phase.name,
          'attempts': _attempts,
          'last_checkpoint': DateTime.now().toUtc().toIso8601String(),
        }),
        flush: true,
      );
      for (var attempt = 0; ; attempt++) {
        try {
          await journalNext.rename(journal.path);
          break;
        } on FileSystemException catch (error) {
          // A reader can temporarily hold the old journal open on Windows.
          // Keep that committed checkpoint available while retrying the rename.
          if (!Platform.isWindows ||
              attempt == 3 ||
              !const {5, 32, 33}.contains(error.osError?.errorCode)) {
            rethrow;
          }
          await Future<void>.delayed(
            Duration(milliseconds: 20 * (1 << attempt)),
          );
        }
      }
    } on FileSystemException catch (error) {
      if (_diskFull(error)) throw const CatalogStorageFull();
      rethrow;
    }
  }

  Future<void> retry() async {
    if (!await partial.exists()) return;
    _attempts++;
    await checkpoint(CatalogArtifactPhase.retryPending);
  }

  @override
  Future<void> discard() async {
    for (final file in [journalNext, journal, partial]) {
      if (await file.exists()) await file.delete();
    }
    _segments.clear();
    _offset = 0;
    _etag = null;
    _attempts = 0;
  }

  @override
  Stream<Map<String, dynamic>> records() async* {
    final output = ReceivePort();
    Isolate? worker;
    try {
      worker = await Isolate.spawn(
        _readRecords,
        (partial.path, output.sendPort),
        onError: output.sendPort,
        onExit: output.sendPort,
      );
      late SendPort commands;
      await for (final message in output) {
        if (message is SendPort) {
          commands = message;
        } else if (message is List<Map<String, dynamic>>) {
          for (final record in message) {
            yield record;
          }
          commands.send(true);
        } else if (message == true) {
          return;
        } else {
          throw const FormatException(
            'Catalog decompression or record decoding failed',
          );
        }
      }
    } finally {
      worker?.kill();
      output.close();
    }
  }
}

Future<bool?> _pollDownload(Future<bool> incoming, Duration elapsed) async {
  final checkpoint = Completer<bool?>();
  final timer = Timer(
    Duration(milliseconds: (1000 - elapsed.inMilliseconds).clamp(0, 1000)),
    () => checkpoint.complete(),
  );
  try {
    return await Future.any([incoming, checkpoint.future]);
  } finally {
    timer.cancel();
  }
}

String? _strongEtag(String? value) =>
    value != null && value.startsWith('"') && value.endsWith('"')
    ? value
    : null;

Future<void> _cancelBody(CatalogSnapshotResponse response) =>
    response.bytes.listen((_) {}).cancel();

Future<String> _fileSha256(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).single).toString(),
);

Future<bool> _verifySegments(String path, List<(int, String)> segments) =>
    Isolate.run(() => _validSegments(path, segments));

Future<bool> _validSegments(String path, List<(int, String)> segments) async {
  final file = File(path);
  var start = 0;
  for (final (end, digest) in segments) {
    if (end <= start ||
        (await sha256.bind(file.openRead(start, end)).single).toString() !=
            digest) {
      return false;
    }
    start = end;
  }
  return true;
}

Future<void> _readRecords((String, SendPort) input) async {
  final (path, receiver) = input;
  final commands = ReceivePort();
  final requests = StreamIterator(commands);
  receiver.send(commands.sendPort);
  try {
    var batch = <Map<String, dynamic>>[];
    await for (final line in _boundedLines(File(path))) {
      batch.add(decodeCatalogLine(line));
      if (batch.length < 128) continue;
      receiver.send(batch);
      if (!await requests.moveNext()) return;
      batch = <Map<String, dynamic>>[];
    }
    if (batch.isNotEmpty) receiver.send(batch);
    receiver.send(true);
  } finally {
    commands.close();
    await requests.cancel();
  }
}

Stream<String> _boundedLines(File file) {
  var expanded = 0;
  var lineBytes = 0;
  Stream<List<int>> bound(Stream<List<int>> bytes) async* {
    await for (final chunk in bytes) {
      expanded += chunk.length;
      if (expanded > CatalogSnapshotDescriptor.maxExpandedBytes) {
        throw const FormatException('Expanded catalog exceeds size limit');
      }
      for (final byte in chunk) {
        lineBytes = byte == 10 ? 0 : lineBytes + 1;
        if (lineBytes > CatalogSnapshotDescriptor.maxLineLength) {
          throw const FormatException('Catalog record exceeds size limit');
        }
      }
      yield chunk;
    }
  }

  // Feed the gzip decoder small compressed chunks. A highly compressible input
  // should never inflate the entire expanded size in a single decoder call.
  Stream<List<int>> chunks() async* {
    await for (final chunk in file.openRead()) {
      for (var offset = 0; offset < chunk.length; offset += 1024) {
        final end = (offset + 1024).clamp(0, chunk.length);
        yield chunk.sublist(offset, end);
      }
    }
  }

  return bound(gzip.decoder.bind(chunks()))
      .transform(utf8.decoder)
      .transform(const LineSplitter());
}
