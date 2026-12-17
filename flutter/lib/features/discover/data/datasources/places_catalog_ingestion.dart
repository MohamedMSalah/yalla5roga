part of 'places_local_store.dart';

extension CatalogIngestion on PlacesLocalStore {
  Future<CompactCatalogState?> compactState() async {
    await open();
    return _compactState;
  }

  Future<CatalogCoverage> catalogCoverage() async {
    final db = await open();
    final state = _compactState;
    final hasCatalog =
        state != null ||
        (db != null &&
            (await db.rawQuery(
              "SELECT 1 FROM catalog WHERE kind='place' AND data IS NOT NULL LIMIT 1",
            )).isNotEmpty);
    return (
      complete: state != null && _installedRegions == null,
      hasCatalog: hasCatalog,
      generation: state?.generation,
      revision: state?.revision,
    );
  }

  Future<int> catalogStorageBytes() async {
    final db = await open();
    if (db == null) throw StateError('Catalog storage unavailable');
    Future<int> measure(String sql) async =>
        Sqflite.firstIntValue(await db.rawQuery(sql))!;
    return (await measure('PRAGMA page_count') -
            await measure('PRAGMA freelist_count')) *
        await measure('PRAGMA page_size');
  }

  Future<void> enableRegions() async {
    final db = await open();
    if (db == null || _compactState != null || _installedRegions != null)
      return;
    await _saveRegions(db, const []);
    _installedRegions = const [];
  }

  Future<void> removeOfflineRegion(String? id) async {
    final db = await open();
    final selected = _installedRegions;
    if (db == null ||
        _compactState == null ||
        (id == null
            ? selected != null
            : selected?.any((r) => r.id == id) != true)) {
      throw StateError('No matching offline catalog');
    }
    final remaining = List<OfflineRegion>.unmodifiable(
      (selected ?? const <OfflineRegion>[]).where((r) => r.id != id),
    );
    await db.transaction((tx) async {
      await tx.delete('catalog_details');
      await tx.delete('coverage');
      await tx.execute('DROP TABLE IF EXISTS catalog_install');
      if (remaining.isEmpty) {
        await tx.delete('catalog');
        await tx.delete('compact_state');
      } else {
        await tx.delete(
          'catalog',
          where: "kind LIKE 'stage:%' OR kind='recommendations' OR (kind='place' AND governorate_id=?) OR (kind='governorate' AND id=?)",
          whereArgs: [id, id],
        );
        for (final area in await tx.query(
          'catalog',
          columns: ['id', 'data'],
          where: "kind='area' AND data IS NOT NULL",
        )) {
          if (_decodeRow(area)['governorate_id'] == id) {
            await tx.delete(
              'catalog',
              where: "kind='area' AND id=?",
              whereArgs: [area['id']],
            );
          }
        }
      }
      await _saveRegions(tx, remaining);
    });
    if (remaining.isEmpty) _compactState = null;
    _installedRegions = remaining;
    _taxonomy = null;
    _browseRatingRevision++;
  }

  /// Keep staging and its validated checkpoint in the same database. Every
  /// indexing batch is atomic and can be skipped after process termination.
  Future<void> replaceCompactCatalog(
    Stream<Map<String, dynamic>> changes, {
    required CompactCatalogState Function() checkpoint,
    String? stagedIdentity,
    List<OfflineRegion>? installedRegions,
    bool appendRegion = false,
    void Function(CompactCatalogState)? validateCheckpoint,
    int? expectedRecords,
    int? expectedPlaces,
    Set<String>? expectedGovernorates,
    Future<void> Function(CatalogArtifactPhase)? onPhase,
    void Function(int records)? onStaged,
    void Function(int places)? onIndexed,
  }) async {
    final db = await open();
    if (db == null) throw StateError('Catalog storage unavailable');
    if (_replacingCompactCatalog) {
      throw const FormatException('Catalog installation already in progress');
    }
    _replacingCompactCatalog = true;
    final previous = _compactState;
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS catalog_install (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          identity TEXT NOT NULL, previous_generation TEXT, previous_cursor TEXT,
          state TEXT NOT NULL, indexed INTEGER NOT NULL DEFAULT 0
        )
      ''');
      final saved = (await db.query('catalog_install')).firstOrNull;
      final resume =
          stagedIdentity != null &&
          saved?['identity'] == stagedIdentity &&
          saved?['previous_generation'] == previous?.generation &&
          saved?['previous_cursor'] == previous?.cursor;
      late final CompactCatalogState state;
      if (resume) {
        state = CompactCatalogState.fromSql(
          (jsonDecode(saved!['state'] as String) as Map)
              .cast<String, Object?>(),
        )!;
      } else {
        await _clearCatalogStage(db);
        await onPhase?.call(CatalogArtifactPhase.decompressing);
        state = await _stageCompactCatalog(
          db,
          changes,
          checkpoint: checkpoint,
          expectedRecords: expectedRecords,
          expectedPlaces: expectedPlaces,
          expectedGovernorates: expectedGovernorates,
          onPhase: onPhase,
          onStaged: onStaged,
        );
        if (stagedIdentity != null) {
          await db.insert('catalog_install', {
            'id': 1,
            'identity': stagedIdentity,
            'previous_generation': previous?.generation,
            'previous_cursor': previous?.cursor,
            'state': jsonEncode(state.toSql()),
          });
        }
      }

      validateCheckpoint?.call(state);
      if (previous != null &&
          previous.generation == state.generation &&
          BigInt.parse(previous.revision) > BigInt.parse(state.revision)) {
        throw const FormatException('Catalog snapshot is older than installed');
      }

      if (!resume || saved!['indexed'] != 1) {
        await onPhase?.call(CatalogArtifactPhase.indexing);
        final alreadyIndexed = await _stagedCount(db, indexed: true);
        await _indexSelection(
          db,
          await _readTaxonomy(db, staged: true),
          kind: 'stage:place',
          where: 'rowid NOT IN (SELECT place_row FROM catalog_index)',
          onIndexed: (places) => onIndexed?.call(alreadyIndexed + places),
        );
        if (stagedIdentity != null) {
          await db.update('catalog_install', {'indexed': 1});
        }
      }

      await onPhase?.call(CatalogArtifactPhase.validating);
      final places = await _stagedCount(db, placesOnly: true);
      if ((expectedPlaces != null && places != expectedPlaces) ||
          (expectedRecords != null &&
              await _stagedCount(db) != expectedRecords) ||
          await _stagedCount(db, indexed: true) != places) {
        throw const FormatException('Staged catalog or index is incomplete');
      }
      await onPhase?.call(CatalogArtifactPhase.activating);
      await db.transaction((tx) async {
        final committed = CompactCatalogState.fromSql(
          (await tx.query('compact_state')).firstOrNull,
        );
        if (committed?.cursor != previous?.cursor ||
            committed?.generation != previous?.generation) {
          throw const FormatException('Catalog installation was superseded');
        }
        if (appendRegion) {
          if (previous?.cursor != state.cursor ||
              previous?.generation != state.generation ||
              _installedRegions == null ||
              installedRegions == null) {
            throw const FormatException('Regional revisions disagree');
          }
          // Shared taxonomy can occur in multiple packs. A place ID must be unique.
          await tx.rawDelete(
            '''DELETE FROM catalog WHERE kind != 'place'
            AND EXISTS (SELECT 1 FROM catalog s WHERE s.kind='stage:' || catalog.kind AND s.id=catalog.id)''',
          );
        } else {
          await tx.delete('catalog', where: "kind NOT LIKE 'stage:%'");
        }
        await _saveRegions(tx, installedRegions);
        await tx.delete('coverage');
        await tx.rawUpdate(
          "UPDATE catalog SET kind=substr(kind, 7) WHERE kind LIKE 'stage:%'",
        );
        // A previously fetched detail can restore fields that the new
        // authoritative snapshot deliberately omitted.
        await tx.delete('catalog_details');
        await tx.insert(
          'compact_state',
          state.toSql(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await tx.delete('catalog_install');
      });
      _compactState = state;
      _installedRegions = installedRegions;
      if (appendRegion) _browseRatingRevision++;
      _taxonomy = null;
    } on FormatException {
      await _clearCatalogStage(db);
      rethrow;
    } on DatabaseException catch (error) {
      if (PlacesLocalStore._catalogDatabaseFull(error)) {
        throw const CatalogStorageFull();
      }
      rethrow;
    } finally {
      _replacingCompactCatalog = false;
    }
  }

  Future<void> _clearCatalogStage(Database db) => db.transaction((tx) async {
    await tx.delete('catalog_install');
    await tx.delete('catalog', where: "kind LIKE 'stage:%'");
  });

  Future<int> _stagedCount(
    Database db, {
    bool placesOnly = false,
    bool indexed = false,
  }) async => Sqflite.firstIntValue(
    await db.rawQuery(
      'SELECT count(*) FROM catalog WHERE '
      '${placesOnly || indexed ? "kind='stage:place'" : "kind LIKE 'stage:%'"}'
      '${indexed ? " AND rowid IN (SELECT place_row FROM catalog_index)" : ""}',
    ),
  )!;

  Future<CompactCatalogState> _stageCompactCatalog(
    Database db,
    Stream<Map<String, dynamic>> changes, {
    required CompactCatalogState Function() checkpoint,
    int? expectedRecords,
    int? expectedPlaces,
    Set<String>? expectedGovernorates,
    Future<void> Function(CatalogArtifactPhase)? onPhase,
    void Function(int records)? onStaged,
  }) async {
    var count = 0, places = 0;
    final pending = <Map<String, dynamic>>[];
    Future<void> stage() async {
      final encoded = await compute(_encodeCompactChanges, pending);
      pending.clear();
      final batch = db.batch();
      for (final row in encoded) {
        if (row['kind'] == 'place' && row['data'] != null) {
          if (expectedGovernorates != null &&
              !expectedGovernorates.contains(row['governorate_id'])) {
            throw const FormatException(
              'Place is outside the declared catalog coverage',
            );
          }
          places++;
        }
        if (expectedRecords != null && row['data'] == null) {
          throw const FormatException('Snapshot contained a revoked record');
        }
        final stagedKind = 'stage:${row['kind']}';
        if (row['data'] == null) {
          batch.delete(
            'catalog',
            where: 'kind=? AND id=?',
            whereArgs: [stagedKind, row['id']],
          );
        } else {
          batch.insert(
            'catalog',
            {...row, 'kind': stagedKind},
            conflictAlgorithm: expectedRecords == null && expectedPlaces == null
                ? ConflictAlgorithm.replace
                : ConflictAlgorithm.abort,
          );
        }
      }
      await batch.commit(noResult: true);
      onStaged?.call(count);
    }

    await for (final change in changes) {
      if (++count > 400000) {
        throw const FormatException('Catalog record limit exceeded');
      }
      if (count == 1) await onPhase?.call(CatalogArtifactPhase.installing);
      pending.add(change);
      if (pending.length == 640) await stage();
    }
    if (pending.isNotEmpty) await stage();
    if ((expectedRecords != null && count != expectedRecords) ||
        (expectedPlaces != null && places != expectedPlaces)) {
      throw const FormatException('Catalog record count mismatch');
    }
    return checkpoint();
  }

  /// Changes and their cursor commit together. An interruption can retry the same page.
  Future<void> applyCompactChanges(
    CompactCatalogState previous,
    CompactCatalogState state,
    List<Map<String, dynamic>> changes, {
    List<OfflineRegion>? installedRegions,
  }) async {
    final db = await open();
    if (db == null ||
        _compactState?.cursor != previous.cursor ||
        previous.generation != state.generation ||
        BigInt.parse(state.revision) < BigInt.parse(previous.revision)) {
      throw const FormatException(
        'Catalog update does not follow the current revision',
      );
    }
    final rows = await compute(_encodeCompactChanges, changes);
    try {
      await db.transaction((tx) async {
        final current = CompactCatalogState.fromSql(
          (await tx.query('compact_state')).firstOrNull,
        );
        if (current?.cursor != previous.cursor ||
            (_installedRegions == null) != (installedRegions == null)) {
          throw const FormatException('Catalog update was superseded');
        }
        if (installedRegions != null) await _saveRegions(tx, installedRegions);
        final batch = tx.batch();
        for (final row in rows) {
          if (row['kind'] == 'place') {
            batch.delete(
              'catalog_details',
              where: 'id=?',
              whereArgs: [row['id']],
            );
          }
          if (row['data'] == null) {
            batch.delete(
              'catalog',
              where: 'kind=? AND id=?',
              whereArgs: [row['kind'], row['id']],
            );
          } else {
            batch.insert(
              'catalog',
              row,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
        batch.delete('catalog', where: "kind='recommendations'");
        await batch.commit(noResult: true);

        if (installedRegions != null) {
          final counts = await tx.rawQuery(
            "SELECT governorate_id, count(*) AS n FROM catalog WHERE kind='place' GROUP BY governorate_id",
          );
          final actual = {
            for (final row in counts) row['governorate_id']: row['n'],
          };
          for (final region in installedRegions) {
            if ((actual.remove(region.id) ?? 0) != region.places)
              throw const FormatException('Regional count mismatch');
          }
          if (actual.isNotEmpty)
            throw const FormatException('Unexpected regional coverage');
        }
        final taxonomy = await _readTaxonomy(tx);
        await _reindexRecords(
          tx,
          rows
              .where((row) => row['kind'] == 'place' && row['data'] != null)
              .map((row) => row['id'] as String),
          taxonomy: taxonomy,
        );
        final changed = <String, Set<String>>{};
        for (final row in rows.where((row) => row['kind'] != 'place')) {
          changed
              .putIfAbsent(row['kind'] as String, () => {})
              .add(row['id'] as String);
        }
        for (final kind in changed.keys) {
          final ids = changed[kind]!.toList();
          for (var start = 0; start < ids.length; start += 500) {
            final args = ids.skip(start).take(500).toList();
            final match = 'IN (${_parameters(args.length)})';
            final predicate = switch (kind) {
              'vibe' =>
                'rowid IN (SELECT place_row FROM catalog_vibe WHERE term $match)',
              'category_group' =>
                'rowid IN (SELECT place_row FROM catalog_index WHERE category_group $match)',
              'brand' => 'brand $match',
              'category' => 'category $match',
              _ => '${kind}_id $match',
            };
            await _indexSelection(tx, taxonomy, where: predicate, args: args);
          }
        }
        await tx.insert(
          'compact_state',
          state.toSql(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    } on DatabaseException catch (error) {
      if (PlacesLocalStore._catalogDatabaseFull(error)) {
        throw const CatalogStorageFull();
      }
      rethrow;
    }
    _compactState = state;
    _installedRegions = installedRegions;
    _taxonomy = null;
  }
}

Future<void> _saveRegions(
  DatabaseExecutor db,
  List<OfflineRegion>? regions,
) async {
  if (regions == null) {
    await db.delete('catalog_regions');
    return;
  }
  await db.insert('catalog_regions', {
    'id': 1,
    'regions': jsonEncode([
      for (final r in regions)
        {
          'id': r.id,
          'en': r.nameEn,
          'ar': r.nameAr,
          'bytes': r.downloadBytes,
          'places': r.places,
        },
    ]),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}

List<OfflineRegion> _decodeRegions(String data) => List.unmodifiable([
  for (final row in jsonDecode(data) as List)
    (
      id: row['id'] as String,
      nameEn: row['en'] as String,
      nameAr: row['ar'] as String,
      downloadBytes: row['bytes'] as int,
      places: row['places'] as int,
    ),
]);

List<Map<String, Object?>> _encodeCompactChanges(
  List<Map<String, dynamic>> changes,
) => changes.map(_validatedCatalogRecord).toList();

Map<String, Object?> _validatedCatalogRecord(Map<String, dynamic> change) {
  final kind = change['kind'];
  final id = change['id'];
  final record = change['record'];
  if ((!_facetKinds.contains(kind) && kind != 'place') ||
      id is! String ||
      id.isEmpty ||
      id.length > 240 ||
      id.startsWith('private:') ||
      (record != null && (record is! Map || record['id'] != id))) {
    throw const FormatException('Invalid catalog record identity');
  }
  if (kind == 'place' && record is Map) {
    if (!_publicActive(record, allowTemporaryClosure: true)) {
      throw const FormatException('Catalog place must be publicly eligible');
    }
    final lat = record['latitude'], lng = record['longitude'];
    if (lat is! num ||
        lng is! num ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        (record['name'] is! String &&
            record['name_en'] is! String &&
            record['name_ar'] is! String)) {
      throw const FormatException('Invalid public place geometry or name');
    }
  }
  return _encodeChange(change, allowTemporaryClosure: true)..remove('terms');
}
