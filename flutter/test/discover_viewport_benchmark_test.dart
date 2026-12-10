import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/features/discover/data/datasources/local_catalog_search.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_card_pager.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

typedef _Head = ({
  List<Map<String, dynamic>> rows,
  DiscoverCardCursor? next,
  DiscoverViewport bounds,
  DiscoverViewport? excluding,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const run = bool.fromEnvironment('DISCOVER_VIEWPORT_BENCHMARK');
  const searchOnly = bool.fromEnvironment('DISCOVER_VIEWPORT_SEARCH_ONLY');
  const smallest = int.fromEnvironment('DISCOVER_VIEWPORT_MIN_PLACES');
  const hostCacheKiB = int.fromEnvironment('DISCOVER_VIEWPORT_HOST_CACHE_KIB');
  const hostMapBytes = int.fromEnvironment('DISCOVER_VIEWPORT_HOST_MMAP_BYTES');
  const samples = int.fromEnvironment(
    'DISCOVER_VIEWPORT_SAMPLES',
    defaultValue: 24,
  );
  test(
    'compare Discover viewport queries on isolated Egyptian fixtures',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final root = Platform.environment['DISCOVER_BENCHMARK_DIR'];
      final temp = root == null ? Directory.systemTemp : Directory(root);
      final folder = await temp.createTemp('discover-viewport-bench-');
      addTearDown(() => folder.delete(recursive: true));
      await databaseFactory.setDatabasesPath(folder.path);

      final bootstrap = PlacesLocalStore('viewport bench');
      var db = (await bootstrap.open())!;
      addTearDown(() async {
        if (db.isOpen) await db.close();
      });
      final rtree = (await db.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE name='catalog_rtree'",
      )).isNotEmpty;
      final fts = (await db.rawQuery(
        "SELECT 1 FROM sqlite_master WHERE name='catalog_fts'",
      )).isNotEmpty;
      await _prepareTemplates(db);
      await db.execute('''
      INSERT INTO compact_state (id,generation,revision,cursor,weight,prior_sum,prior_count)
      VALUES (1,'benchmark','42','42',8,400,100)
    ''');

      var previous = 0;
      for (final size in [
        10000,
        50000,
        100000,
        250000,
        500000,
      ].where((n) => n >= smallest)) {
        final resumed =
            Platform.environment['DISCOVER_BENCHMARK_${size ~/ 1000}K_FIXTURE'];
        if (resumed != null) {
          final destination = db.path;
          await db.close();
          await File(resumed).copy(destination);
          db = (await PlacesLocalStore('viewport bench').open())!;
          final counts = await db.rawQuery(
            "SELECT count(*) AS n FROM catalog WHERE kind='place'",
          );
          expect(counts.single['n'], size);
          await _prepareTemplates(db);
        } else {
          await _populate(db, previous, size, fts: fts);
          await db.execute('ANALYZE');
        }
        previous = size;
        stdout.writeln('DISCOVER_VIEWPORT_FIXTURE $size');
        final store = PlacesLocalStore('viewport bench');
        await store.open();
        if (hostCacheKiB > 0) {
          await db.execute('PRAGMA cache_size = -$hostCacheKiB');
        }
        if (hostMapBytes > 0) {
          await db.rawQuery('PRAGMA mmap_size = $hostMapBytes');
        }
        final rssStart = ProcessInfo.currentRss;
        final data = <String, Object>{
          'size': size,
          'rtree': rtree,
          'fts': fts,
          'page_cache': await db.rawQuery('PRAGMA cache_size'),
          'memory_map': await db.rawQuery('PRAGMA mmap_size'),
        };
        final plans = <String, List<String>>{};
        final times = <String, List<double>>{};
        final counts = <String, int>{};
        final payloadBytes = <String, int>{};

        Future<T> measure<T>(
          String key,
          Future<T> Function() run,
          bool warmup,
        ) async {
          final timer = Stopwatch()..start();
          final result = await run();
          if (!warmup) {
            (times[key] ??= []).add(timer.elapsedMicroseconds / 1000);
            final rows = switch (result) {
              final DiscoverBrowseRows page => page.rows,
              final _Head page => page.rows,
              final List<Map<String, dynamic>> rows => rows,
              _ => null,
            };
            if (rows != null) {
              counts[key] = max(counts[key] ?? 0, rows.length);
              payloadBytes[key] = max(
                payloadBytes[key] ?? 0,
                utf8.encode(jsonEncode(rows)).length,
              );
            }
          }
          return result;
        }

        for (var i = -3; i < samples; i++) {
          final viewport = DiscoverViewport.parse(_viewports[(i + 3) % 3])!;
          final buffer = viewport.buffered(.2);
          const egypt = '24,21,37,33';
          final broad = DiscoverViewport.parse(egypt)!;
          final normal = PlaceFilters(
            rankingLatitude: viewport.centerLatitude,
            rankingLongitude: viewport.centerLongitude,
          );
          final combined = normal.copyWith(
            categories: {'cafe', 'food'},
            vibes: {'quiet'},
            budgets: {'low', 'medium'},
            minRating: 4,
          );
          final search = normal.copyWith(
            search: ['Pyramids Mall', 'بيراميدز مول', 'Cafe'][(i + 3) % 3],
          );
          final fuzzy = normal.copyWith(
            search: ['Piramids Mall', 'بيراميد مول', 'Caffee'][(i + 3) % 3],
          );
          final warmup = i < 0;
          void Function(List<String>)? plan(String key) =>
              i == -3 ? (steps) => (plans[key] ??= []).addAll(steps) : null;

          if (!searchOnly) {
            await measure(
              'before.initial',
              () =>
                  store.places(normal.copyWith(bounds: buffer.key), limit: 256),
              warmup,
            );
            final first = await measure(
              'after.initial',
              () => _initialPage(store, normal, viewport, plan('cards')),
              warmup,
            );
            await measure(
              'before.pagination',
              () => store.places(
                normal.copyWith(bounds: viewport.key),
                skip: 160,
                limit: 20,
              ),
              warmup,
            );
            if (first.next != null) {
              await measure(
                'after.pagination',
                () => store.browsePage(
                  normal,
                  viewport: first.bounds,
                  excluding: first.excluding,
                  after: first.next,
                  onPlan: plan('keyset'),
                ),
                warmup,
              );
            }
            await measure(
              'before.filter',
              () => store.places(
                combined.copyWith(bounds: viewport.key),
                limit: 20,
              ),
              warmup,
            );
            await measure(
              'after.filter',
              () => _initialPage(store, combined, viewport, plan('filter')),
              warmup,
            );
            await measure(
              'after.viewport',
              () => store.browseMarkerRows(
                normal,
                viewport: buffer,
                grid: 15,
                limit: 256,
                onPlan: plan('markers'),
              ),
              warmup,
            );
          }
          for (final (label, criteria) in [
            ('search', search),
            ('fuzzy', fuzzy),
          ]) {
            await measure(
              'before.$label',
              () => store.places(
                criteria.copyWith(bounds: viewport.key),
                limit: 20,
              ),
              warmup,
            );
            await measure(
              'after.$label',
              () => _initialPage(store, criteria, viewport, plan(label)),
              warmup,
            );
          }
          if (!searchOnly) {
            final regional = await measure(
              'after.regional',
              () => store.browsePage(
                normal,
                viewport: broad,
                preferRating: true,
                onPlan: plan('regional'),
              ),
              warmup,
            );
            await measure(
              'after.regionalPage2',
              () => store.browsePage(
                normal,
                viewport: broad,
                preferRating: true,
                after: regional.next,
                onPlan: plan('regionalKeyset'),
              ),
              warmup,
            );
          }
        }

        final indexes = await db
            .rawQuery(
              "SELECT name, sum(pgsize) AS bytes FROM dbstat GROUP BY name",
            )
            .onError((Object _, StackTrace _) => []);
        if (!searchOnly) {
          // The old initial cards used exactly the same read as the markers.
          times['before.viewport'] = times['before.initial']!;
          counts['before.viewport'] = counts['before.initial']!;
          payloadBytes['before.viewport'] = payloadBytes['before.initial']!;
        }
        data['p95_ms'] = times.map((key, values) {
          values.sort();
          return MapEntry(key, values[(values.length * .95).ceil() - 1]);
        });
        data['returned_max'] = counts;
        data['max_json_bytes'] = payloadBytes;
        data['rss_start'] = rssStart;
        data['rss_end'] = ProcessInfo.currentRss;
        data['db_bytes'] = await File(db.path).length();
        data['spatial_index_bytes'] = indexes
            .where(
              (index) => (index['name'] as String).startsWith('catalog_rtree'),
            )
            .fold<int>(0, (sum, index) => sum + (index['bytes'] as int));
        if (size == 10000 || size == 500000) data['plans'] = plans;
        // Keep the output machine-readable for the performance report.
        stdout.writeln('DISCOVER_VIEWPORT ${jsonEncode(data)}');
      }
    },
    skip: !run,
    timeout: Timeout.none,
  );
}

Future<_Head> _initialPage(
  PlacesLocalStore store,
  PlaceFilters filters,
  DiscoverViewport viewport,
  void Function(List<String>)? onPlan,
) async {
  const config = DiscoverPagingConfig();
  final first = config.firstScope(viewport, ranked: false);
  final page = await store.browsePage(filters, viewport: first, onPlan: onPlan);
  if (identical(first, viewport) || page.next != null) {
    return (rows: page.rows, next: page.next, bounds: first, excluding: null);
  }
  final remaining = config.pageSize - page.rows.length;
  if (remaining == 0) {
    return (rows: page.rows, next: null, bounds: viewport, excluding: first);
  }
  final tail = await store.browsePage(
    filters,
    viewport: viewport,
    excluding: first,
    limit: remaining,
    onPlan: onPlan,
  );
  return (
    rows: [...page.rows, ...tail.rows],
    next: tail.next,
    bounds: viewport,
    excluding: first,
  );
}

const _viewports = [
  '31.13,29.96,31.40,30.16',
  '30.87,29.91,31.19,30.14',
  '29.76,31.09,30.17,31.37',
];

const _cities = [
  (30.04, 31.24),
  (30.00, 31.18),
  (31.21, 29.93),
  (31.04, 31.38),
  (30.59, 31.50),
  (30.79, 31.00),
  (30.47, 31.18),
  (30.97, 30.47),
  (31.11, 30.94),
  (31.42, 31.82),
  (31.26, 32.30),
  (30.60, 32.27),
  (29.97, 32.54),
  (29.31, 30.84),
  (29.07, 31.09),
  (28.11, 30.75),
  (27.18, 31.18),
  (26.56, 31.70),
  (26.16, 32.72),
  (25.69, 32.64),
  (24.09, 32.90),
  (27.26, 33.81),
  (31.35, 27.24),
  (30.83, 29.61),
  (31.13, 33.80),
  (28.24, 33.62),
  (25.44, 30.54),
];
const _types = [
  ('Cafe', 'كافيه', 'cafe', 'dining'),
  ('Restaurant', 'مطعم', 'food', 'dining'),
  ('Mall', 'مول', 'mall', 'shopping'),
  ('Garden', 'حديقة', 'park', 'recreation'),
  ('Museum', 'متحف', 'museum', 'culture'),
  ('Hotel', 'فندق', 'hotel', 'stay'),
  ('Cinema', 'سينما', 'cinema', 'entertainment'),
  ('Bakery', 'مخبز', 'bakery', 'dining'),
];
const _names = [
  ('Pyramids', 'بيراميدز'),
  ('Nile', 'النيل'),
  ('Palm', 'النخيل'),
  ('Sunrise', 'الشروق'),
  ('Lotus', 'اللوتس'),
  ('Cedar', 'الأرز'),
  ('Metro', 'مترو'),
  ('Al Noor', 'النور'),
  ('Oasis', 'الواحة'),
  ('Corniche', 'كورنيش'),
  ('Central', 'المركزي'),
  ('Rose', 'الورد'),
  ('Al Shams', 'الشمس'),
  ('Gardenia', 'جاردينيا'),
  ('Royal', 'رويال'),
];

Future<void> _prepareTemplates(Database db) async {
  await db.execute('''
    CREATE TEMP TABLE fixture_name (
      id INTEGER PRIMARY KEY, en TEXT, ar TEXT, category TEXT, g TEXT,
      document TEXT, fulltext TEXT)
  ''');
  await db.execute('CREATE TEMP TABLE fixture_token(n INTEGER, term TEXT)');
  await db.execute('CREATE TEMP TABLE fixture_gram(n INTEGER, term TEXT)');
  await db.execute('''
    CREATE TEMP TABLE fixture_coordinate (
      id INTEGER PRIMARY KEY, city INTEGER, lat REAL, lng REAL, x REAL, y REAL, z REAL)
  ''');
  final batch = db.batch();
  final rng = Random(211);
  for (var n = 0; n < 4096; n++) {
    final share = rng.nextInt(100);
    final city = share < 24
        ? 0
        : share < 38
        ? 1
        : share < 49
        ? 2
        : rng.nextInt(24) + 3;
    final (lat, lng) = _cities[city];
    final venueLat = lat + (rng.nextDouble() + rng.nextDouble() - 1) * .23;
    final venueLng = lng + (rng.nextDouble() + rng.nextDouble() - 1) * .35;
    final latRad = venueLat * pi / 180;
    final lngRad = venueLng * pi / 180;
    batch.rawInsert('INSERT INTO fixture_coordinate VALUES (?,?,?,?,?,?,?)', [
      n,
      city,
      venueLat,
      venueLng,
      cos(latRad) * cos(lngRad),
      cos(latRad) * sin(lngRad),
      sin(latRad),
    ]);
  }
  var n = 0;
  for (final (english, arabic) in _names) {
    for (final (type, typeAr, category, group) in _types) {
      final en = '$english $type', ar = '$arabic $typeAr';
      final document = CatalogSearchDocument.fromRecord({
        'name_en': en,
        'name_ar': ar,
      });
      batch.rawInsert('INSERT INTO fixture_name VALUES (?,?,?,?,?,?,?)', [
        n,
        en,
        ar,
        category,
        group,
        document.encode(),
        document.tokens.join(' '),
      ]);
      for (final token in document.indexTokens) {
        batch.rawInsert('INSERT INTO fixture_token VALUES (?,?)', [n, token]);
      }
      for (final gram in document.trigrams) {
        batch.rawInsert('INSERT INTO fixture_gram VALUES (?,?)', [n, gram]);
      }
      n++;
    }
  }
  await batch.commit(noResult: true);
  await db.execute('CREATE INDEX fixture_token_n ON fixture_token(n)');
  await db.execute('CREATE INDEX fixture_gram_n ON fixture_gram(n)');
}

Future<void> _populate(
  Database db,
  int start,
  int end, {
  required bool fts,
}) async {
  await db.transaction((tx) async {
    await tx.execute(
      '''
      WITH RECURSIVE seq(n) AS (SELECT ?+1 UNION ALL SELECT n+1 FROM seq WHERE n < ?)
      INSERT INTO catalog(rowid,kind,id,data,lat,lng,category,legacy_vibe,
        country_id,governorate_id,area_id,brand,featured,updated)
      SELECT n,'place',printf('place-%08d',n),json_object(
        'name',f.en,'name_en',f.en,'name_ar',f.ar,'id',printf('place-%08d',n),
        'latitude',c.lat,'longitude',c.lng,'category_id',f.category,'vibe','food',
        'area','District '||(n % 67),'address','Building '||(n % 97)||' Main Street',
        'brand_id',CASE WHEN n%19=0 THEN 'brand-'||(n%2500) END,
        'cover_image_url','https://example.test/images/thumbnail.jpg',
        'vibes',json_array(CASE WHEN n%4=0 THEN 'quiet' ELSE 'family' END),
        'description','A neighborhood venue with public seating and a detailed place listing.',
        'place_images',json_array(json_object('image_url','https://example.test/images/gallery.jpg'))
      ),c.lat,c.lng,f.category,'food','eg','g-'||c.city,'a-'||(n%67),
        CASE WHEN n%19=0 THEN 'brand-'||(n%2500) END,
        n%11=0,printf('2026-10-%02dT00:00:00Z',n%27+1)
      FROM seq JOIN fixture_name f ON f.id=(n*37+n/120)%120
      JOIN fixture_coordinate c ON c.id=(n*251+n/4096)%4096
    ''',
      [start, end],
    );
    await tx.execute(
      '''
      INSERT INTO catalog_index SELECT p.rowid,f.document,
        CASE p.rowid%3 WHEN 0 THEN 'low' WHEN 1 THEN 'medium' ELSE 'high' END,f.g,
        CASE WHEN p.rowid%5=0 THEN 0 ELSE 10 END,
        CASE WHEN p.rowid%5=0 THEN 0 ELSE 32+p.rowid%19 END,
        CASE WHEN p.rowid%5=0 THEN NULL ELSE (32+p.rowid%19)/10.0 END,
        c.x,c.y,c.z
      FROM catalog p
      JOIN fixture_name f ON f.id=(p.rowid*37+p.rowid/120)%120
      JOIN fixture_coordinate c ON c.id=(p.rowid*251+p.rowid/4096)%4096
      WHERE p.rowid>? AND p.rowid<=?
    ''',
      [start, end],
    );
    for (final table in ['token', 'gram']) {
      await tx.execute(
        '''
        INSERT INTO catalog_$table
        SELECT f.term,p.rowid FROM catalog p
        JOIN fixture_$table f ON f.n=(p.rowid*37+p.rowid/120)%120
        WHERE p.rowid>? AND p.rowid<=?
        ORDER BY f.term,p.rowid
      ''',
        [start, end],
      );
    }
    if (fts) {
      await tx.execute(
        '''
        INSERT INTO catalog_fts(rowid,terms)
        SELECT p.rowid,f.fulltext FROM catalog p
        JOIN fixture_name f ON f.id=(p.rowid*37+p.rowid/120)%120
        WHERE p.rowid>? AND p.rowid<=?
      ''',
        [start, end],
      );
    }
    await tx.execute(
      '''
      INSERT INTO catalog_vibe
      SELECT CASE WHEN rowid%4=0 THEN 'quiet' ELSE 'family' END,rowid
      FROM catalog WHERE rowid>? AND rowid<=?
    ''',
      [start, end],
    );
  });
}
