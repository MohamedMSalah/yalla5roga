part of 'discover_repository_impl.dart';

extension _DiscoverCatalogSync on DiscoverRepositoryImpl {
  Future<void> _syncCompactCatalog(
    PlacesLocalStore store,
    CatalogVersion head,
  ) async {
    if (await store.open() == null) return;
    var current = await store.compactState();
    final startState = current;
    bool currentAtHead(CompactCatalogState state) =>
        BigInt.parse(state.revision) >= BigInt.parse(head.revision!) &&
        (head.ratingPriorWeight == null ||
            state.weight == head.ratingPriorWeight);
    var installed = false;
    final timer = Stopwatch()..start();
    var changeCount = 0, pageCount = 0;
    try {
      final publication = head.publication;
      if (publication != null) {
        final target = publication.revision;
        if (target != null) {
          if (publication.generation != head.generation ||
              head.manifestUrl == null ||
              !RegExp(r'^[0-9]{1,20}$').hasMatch(target) ||
              BigInt.parse(target) > BigInt.parse(head.revision!)) {
            throw const FormatException('Invalid catalog publication metadata');
          }
          if (current?.generation == head.generation) {
            final comparison = BigInt.parse(current!.revision)
                .compareTo(BigInt.parse(target));
            if (comparison > 0 || (comparison == 0 && current.exact)) {
              await _pruneCommittedTransfers(store, current);
              return;
            }
          }
          final manifest = await _readManifest(head);
          await _advanceFromManifest(store, manifest, current);
          return;
        }
        if (!allowReplayBootstrap) return;
      }
      if (current != null &&
          current.generation == head.generation &&
          currentAtHead(current)) {
        await _pruneCommittedTransfers(store, current);
        return;
      }
      if (current != null &&
          current.generation == head.generation &&
          head.manifestUrl != null &&
          BigInt.parse(current.revision) < BigInt.parse(head.revision!)) {
        try {
          await _advanceFromCdn(store, head, current);
        } on FormatException {
          // An installed catalog can still advance through the existing API feed.
        } on ServerException catch (error) {
          if (error.statusCode != 404 && error.statusCode != 410) rethrow;
        }
        current = await store.compactState();
        if (current != null && currentAtHead(current)) return;
      }
      while (pageCount++ < 500) {
        _ensureCatalogRunning();
        if (current?.generation != head.generation) {
          if (head.manifestUrl == null && !allowReplayBootstrap) return;
          if (installed) {
            throw const FormatException(
              'Catalog generation changed during installation',
            );
          }
          await _bootstrapCompact(store, head);
          installed = true;
          current = await store.compactState();
          if (current == null) {
            throw const FormatException('Catalog installation did not commit');
          }
          if (currentAtHead(current)) return;
        }
        final previous = current!;
        final payload = await remote.compactCatalogChanges(previous.cursor);
        if (payload['generation'] != previous.generation) {
          // A newer version probe will name the recovery manifest for that generation.
          _nextVersionCheck = null;
          return;
        }
        if (payload['reset_required'] == true) {
          if (installed) {
            if (!allowReplayBootstrap) {
              throw const FormatException(
                'A newer recovery snapshot is unavailable',
              );
            }
            await _replayCompactBootstrap(store, head);
            return;
          }
          current = null;
          continue;
        }
        final changes = _compactRows(payload);
        final more = payload['has_more'] == true;
        final next = CompactCatalogState.fromWire(payload, exact: !more);
        if (next.cursor == previous.cursor) {
          if (more ||
              changes.isNotEmpty ||
              next.revision != previous.revision) {
            throw const FormatException('Catalog feed did not advance');
          }
          if (next.exact != previous.exact ||
              next.weight != previous.weight ||
              next.priorSum != previous.priorSum ||
              next.priorCount != previous.priorCount) {
            await store.applyCompactChanges(previous, next, const []);
          }
          return;
        }
        await store.applyCompactChanges(previous, next, changes);
        changeCount += changes.length;
        if (!more) return;
        current = next;
      }
      _nextVersionCheck = null;
    } finally {
      if (!identical(startState, await store.compactState())) {
        await _publishCompactCatalog();
      }
      if (pageCount > 0) {
        RequestDiagnostics.instance.recordDiscoverOperation(
          DiscoverOperation.deltaSync,
          timer.elapsed,
          items: changeCount,
        );
      }
    }
  }

  Future<void> _pruneCommittedTransfers(
    PlacesLocalStore store,
    CompactCatalogState current,
  ) => pruneCommittedCatalogTransfers(
    store.catalogStorageScope,
    current,
  ).catchError((_) {});

  Future<CatalogSnapshotManifest> _readManifest(CatalogVersion head) async {
    final uri = catalogHttpsUri(head.manifestUrl!);
    _ensureCatalogRunning();
    final manifest = CatalogSnapshotManifest.fromJson(
      await remote.catalogManifest(uri),
      manifestUri: uri,
      expectedGeneration: head.generation,
      headRevision: head.revision!,
    );
    final published = head.publication?.revision;
    if (published != null &&
        BigInt.parse(manifest.revision) < BigInt.parse(published)) {
      throw const FormatException('Catalog manifest is older than publication');
    }
    return manifest;
  }

  Future<void> _advanceFromCdn(
    PlacesLocalStore store,
    CatalogVersion head,
    CompactCatalogState current,
  ) async {
    final manifest = await _readManifest(head);
    if (BigInt.parse(manifest.revision) <= BigInt.parse(current.revision)) {
      return;
    }
    if (!current.exact && manifest.revision != head.revision) return;
    await _advanceFromManifest(store, manifest, current);
  }

  Future<void> _advanceFromManifest(
    PlacesLocalStore store,
    CatalogSnapshotManifest manifest,
    CompactCatalogState? current,
  ) async {
    final chain =
        current != null &&
            current.exact &&
            current.generation == manifest.generation
        ? manifest.deltaChain(current.revision)
        : const <CatalogSnapshotDelta>[];
    if (chain.isNotEmpty) {
      try {
        final timer = Stopwatch()..start();
        await retainCatalogDeltaTransfers(
          store.catalogStorageScope,
          chain.map((edge) => edge.file.sha256).toSet(),
        ).catchError((_) {});
        var next = current!;
        final changes = <Map<String, dynamic>>[];
        final artifacts = <CatalogPreparedArtifact>[];
        final totalBytes = chain.fold(
          0,
          (sum, edge) => sum + edge.file.byteCount,
        );
        const significantTransferBytes = 1024 * 1024;
        _replacementCatalog =
            _showCatalogDeltaProgress && totalBytes >= significantTransferBytes;
        var completedBytes = 0;
        for (final edge in chain) {
          final delta = await _readCdnDelta(
            store,
            manifest,
            edge,
            next,
            completedBytes: completedBytes,
            totalBytes: totalBytes,
          );
          completedBytes += edge.file.byteCount;
          next = delta.state;
          artifacts.add(delta.artifact);
          changes.addAll(delta.rows);
        }
        _ensureCatalogRunning();
        await store.applyCompactChanges(current, next, changes);
        for (final artifact in artifacts) {
          await artifact.discard().catchError((_) {});
        }
        RequestDiagnostics.instance.recordDiscoverOperation(
          DiscoverOperation.deltaSync,
          timer.elapsed,
          items: changes.length,
        );
        return;
      } on FormatException {
        // The archive can recover an unusable chain without advancing or
        // exposing any interim revision.
      } on ServerException catch (error) {
        if (error.statusCode != 404 && error.statusCode != 410) rethrow;
      }
    }
    await _installManifest(store, manifest);
    final installed = await store.compactState();
    if (installed != null) await _pruneCommittedTransfers(store, installed);
  }

  Future<
    ({
      CompactCatalogState state,
      CatalogPreparedArtifact artifact,
      List<Map<String, dynamic>> rows,
    })
  >
  _readCdnDelta(
    PlacesLocalStore store,
    CatalogSnapshotManifest manifest,
    CatalogSnapshotDelta edge,
    CompactCatalogState previous, {
    required int completedBytes,
    required int totalBytes,
  }) async {
    final report = _artifactProgress(
      edge.file,
      initial: false,
      replacement: _replacementCatalog,
      completedBytes: completedBytes,
      totalBytes: totalBytes,
    );
    final artifact = await _prepareArtifact(
      store,
      manifest.generation,
      edge.toRevision,
      edge.file,
      report,
      delta: true,
      deltaProgress: _showCatalogDeltaProgress
          ? (
              completedBytes: completedBytes,
              totalBytes: totalBytes,
              targetRevision: manifest.revision,
            )
          : null,
    );
    _ensureCatalogRunning();
    await artifact.checkpoint(CatalogArtifactPhase.decompressing);
    CompactCatalogState? next;
    var places = 0;
    final rows = <Map<String, dynamic>>[];
    final seen = <(Object?, Object?)>{};
    await for (final row in artifact.records()) {
      if (next == null) {
        next = CompactCatalogState.fromWire(row);
        if (row['from_revision'] != previous.revision ||
            next.generation != previous.generation ||
            next.revision != edge.toRevision) {
          throw const FormatException(
            'Catalog delta header disagrees with manifest',
          );
        }
        if (next.revision == manifest.revision) manifest.verify(next);
        continue;
      }
      if (rows.length >= edge.file.recordCount ||
          !seen.add((row['kind'], row['id']))) {
        throw const FormatException(
          'Invalid catalog delta record count or identity',
        );
      }
      if (row['kind'] == 'place' && row['record'] != null) {
        final record = row['record'];
        if (record is! Map ||
            !edge.file.governorateIds.contains(record['governorate_id'])) {
          throw const FormatException(
            'Catalog delta place is outside coverage',
          );
        }
        places++;
      }
      rows.add(row);
    }
    if (next == null ||
        rows.length != edge.file.recordCount ||
        places != edge.file.placeCount) {
      throw const FormatException('Incomplete catalog delta');
    }
    await artifact.checkpoint(CatalogArtifactPhase.applyingDelta);
    report(CatalogArtifactPhase.applyingDelta, edge.file.byteCount);
    return (state: next, artifact: artifact, rows: rows);
  }

  Future<void> _bootstrapCompact(
    PlacesLocalStore store,
    CatalogVersion head,
  ) async {
    final manifestUrl = head.manifestUrl;
    if (manifestUrl == null) {
      await _replayCompactBootstrap(store, head);
    } else {
      try {
        final manifest = await _readManifest(head);
        final installed = await store.compactState();
        if (installed != null &&
            !installed.exact &&
            installed.generation == manifest.generation &&
            manifest.revision != head.revision) {
          throw const FormatException(
            'A current recovery snapshot is unavailable',
          );
        }
        await _installManifest(store, manifest);
      } on ServerException catch (error) {
        if (!allowReplayBootstrap ||
            (error.statusCode != 404 && error.statusCode != 410)) {
          rethrow;
        }
        await _replayCompactBootstrap(store, head);
      }
    }
  }

  Future<void> _installManifest(
    PlacesLocalStore store,
    CatalogSnapshotManifest manifest,
  ) async {
    final initial = await store.compactState() == null;
    _replacementCatalog = !initial;
    final transfer = _artifactProgress(
      manifest.file,
      initial: initial,
      replacement: _replacementCatalog,
    );
    void report(CatalogInstallationPhase phase, int done, int total) {
      _reportInstallation(
        CatalogInstallationProgress(
          phase: phase,
          fraction: total == 0 ? null : done / total,
          initial: initial,
          replacement: _replacementCatalog,
        ),
      );
    }

    await _installFullSnapshot(store, manifest, transfer, report);
  }

  CatalogArtifactProgress _artifactProgress(
    CatalogSnapshotDescriptor file, {
    required bool initial,
    bool replacement = false,
    int completedBytes = 0,
    int? totalBytes,
  }) {
    final total = totalBytes ?? file.byteCount;
    final timer = Stopwatch()..start();
    var start = 0;
    var previous = -1;
    return (phase, bytes) {
      if (previous < 0 || bytes < previous) {
        start = bytes;
        timer.reset();
      }
      previous = bytes;
      final elapsed = timer.elapsedMilliseconds;
      final transferred = bytes - start;
      final downloading =
          phase == CatalogArtifactPhase.downloading ||
          phase == CatalogArtifactPhase.resumed;
      _reportInstallation(
        CatalogInstallationProgress(
          phase: switch (phase) {
            CatalogArtifactPhase.downloading =>
              CatalogInstallationPhase.downloading,
            CatalogArtifactPhase.resumed => CatalogInstallationPhase.resumed,
            CatalogArtifactPhase.downloaded =>
              CatalogInstallationPhase.downloaded,
            CatalogArtifactPhase.verifying =>
              CatalogInstallationPhase.verifying,
            CatalogArtifactPhase.decompressing =>
              CatalogInstallationPhase.decompressing,
            CatalogArtifactPhase.installing =>
              CatalogInstallationPhase.installing,
            CatalogArtifactPhase.indexing => CatalogInstallationPhase.indexing,
            CatalogArtifactPhase.validating =>
              CatalogInstallationPhase.validating,
            CatalogArtifactPhase.activating =>
              CatalogInstallationPhase.activating,
            CatalogArtifactPhase.applyingDelta =>
              CatalogInstallationPhase.applyingDelta,
            CatalogArtifactPhase.retryPending =>
              CatalogInstallationPhase.failed,
          },
          fraction: downloading ? (completedBytes + bytes) / total : null,
          downloadedBytes: completedBytes + bytes,
          totalBytes: total,
          eta:
              downloading &&
                  elapsed >= 2000 &&
                  transferred >= 64 * 1024 &&
                  bytes < file.byteCount
              ? Duration(
                  milliseconds:
                      ((total - completedBytes - bytes) * elapsed) ~/
                      transferred,
                )
              : null,
          initial: initial,
          replacement: replacement,
        ),
      );
    };
  }

  Future<CatalogPreparedArtifact> _prepareArtifact(
    PlacesLocalStore store,
    String generation,
    String revision,
    CatalogSnapshotDescriptor file,
    CatalogArtifactProgress report, {
    bool delta = false,
    CatalogDeltaProgress? deltaProgress,
  }) async {
    final cancelled = _catalogDownloadCancellation;
    final CatalogPreparedArtifact prepared;
    try {
      prepared = await prepareCatalogArtifact(
        file,
        (offset, etag, onProgress) => remote.catalogSnapshot(
          file.uri,
          offset,
          etag: etag,
          cancelled: cancelled,
          artifact: file,
          onProgress: onProgress,
        ),
        scope: store.catalogStorageScope,
        generation: generation,
        revision: revision,
        delta: delta,
        deltaProgress: deltaProgress,
        cancelled: cancelled,
        onProgress: report,
      );
    } on FormatException {
      await remote.discardCatalogTransport(file).catchError((_) {});
      rethrow;
    }
    await remote.discardCatalogTransport(file).catchError((_) {});
    return prepared;
  }

  Future<void> _installFullSnapshot(
    PlacesLocalStore store,
    CatalogSnapshotManifest manifest,
    CatalogArtifactProgress transfer,
    void Function(CatalogInstallationPhase, int, int) report,
  ) async {
    final download = Stopwatch()..start();
    final file = manifest.file;
    final artifact = await _prepareArtifact(
      store,
      manifest.generation,
      manifest.revision,
      file,
      transfer,
    );
    RequestDiagnostics.instance.recordDiscoverOperation(
      DiscoverOperation.snapshotDownload,
      download.elapsed,
      bytes: manifest.file.byteCount,
    );
    final import = Stopwatch()..start();
    late CompactCatalogState checkpoint;
    var headerRead = false;
    Stream<Map<String, dynamic>> records() async* {
      await for (final row in artifact.records()) {
        if (!headerRead) {
          checkpoint = CompactCatalogState.fromWire(row);
          manifest.verify(checkpoint);
          headerRead = true;
        } else {
          yield row;
        }
      }
      if (!headerRead) {
        throw const FormatException('Catalog snapshot has no header');
      }
    }

    await store.replaceCompactCatalog(
      records(),
      checkpoint: () => checkpoint,
      stagedIdentity: file.sha256,
      validateCheckpoint: manifest.verify,
      expectedRecords: manifest.file.recordCount,
      expectedPlaces: manifest.file.placeCount,
      expectedGovernorates: manifest.file.governorateIds,
      onPhase: (phase) async {
        _ensureCatalogRunning();
        await artifact.checkpoint(phase);
        transfer(phase, file.byteCount);
      },
      onStaged: (records) =>
          report(CatalogInstallationPhase.preparing, records, file.recordCount),
      onIndexed: (places) =>
          report(CatalogInstallationPhase.indexing, places, file.placeCount),
    );
    await artifact.discard().catchError((_) {});
    RequestDiagnostics.instance.recordDiscoverOperation(
      DiscoverOperation.snapshotImport,
      import.elapsed,
      items: manifest.file.placeCount,
    );
  }

  Future<void> _replayCompactBootstrap(
    PlacesLocalStore store,
    CatalogVersion head,
  ) async {
    CompactCatalogState? checkpoint;
    var pages = 0, records = 0;
    final timer = Stopwatch()..start();
    Stream<Map<String, dynamic>> download() async* {
      while (pages++ < 550) {
        final previous = checkpoint;
        final payload = await remote.compactCatalogChanges(previous?.cursor);
        final next = CompactCatalogState.fromWire(payload);
        if (payload['reset_required'] == true ||
            next.generation != head.generation ||
            next.cursor == previous?.cursor) {
          throw const FormatException('Catalog bootstrap cursor was reset');
        }
        final changes = _compactRows(payload);
        for (final row in changes) {
          records++;
          yield row;
        }
        checkpoint = next;
        if (payload['has_more'] != true) return;
      }
      throw const FormatException('Catalog bootstrap exceeded page limit');
    }

    await store.replaceCompactCatalog(
      download(),
      checkpoint: () => checkpoint!,
    );
    RequestDiagnostics.instance.recordDiscoverOperation(
      DiscoverOperation.snapshotImport,
      timer.elapsed,
      items: records,
    );
  }

  List<Map<String, dynamic>> _compactRows(Map<String, dynamic> payload) {
    final changes = payload['changes'];
    if (changes is! List ||
        changes.length > 500 ||
        payload['has_more'] is! bool) {
      throw const FormatException('Invalid catalog change page');
    }
    return changes.cast<Map<String, dynamic>>();
  }

  Future<void> _publishCompactCatalog() async {
    _catalogEpoch++;
    _invalidatePublicCaches();
    await remote.invalidateCachedCatalog().catchError((_) {});
    _changes.add(null);
  }
}
