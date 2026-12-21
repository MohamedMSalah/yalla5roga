import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yalla_5roga/features/discover/data/datasources/local_catalog_search.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/viewport_region.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/place_reviews/data/models/place_rating_statistics_model.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_rating_statistics.dart';

part 'places_catalog_index.dart';
part 'places_catalog_query.dart';
part 'places_catalog_browse.dart';
part 'places_catalog_ingestion.dart';

typedef CatalogSyncState = ({
  String? generation,
  String? version,
  String? cursor,
});

/// Public data is scoped by backend origin. Private data also requires an owner.
class PlacesLocalStore {
  PlacesLocalStore(
    String origin, {
    this.freshness = const Duration(hours: 24),
    this.nearbyOnly = false,
    this.maxViewportRows = 50000,
    this.publicCacheBytes = 96 * 1024 * 1024,
    this.bufferFraction = .2,
    this.maxCoverageRegions = 2048,
    this.maxDetailRows = 2000,
    this.useIndexExtensions = true,
  }) : _name = sha256.convert(utf8.encode(origin)).toString();
  final Duration freshness;
  final bool nearbyOnly;
  final int maxViewportRows;
  final int publicCacheBytes;
  final double bufferFraction;
  final int maxCoverageRegions;
  final int maxDetailRows;
  final bool useIndexExtensions;
  final String _name;
  String get catalogStorageScope => _name;
  Future<Database?>? _opening;
  Future<CatalogSyncState?>? _checkpoint;
  CompactCatalogState? _compactState;
  List<OfflineRegion>? _installedRegions;
  List<OfflineRegion>? get installedRegions => _installedRegions;
  bool _replacingCompactCatalog = false;
  bool _useRTree = false;
  bool _useFts = false;
  Future<_CatalogTaxonomy>? _taxonomy;
  Future<bool>? _jsonAvailable;
  int _browseRatingRevision = 0;

  Future<Database?> open() => _opening ??= _open().then(
    (db) {
      if (db == null) _opening = null;
      return db;
    },
    onError: (Object error, StackTrace stack) {
      _opening = null;
      Error.throwWithStackTrace(error, stack);
    },
  );

  Future<({DateTime fetchedAt, List<Map<String, dynamic>> places})?>
  recommendations() async {
    final db = await open();
    if (db == null) return null;
    final result = await db.query(
      'catalog',
      columns: ['updated', 'data'],
      where: "kind = 'recommendations' AND id = 'home'",
    );
    final record = result.firstOrNull;
    if (record == null) return null;
    return (
      fetchedAt: DateTime.parse(record['updated'] as String),
      places: (jsonDecode(record['data'] as String) as List)
          .cast<Map<String, dynamic>>(),
    );
  }

  Future<void> storeRecommendations(List<Map<String, dynamic>> places) async {
    final db = await open();
    await db?.insert('catalog', {
      'kind': 'recommendations',
      'id': 'home',
      'updated': DateTime.now().toUtc().toIso8601String(),
      'data': jsonEncode(places),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> updateRatings(
    String placeId,
    PlaceRatingStatistics statistics,
  ) async {
    final db = await open();
    if (db == null) return;

    bool update(Map<String, dynamic> row) {
      if (row['id'] != placeId ||
          !statistics.isNewerThan(
            PlaceRatingStatisticsModel.tryFromJson(row['rating_statistics']),
          )) {
        return false;
      }
      row['rating_statistics'] = PlaceRatingStatisticsModel.toJson(statistics);
      return true;
    }

    var publicRatingChanged = false;
    // Patch cached public payloads in place so reopening offline preserves new counts.
    await db.transaction((tx) async {
      final place = (await tx.query(
        'catalog',
        columns: ['data'],
        where: "kind = 'place' AND id = ? AND data IS NOT NULL",
        whereArgs: [placeId],
      )).firstOrNull;
      if (place != null) {
        final payload =
            jsonDecode(place['data'] as String) as Map<String, dynamic>;
        if (update(payload)) {
          publicRatingChanged = true;
          await tx.update(
            'catalog',
            {'data': jsonEncode(payload)},
            where: "kind = 'place' AND id = ?",
            whereArgs: [placeId],
          );
          await tx.rawUpdate(
            '''
            UPDATE catalog_index SET rating_count=?, rating_sum=?, average_rating=?
            WHERE place_row IN (SELECT rowid FROM catalog WHERE kind='place' AND id=?)
          ''',
            [
              statistics.ratingCount,
              _distributionSum(statistics.distribution),
              statistics.averageRating,
              placeId,
            ],
          );
          final detail = (await tx.query(
            'catalog_details',
            columns: ['data'],
            where: 'id=?',
            whereArgs: [placeId],
          )).firstOrNull;
          if (detail != null) {
            final detailed = _decodeRow(detail);
            if (update(detailed)) {
              await tx.update(
                'catalog_details',
                {'data': jsonEncode(detailed)},
                where: 'id=?',
                whereArgs: [placeId],
              );
            }
          }
        }
      }

      const home = "kind = 'recommendations' AND id = 'home'";
      final recommendations = (await tx.query(
        'catalog',
        columns: ['data'],
        where: home,
      )).firstOrNull;
      if (recommendations != null) {
        final payload = (jsonDecode(recommendations['data'] as String) as List)
            .cast<Map<String, dynamic>>();
        final branch = payload.where((row) => row['id'] == placeId).firstOrNull;
        if (branch != null && update(branch)) {
          await tx.update('catalog', {
            'data': jsonEncode(payload),
          }, where: home);
        }
      }
    });
    if (publicRatingChanged) _browseRatingRevision++;
  }

  Future<Database?> _open() async {
    if (kIsWeb ||
        !{
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform)) {
      return null;
    }
    final String directory;
    try {
      directory = await getDatabasesPath();
    } on Exception {
      return null;
    }
    final path = '$directory/places-v1-$_name.db';
    try {
      return await _openPublicDatabase(path);
    } on DatabaseException catch (error) {
      if (_catalogDatabaseFull(error)) throw const CatalogStorageFull();
      if (!_catalogDatabaseCorrupt(error)) return null;
      // This origin-scoped store is disposable. Private pins and saved locations
      // live in a separate database and must survive a public catalog repair.
      try {
        await deleteDatabase(path);
        return await _openPublicDatabase(path);
      } on DatabaseException catch (error) {
        if (_catalogDatabaseFull(error)) throw const CatalogStorageFull();
        return null;
      }
    } on Exception {
      return null;
    }
  }

  Future<Database> _openPublicDatabase(String path) async {
    Database? handle;
    try {
      final db = handle = await openDatabase(
        path,
        version: 6,
        onDowngrade: onDatabaseDowngradeDelete,
        onConfigure: (db) async {
          await db.execute('PRAGMA recursive_triggers = ON');
        },
        onUpgrade: (db, old, _) async {
          if (old < 2) await _upgrade(db);
          if (old < 3) {
            await _upgradeCheckpoint(db);
            await _addGeographyColumns(db);
          }
          if (old < 4) {
            await _createLocalIndexes(db);
          } else {
            if (old < 5) {
              await db.execute(
                'ALTER TABLE compact_state ADD COLUMN exact INTEGER NOT NULL DEFAULT 0 CHECK (exact IN (0, 1))',
              );
            }
            if (old < 6) await _upgradeCatalogAreaIndex(db);
          }
        },
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE catalog (
              kind TEXT NOT NULL, id TEXT NOT NULL, data TEXT,
              lat REAL, lng REAL, category TEXT, vibes TEXT, legacy_vibe TEXT,
              country_id TEXT, governorate_id TEXT, area_id TEXT,
              brand TEXT, featured INTEGER, terms TEXT, updated TEXT, detailed INTEGER NOT NULL DEFAULT 0,
              PRIMARY KEY (kind, id)
            )
          ''');
          await db.execute(
            "CREATE INDEX catalog_bounds ON catalog(lat,lng) WHERE kind='place' AND data IS NOT NULL",
          );
          await db.execute(
            "CREATE INDEX catalog_brand ON catalog(brand) WHERE kind='place' AND data IS NOT NULL",
          );
          await db.execute(
            "CREATE INDEX catalog_latest ON catalog(updated DESC,id) WHERE kind='place' AND data IS NOT NULL",
          );
          await db.execute(
            'CREATE TABLE checkpoint (id INTEGER PRIMARY KEY, cursor TEXT NOT NULL, synced_at INTEGER, generation TEXT, version TEXT)',
          );
          await _upgrade(db);
          await _createLocalIndexes(db);
        },
      );
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE name IN ('catalog_rtree','catalog_fts')",
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS catalog_viewport_lru ON catalog(viewport_sync,id) WHERE viewport_sync IS NOT NULL',
      );
      _useRTree =
          useIndexExtensions &&
          tables.any((row) => row['name'] == 'catalog_rtree');
      _useFts =
          useIndexExtensions &&
          tables.any((row) => row['name'] == 'catalog_fts');
      _compactState = CompactCatalogState.fromSql(
        (await db.query('compact_state')).firstOrNull,
      );
      // Additive metadata keeps the public database readable on existing installations.
      await db.execute(
        'CREATE TABLE IF NOT EXISTS catalog_regions (id INTEGER PRIMARY KEY CHECK(id=1), regions TEXT NOT NULL)',
      );
      final selection = (await db.query('catalog_regions')).firstOrNull;
      if (selection != null) {
        _installedRegions = _decodeRegions(selection['regions'] as String);
      }
      if (nearbyOnly) {
        // Only replace disposable public caches. User pins, outings and
        // saved locations are owned elsewhere. Never run the legacy backfill.
        final migrated = await db.rawQuery(
          "SELECT 1 FROM sqlite_master WHERE name='nearby_migration'",
        );
        if (migrated.isEmpty) {
          await db.transaction((tx) async {
            await tx.delete(
              'catalog',
              where:
                  "kind IN ('place','recommendations') OR kind LIKE 'stage:%'",
            );
            for (final table in [
              'catalog_details',
              'coverage',
              'compact_state',
              'checkpoint',
              'catalog_regions',
            ]) {
              await tx.delete(table);
            }
            await tx.execute('DROP TABLE IF EXISTS catalog_install');
            await tx.execute(
              'CREATE TABLE nearby_migration(id INTEGER PRIMARY KEY)',
            );
          });
          _compactState = null;
          _installedRegions = null;
          await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
          // The legacy cache may have a large freelist. VACUUM rebuilds only
          // remaining metadata. A failure leaves the committed DB readable.
          if ((Sqflite.firstIntValue(
                    await db.rawQuery('PRAGMA freelist_count'),
                  ) ??
                  0) >
              1024) {
            try {
              await db.execute('VACUUM');
            } on DatabaseException {
              /* reuse free pages */
            }
          }
        }
      } else if (_compactState == null) {
        await _backfillIndexes(db);
      }
      return db;
    } catch (_) {
      await handle?.close();
      rethrow;
    }
  }

  static bool _catalogDatabaseFull(DatabaseException error) {
    final diagnostic = error.toString().toLowerCase();
    return diagnostic.contains('sqlite_full') ||
        diagnostic.contains('database or disk is full');
  }

  static bool _catalogDatabaseCorrupt(DatabaseException error) {
    final diagnostic = error.toString().toLowerCase();
    return diagnostic.contains('sqlite_corrupt') ||
        diagnostic.contains('sqlite_notadb') ||
        diagnostic.contains('database disk image is malformed') ||
        diagnostic.contains('file is not a database');
  }

  static Future<void> _upgrade(Database db) async {
    await db.execute('ALTER TABLE catalog ADD COLUMN viewport_sync INTEGER');
    await db.execute(
      'CREATE TABLE coverage (region TEXT PRIMARY KEY, synced INTEGER NOT NULL)',
    );
  }

  static Future<void> _upgradeCheckpoint(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS checkpoint (id INTEGER PRIMARY KEY, cursor TEXT NOT NULL, synced_at INTEGER)',
    );
    await db.execute('ALTER TABLE checkpoint ADD COLUMN generation TEXT');
    await db.execute('ALTER TABLE checkpoint ADD COLUMN version TEXT');
  }

  static Future<void> _addGeographyColumns(Database db) async {
    for (final name in ['country_id', 'governorate_id', 'area_id']) {
      await db.execute('ALTER TABLE catalog ADD COLUMN $name TEXT');
    }
  }

  Future<Database>? _privateOpening;
  Future<Database> _privateDb() =>
      _privateOpening ??= _openPrivate().catchError((Object error) {
        _privateOpening = null;
        throw error;
      });

  Future<Database> _openPrivate() async {
    final directory = '${await getDatabasesPath()}/device_places';
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await const MethodChannel('yalla5roga/places_backup')
          .invokeMethod<void>('excludeDirectory', directory);
    }
    return openDatabase(
      '$directory/$_name.db',
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE previous_fix (owner TEXT PRIMARY KEY, lat REAL NOT NULL, lng REAL NOT NULL, accuracy REAL, measured INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE private_places (owner TEXT NOT NULL, id TEXT NOT NULL, name TEXT NOT NULL, lat REAL NOT NULL, lng REAL NOT NULL, category TEXT, address TEXT, created INTEGER NOT NULL, updated INTEGER NOT NULL, PRIMARY KEY(owner,id), UNIQUE(owner,lat,lng))',
        );
        await db.execute(
          'CREATE INDEX private_bounds ON private_places(owner,lat,lng)',
        );
      },
    );
  }

  Future<List<ViewportRegion>> missing(String bounds) async {
    final db = (await open())!;
    if (_compactState != null) return const [];
    final cutoff = DateTime.now().subtract(freshness).millisecondsSinceEpoch;
    final covered = await db.query(
      'coverage',
      where: 'synced >= ?',
      whereArgs: [cutoff],
    );
    List<ViewportRegion> subtractCoverage(double padding) {
      var parts = ViewportRegion.buffered(bounds, padding: padding);
      for (final row in covered) {
        final [w, s, e, n] = (row['region'] as String)
            .split(',')
            .map(double.parse)
            .toList();
        parts = [
          for (final box in parts) ...box.subtract(ViewportRegion(w, s, e, n)),
        ];
        if (parts.isEmpty) break;
      }
      return parts;
    }

    if (subtractCoverage(0).isEmpty) return [];
    final parts = subtractCoverage(bufferFraction);
    return parts;
  }

  Future<List<Map<String, dynamic>>> privatePlaces(
    String owner,
    PlaceFilters filters,
  ) async {
    final [w, s, e, n] = (filters.bounds ?? '-180,-90,180,90')
        .split(',')
        .map(double.parse)
        .toList();
    final rows = await (await _privateDb()).query(
      'private_places',
      where:
          'owner=? AND lat BETWEEN ? AND ? AND ${w < e ? 'lng BETWEEN ? AND ?' : '(lng>=? OR lng<=?)'}',
      whereArgs: [owner, s, n, w, e],
      limit: 500,
    );
    return [
      for (final r in rows)
        {
          'id': r['id'],
          'name': r['name'],
          'category_id': r['category'],
          'address': r['address'],
          'source': 'private',
          'latitude': r['lat'],
          'longitude': r['lng'],
        },
    ];
  }

  Future<void> savePrivate(
    String owner,
    String id,
    String name,
    double lat,
    double lng,
    String category,
    String address,
  ) async {
    if (owner.isEmpty ||
        !id.startsWith('private:') ||
        name.trim().isEmpty ||
        name.trim().length > 120 ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180) {
      throw ArgumentError('Invalid private place');
    }
    final db = await _privateDb();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final updated = await txn.update(
        'private_places',
        {
          'name': name.trim(),
          'category': category,
          'address': address,
          'updated': now,
        },
        where: 'owner=? AND id=?',
        whereArgs: [owner, id],
      );
      if (updated == 0) {
        await txn.insert('private_places', {
          'owner': owner,
          'id': id,
          'name': name.trim(),
          'lat': lat,
          'lng': lng,
          'category': category,
          'address': address,
          'created': now,
          'updated': now,
        });
      }
    });
  }

  Future<void> deletePrivate(String owner, String id) async {
    await (await _privateDb()).delete(
      'private_places',
      where: 'owner=? AND id=?',
      whereArgs: [owner, id],
    );
  }

  Future<Map<String, Object?>?> previousFix(String owner) async {
    return (await (await _privateDb()).query(
      'previous_fix',
      where: 'owner=?',
      whereArgs: [owner],
    )).firstOrNull;
  }

  Future<void> rememberFix(
    String owner,
    double lat,
    double lng,
    double? accuracy,
    DateTime measured,
  ) async {
    await (await _privateDb()).insert('previous_fix', {
      'owner': owner,
      'lat': lat,
      'lng': lng,
      'accuracy': accuracy,
      'measured': measured.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> invalidateCoverage() async {
    await (await open())?.delete('coverage');
  }

  Future<void> completeRegion(
    ViewportRegion box,
    List<Map<String, dynamic>> records,
  ) async {
    final db = (await open())!;
    if (_compactState != null) return;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final rows = await compute(_encodeChanges, [
      for (final row in records)
        {'kind': 'place', 'id': row['id'], 'record': row},
    ]);
    await db.transaction((tx) async {
      if ((await tx.query('compact_state', limit: 1)).isNotEmpty) return;
      const inside =
          "kind='place' AND lat BETWEEN ? AND ? AND lng BETWEEN ? AND ?";
      final args = [box.south, box.north, box.west, box.east];
      final existing = await tx.query(
        'catalog',
        columns: ['id', 'updated', 'detailed', 'viewport_sync'],
        where: inside,
        whereArgs: args,
      );
      final previous = {for (final row in existing) row['id']: row};
      final displaced = <Object?, Map<String, Object?>>{};
      final ids = [
        for (final row in rows)
          if (!previous.containsKey(row['id'])) row['id'],
      ];
      for (var start = 0; start < ids.length; start += 500) {
        final batchIds = ids.skip(start).take(500).toList();
        final placeholders = List.filled(batchIds.length, '?').join(',');
        final found = await tx.query(
          'catalog',
          columns: ['id', 'updated', 'detailed', 'viewport_sync'],
          where: "kind='place' AND id IN ($placeholders)",
          whereArgs: batchIds,
        );
        displaced.addEntries(found.map((row) => MapEntry(row['id'], row)));
      }
      final batch = tx.batch();
      for (final row in rows) {
        final old = previous.remove(row['id']) ?? displaced[row['id']];
        if (old?['detailed'] == 1 && old?['updated'] == row['updated']) {
          continue;
        }
        final sync = old == null ? stamp : old['viewport_sync'];
        row['viewport_sync'] = sync == null ? null : stamp;
        batch.insert(
          'catalog',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final id in previous.keys) {
        batch.delete(
          'catalog',
          where: "kind='place' AND id=?",
          whereArgs: [id],
        );
      }
      batch.insert('coverage', {
        'region': box.key,
        'synced': stamp,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      batch.delete(
        'coverage',
        where: 'synced < ?',
        whereArgs: [stamp - freshness.inMilliseconds],
      );
      await batch.commit(noResult: true);
      await _reindexRecords(
        tx,
        rows.map((row) => row['id'] as String),
        taxonomy: await _readTaxonomy(tx),
      );
      await tx.rawDelete(
        'DELETE FROM coverage WHERE region IN (SELECT region FROM coverage ORDER BY synced DESC,region LIMIT -1 OFFSET ?)',
        [maxCoverageRegions],
      );
    });
    await _trimPublicCache(db);
  }

  // Bound automatic downloads by actual SQLite pages, including search indexes.
  // Explicit downloads, user records and complete offline packs are protected.
  Future<void> _trimPublicCache(Database db) async {
    if (_compactState != null) return;
    Future<int> pages(DatabaseExecutor tx, String pragma) async =>
        Sqflite.firstIntValue(await tx.rawQuery('PRAGMA $pragma')) ?? 0;
    final pageSize = await pages(db, 'page_size');
    if (pageSize <= 0) return;
    final limit = publicCacheBytes ~/ pageSize;
    if (await pages(db, 'page_count') <= limit) return;
    final compact = await db.transaction((tx) async {
      Future<int> live() async =>
          await pages(tx, 'page_count') - await pages(tx, 'freelist_count');
      if (await live() > limit) {
        final low = limit * 9 ~/ 10;
        while (await live() > low) {
          final removed = await tx.rawDelete(
            "DELETE FROM catalog WHERE kind='place' AND viewport_sync IS NOT NULL AND id IN "
            "(SELECT id FROM catalog WHERE kind='place' AND viewport_sync IS NOT NULL ORDER BY viewport_sync,id LIMIT 256)",
          );
          if (removed == 0) break;
          // Never mark an incomplete viewport as fully available offline.
          await tx.delete('coverage');
        }
      }
      return await pages(tx, 'freelist_count') > limit ~/ 20;
    });
    if (compact) {
      try {
        await db.execute('VACUUM');
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      } on DatabaseException {
        // Deleted pages remain reusable if disk space is too low for VACUUM.
      }
    }
  }

  Future<void> evictOutside(String bounds) async {
    final db = (await open())!;
    if (_compactState != null) return;
    final [w, s, e, n] = bounds.split(',').map(double.parse).toList();
    final inside =
        "lat BETWEEN ? AND ? AND ${w < e ? 'lng BETWEEN ? AND ?' : '(lng>=? OR lng<=?)'}";
    final args = [s, n, w, e];
    await db.transaction((tx) async {
      final count =
          Sqflite.firstIntValue(
            await tx.rawQuery(
              'SELECT count(*) FROM catalog WHERE viewport_sync IS NOT NULL AND $inside',
              args,
            ),
          ) ??
          0;
      final evicted = await tx.rawQuery(
        'SELECT id,lat,lng FROM catalog WHERE viewport_sync IS NOT NULL AND NOT($inside) ORDER BY viewport_sync DESC,id LIMIT -1 OFFSET ?',
        [...args, math.max(0, maxViewportRows - count)],
      );
      if (evicted.isEmpty) return;
      final batch = tx.batch();
      for (final row in evicted) {
        batch.delete(
          'catalog',
          where: "kind='place' AND id=?",
          whereArgs: [row['id']],
        );
      }
      final regions = await tx.query('coverage', columns: ['region']);
      for (final region in regions) {
        final key = region['region'] as String;
        final [west, south, east, north] = key
            .split(',')
            .map(double.parse)
            .toList();
        if (evicted.any((row) {
          final lat = row['lat'] as double, lng = row['lng'] as double;
          return lat >= south && lat <= north && lng >= west && lng <= east;
        })) {
          batch.delete('coverage', where: 'region=?', whereArgs: [key]);
        }
      }
      await batch.commit(noResult: true);
    });
  }

  Future<CatalogSyncState?> state() => _checkpoint ??= _readCheckpoint();

  Future<CatalogSyncState?> _readCheckpoint() async {
    final db = await open();
    if (db == null) return null;
    final rows = await db.query('checkpoint');
    final row = rows.firstOrNull;
    if (row == null) return null;
    final cursor = row['cursor'] as String?;
    return (
      cursor: cursor == '' ? null : cursor,
      generation: row['generation'] as String?,
      version: row['version'] as String?,
    );
  }

  Future<void> reconcile(
    CatalogSyncState state, {
    List<Map<String, dynamic>> changes = const [],
    required bool reset,
  }) async {
    final db = await open();
    if (db == null) return;
    final rows = await compute(_encodeChanges, changes);
    await db.transaction((tx) async {
      final batch = tx.batch();
      batch.delete('coverage');
      if (reset) {
        batch.delete('catalog');
        batch.delete('catalog_details');
      } else {
        batch.delete('catalog', where: "kind = 'recommendations'");
        for (final row in rows) {
          const where = 'kind = ? AND id = ?';
          final args = [row['kind'], row['id']];
          if (row['data'] == null) {
            batch.delete('catalog', where: where, whereArgs: args);
          } else {
            batch.update('catalog', row, where: where, whereArgs: args);
          }
        }
      }
      batch.insert('checkpoint', {
        'id': 1,
        'cursor': state.cursor ?? '',
        'generation': state.generation,
        'version': state.version,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
      if (!reset) {
        await _reindexRecords(
          tx,
          rows
              .where((row) => row['kind'] == 'place')
              .map((row) => row['id'] as String),
          taxonomy: await _readTaxonomy(tx),
        );
      }
    });
    _taxonomy = null;
    _checkpoint = Future.value(state);
  }

  Future<void> removePlace(String id) async {
    final db = await open();
    await db?.transaction((tx) async {
      await tx.delete(
        'catalog',
        where: "kind='place' AND id=?",
        whereArgs: [id],
      );
      await tx.delete('catalog_details', where: 'id = ?', whereArgs: [id]);
      await tx.delete('catalog', where: "kind='recommendations'");
      await tx.delete('coverage');
    });
  }

  Future<void> seed(
    String kind,
    List<Map<String, dynamic>> records, {
    bool detailed = false,
  }) async {
    if (records.isEmpty) return;
    final db = await open();
    if (db == null) return;
    final rows = await compute(_encodeChanges, [
      for (final row in records)
        if (kind != 'place' || _publicActive(row))
          {'kind': kind, 'id': row['id'], 'record': row},
    ]);
    await db.transaction((tx) async {
      final complete = (await tx.query('compact_state', limit: 1)).isNotEmpty;
      if (detailed && kind == 'place') {
        final batch = tx.batch();
        for (final row in rows) {
          batch.insert('catalog_details', {
            'id': row['id'],
            'data': row['data'],
            'stored_at': DateTime.now().millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
        await tx.rawDelete(
          'DELETE FROM catalog_details WHERE id IN (SELECT id FROM catalog_details ORDER BY stored_at DESC, id LIMIT -1 OFFSET ?)',
          [maxDetailRows],
        );
      }
      if (complete) return;
      final batch = tx.batch();
      for (final row in rows) {
        if (detailed) {
          row['viewport_sync'] = null;
          batch.update(
            'catalog',
            row,
            where: 'kind = ? AND id = ?',
            whereArgs: [kind, row['id']],
          );
        }
        batch.insert(
          'catalog',
          row,
          conflictAlgorithm: kind == 'place'
              ? ConflictAlgorithm.ignore
              : ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
      if (kind == 'place') {
        await _reindexRecords(
          tx,
          rows.map((row) => row['id'] as String),
          taxonomy: await _readTaxonomy(tx),
        );
      }
    });
    if (kind != 'place') _taxonomy = null;
    if (kind == 'place') await _trimPublicCache(db);
  }

  Future<List<Map<String, dynamic>>> definitions(String kind) async {
    final db = await open();
    if (db == null) return [];
    final rows = await db.query(
      'catalog',
      columns: ['data'],
      where: 'kind = ? AND data IS NOT NULL',
      whereArgs: [kind],
    );
    final values = await compute(_decodeRows, rows);
    return values..sort((a, b) {
      final order = ((a['sort_order'] as num?) ?? 0).compareTo(
        (b['sort_order'] as num?) ?? 0,
      );
      return order == 0
          ? (a['id'] as String).compareTo(b['id'] as String)
          : order;
    });
  }

  Future<Map<String, dynamic>?> place(String id) async {
    final db = await open();
    if (db == null) return null;
    final rows = await db.rawQuery(
      'SELECT $_fields FROM catalog p WHERE $_active AND p.id = ?',
      [id],
    );
    final summary = (await compute(_decodeRows, rows)).firstOrNull;
    final detail = (await db.query(
      'catalog_details',
      columns: ['data'],
      where: 'id = ?',
      whereArgs: [id],
    )).firstOrNull;
    if (detail == null) return summary;
    final details = _decodeRow(detail);
    return {...details, ...?summary};
  }

  static const _active = "p.kind = 'place' AND p.data IS NOT NULL";
  static const _fields = '''
    p.data,
    (SELECT data FROM catalog b WHERE b.kind='brand' AND b.id=p.brand) AS brand_data,
    CASE WHEN p.brand IS NOT NULL THEN
      (SELECT count(*) FROM catalog b WHERE b.kind='place' AND b.data IS NOT NULL AND b.brand=p.brand)
    END AS branch_count
  ''';

  Future<List<Map<String, dynamic>>> places(
    PlaceFilters filters, {
    int skip = 0,
    int limit = 50,
    bool featured = false,
    OutingVibe? vibe,
    bool Function()? cancelled,
  }) => _findPlaces(
    filters,
    skip: skip,
    limit: limit,
    featured: featured,
    legacyVibe: vibe,
    cancelled: cancelled ?? () => false,
  );
}

List<Map<String, Object?>> _encodeChanges(List<Map<String, dynamic>> changes) =>
    [for (final change in changes) _encodeChange(change)];

int _distributionSum(RatingDistribution value) =>
    value.one +
    2 * value.two +
    3 * value.three +
    4 * value.four +
    5 * value.five;

bool _publicActive(Map row, {bool allowTemporaryClosure = false}) =>
    (row['status'] == null ||
        row['status'] == 'active' ||
        (allowTemporaryClosure && row['status'] == 'temporarily_closed')) &&
    row['is_active'] != false &&
    row['source'] != 'private' &&
    row['visibility'] != 'private' &&
    row['is_private'] != true &&
    (row['publication_status'] == null ||
        row['publication_status'] == 'published') &&
    (row['eligibility_status'] == null ||
        row['eligibility_status'] == 'eligible');

Map<String, Object?> _encodeChange(
  Map<String, dynamic> change, {
  bool allowTemporaryClosure = false,
}) {
  final record = change['record'] as Map?;
  final row =
      record != null &&
          (change['kind'] != 'place' ||
              _publicActive(
                record,
                allowTemporaryClosure: allowTemporaryClosure,
              ))
      ? record
      : null;
  final vibes = (row?['vibes'] as List? ?? const []).join('|');
  return {
    'kind': change['kind'] as String,
    'id': change['id'] as String,
    'data': row == null ? null : jsonEncode(row),
    if (row != null && change['kind'] == 'place') ...{
      'detailed': row.containsKey('place_images') ? 1 : 0,
      'lat': row['latitude'] as num?,
      'lng': row['longitude'] as num?,
      'brand': row['brand_id'] as String?,
      'category': row['category_id'] as String?,
      'country_id': row['country_id'] as String?,
      'governorate_id': row['governorate_id'] as String?,
      'area_id': row['area_id'] as String?,
      'legacy_vibe': row['vibe'] as String?,
      'vibes': '|$vibes|',
      'featured': row['featured'] == true ? 1 : 0,
      'terms': [
        row['name'],
        row['name_ar'],
        row['name_en'],
        row['area'],
        row['address'],
      ].map((value) => value ?? '').join(' ').toLowerCase(),
      'updated': row['updated_at'] as String?,
    },
  };
}

List<Map<String, dynamic>> _decodeRows(List<Map<String, Object?>> rows) => [
  for (final row in rows) _decodeRow(row),
];

Map<String, dynamic> _decodeRow(Map<String, Object?> row) {
  final value = jsonDecode(row['data'] as String) as Map<String, dynamic>;
  if (row['brand_data'] case final String brand) {
    value['brand_name'] = (jsonDecode(brand) as Map)['name'];
    value['branch_count'] ??= row['branch_count'];
  }
  return value;
}
