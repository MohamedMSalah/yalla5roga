import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';

typedef _Workload = ({String name, PlaceFilters filters, int limit});
typedef _Samples = Map<String, Map<String, List<double>>>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const runBenchmark = bool.fromEnvironment('DISCOVER_BENCHMARK');
  const publicSnapshot = String.fromEnvironment('DISCOVER_BENCHMARK_SNAPSHOT');
  const places = int.fromEnvironment(
    'DISCOVER_BENCHMARK_PLACES',
    defaultValue: 11306,
  );
  const measurePrebuilt = bool.fromEnvironment('DISCOVER_BENCHMARK_PREBUILT');
  // Lower counts are diagnostic. The defaults preserve the release workload.
  final firstConnectionPasses = const int.fromEnvironment(
    'DISCOVER_BENCHMARK_FIRST_CONNECTION_PASSES',
    defaultValue: 6,
  ).clamp(1, 6);
  final warmPasses = const int.fromEnvironment(
    'DISCOVER_BENCHMARK_WARM_PASSES',
    defaultValue: 36,
  ).clamp(1, 36);

  test(
    'Discover SQLite host benchmark',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final directory = await Directory.systemTemp.createTemp(
        'discover-bench-',
      );
      Database? db;
      try {
        await databaseFactory.setDatabasesPath(directory.path);
        final store = PlacesLocalStore('benchmark');
        final File archive;
        if (publicSnapshot.isEmpty) {
          archive = File('${directory.path}/fixture.ndjson.gz');
          await _synthetic(places)
              .map((line) => '$line\n')
              .transform(utf8.encoder)
              .transform(gzip.encoder)
              .pipe(archive.openWrite());
        } else {
          archive = File(publicSnapshot);
        }
        final archiveBytes = await archive.length();
        final digest = (await sha256.bind(archive.openRead()).single)
            .toString();
        var expandedBytes = 0, records = 0, placeCount = 0;
        CompactCatalogState? state;
        Stream<Map<String, dynamic>> transport() async* {
          final lines = archive
              .openRead()
              .transform(gzip.decoder)
              .map((chunk) {
                expandedBytes += chunk.length;
                return chunk;
              })
              .transform(utf8.decoder)
              .transform(const LineSplitter());
          yield* lines.map(decodeCatalogLine);
        }

        Stream<Map<String, dynamic>> read() async* {
          await for (final row in transport()) {
            if (state == null) {
              state = CompactCatalogState.fromWire(row);
            } else {
              records++;
              if (row['kind'] == 'place') placeCount++;
              yield row;
            }
          }
        }

        final timer = Stopwatch()..start();
        final rssBefore = ProcessInfo.currentRss;
        db = (await store.open())!;
        await store.replaceCompactCatalog(read(), checkpoint: () => state!);
        final importMs = timer.elapsedMilliseconds;
        final rssAfter = ProcessInfo.currentRss;
        final stats = await db
            .rawQuery(
              "SELECT name, sum(pgsize) AS bytes FROM dbstat GROUP BY name",
            )
            .onError((Object _, StackTrace _) => []);
        final sqlitePath = db.path;
        final sqliteBytes = await File(sqlitePath).length();
        final indexBytes = stats
            .where(
              (row) =>
                  (row['name'] as String).startsWith('catalog_') &&
                  row['name'] != 'catalog_stage' &&
                  row['name'] != 'catalog_details',
            )
            .fold<int>(0, (total, row) => total + (row['bytes'] as int));
        final cold = <String, Map<String, List<double>>>{};
        final warm = <String, Map<String, List<double>>>{};
        const areas = [
          '30.8,29.7,31.4,30.4',
          '31.1,30.0,31.8,30.6',
          '29.3,30.8,30.1,31.5',
        ];
        const searches = [
          'pyr',
          'Pyramids Mall',
          'بيراميدز مول',
          'المعادي',
          'maadi',
          'مول',
        ];
        const fuzzy = [
          'Piramids Mall',
          'الاسكندريه',
          'pyrmaids',
          'mohandseen',
          'm3adi',
          'maad',
        ];
        Future<void> measure(
          PlacesLocalStore queryStore,
          _Samples? samples,
          _Workload item,
        ) async {
          final key = item.filters.bounds ?? item.filters.search;
          final query = Stopwatch()..start();
          await queryStore.places(item.filters, limit: item.limit);
          final elapsedMs = query.elapsedMicroseconds / 1000;
          if (samples != null) {
            final cases = samples.putIfAbsent(item.name, () => {});
            cases.putIfAbsent(key, () => []).add(elapsedMs);
          }
        }

        Iterable<_Workload> workload(int i) sync* {
          yield (
            name: 'viewport',
            filters: PlaceFilters(bounds: areas[i % areas.length]),
            limit: 192,
          );
          yield (
            name: 'search',
            filters: PlaceFilters(search: searches[i % searches.length]),
            limit: 40,
          );
          yield (
            name: 'fuzzy',
            filters: PlaceFilters(search: fuzzy[i % fuzzy.length]),
            limit: 40,
          );
          yield (
            name: 'filter',
            filters: PlaceFilters(
              bounds: areas[i % areas.length],
              vibes: const {'quiet', 'family'},
              budgets: const {'medium'},
              minRating: 4.0,
            ),
            limit: 40,
          );
        }

        await db.close();
        db = null;
        for (var i = 0; i < firstConnectionPasses; i++) {
          for (final item in workload(i)) {
            final coldStore = PlacesLocalStore('benchmark');
            db = (await coldStore.open())!;
            await measure(coldStore, cold, item);
            await db.close();
            db = null;
          }
        }
        final warmStore = PlacesLocalStore('benchmark');
        db = (await warmStore.open())!;
        for (var i = 0; i <= warmPasses; i++) {
          for (final item in workload(i)) {
            await measure(warmStore, i == 0 ? null : warm, item);
          }
        }
        final prebuilt = measurePrebuilt
            ? await _prebuilt(db, directory, sqlitePath, placeCount)
            : null;
        if (prebuilt != null) db = null;

        Map<String, Object> summarize(List<double> values) {
          values.sort();
          double percentile(double share) =>
              values[(values.length * share).ceil() - 1];
          return {
            'samples': values.length,
            'p50_ms': percentile(.5),
            'p90_ms': percentile(.9),
            'p95_ms': percentile(.95),
            'p99_ms': percentile(.99),
            'average_ms': values.reduce((a, b) => a + b) / values.length,
            'max_ms': values.last,
          };
        }

        Map<String, Object> summarizeOperations(_Samples samples) =>
            samples.map(
              (name, cases) => MapEntry(
                name,
                summarize(cases.values.expand((values) => values).toList()),
              ),
            );

        Map<String, Object> summarizeCases(_Samples samples) => samples.map(
          (name, cases) => MapEntry(
            name,
            cases.map((key, values) => MapEntry(key, summarize(values))),
          ),
        );

        // The benchmark prints measurements only and never logs place payloads.
        // ignore: avoid_print
        print(
          jsonEncode({
            'platform': Platform.operatingSystem,
            'fixture': publicSnapshot.isEmpty
                ? 'synthetic'
                : 'local_public_snapshot',
            'places': placeCount,
            'records': records,
            'gzip_bytes': archiveBytes,
            'sha256': digest,
            'uncompressed_bytes': expandedBytes,
            'sqlite_bytes': sqliteBytes,
            'index_bytes': stats.isEmpty ? null : indexBytes,
            'import_ms': importMs,
            'process_rss_before': rssBefore,
            'process_rss_after': rssAfter,
            'api_requests': 0,
            'prebuilt': prebuilt,
            'first_connection_passes': firstConnectionPasses,
            'warm_passes': warmPasses,
            'first_connection_latency': summarizeOperations(cold),
            'warm_latency': summarizeOperations(warm),
            'first_connection_latency_by_case': summarizeCases(cold),
            'warm_latency_by_case': summarizeCases(warm),
          }),
        );
      } finally {
        await db?.close();
        debugDefaultTargetPlatformOverride = null;
        await directory.delete(recursive: true);
      }
    },
    skip: !runBenchmark,
    timeout: const Timeout(Duration(minutes: 45)),
  );
}

Future<Map<String, Object>> _prebuilt(
  Database db,
  Directory directory,
  String path,
  int placeCount,
) async {
  await db.close();
  final prebuilt = File('${directory.path}/prebuilt.sqlite.gz');
  await File(path)
      .openRead()
      .transform(gzip.encoder)
      .pipe(prebuilt.openWrite());
  final digest = await sha256.bind(prebuilt.openRead()).single;
  final timer = Stopwatch()..start();
  expect(await sha256.bind(prebuilt.openRead()).single, digest);
  final restored = File('${directory.path}/restored.sqlite');
  await prebuilt.openRead().transform(gzip.decoder).pipe(restored.openWrite());
  final copy = await openDatabase(restored.path, readOnly: true);
  try {
    expect(
      (await copy.rawQuery('PRAGMA quick_check')).single.values.single,
      'ok',
    );
    expect(
      (await copy.rawQuery("SELECT count(*) FROM catalog WHERE kind='place'"))
          .single
          .values
          .single,
      placeCount,
    );
    expect(
      (await copy.rawQuery('SELECT count(*) FROM catalog_index'))
          .single
          .values
          .single,
      placeCount,
    );
    await copy.rawQuery(
      "SELECT rowid FROM catalog_fts WHERE catalog_fts MATCH 'pyr*' LIMIT 40",
    );
    await copy.rawQuery(
      'SELECT place_row FROM catalog_rtree WHERE north>=30 LIMIT 192',
    );
  } finally {
    await copy.close();
  }
  return {
    'gzip_bytes': await prebuilt.length(),
    'verify_and_open_ms': timer.elapsedMilliseconds,
  };
}

Stream<String> _synthetic(int places) async* {
  yield jsonEncode({
    'schema_version': 1,
    'generation': 'benchmark',
    'revision': '1',
    'cursor': 'benchmark',
    'rating_prior': {'weight': 20, 'sum': 48000, 'count': 12000},
  });
  const regionIds = ['giza', 'cairo', 'alexandria'];
  const english = [
    'Centre',
    'Bistro',
    'Cafe',
    'Gardens',
    'Pyramids Mall',
    'Bakery',
    'Club',
  ];
  const arabic = [
    'مركز',
    'مطعم',
    'قهوة',
    'الحدائق',
    'بيراميدز مول',
    'مخبز',
    'نادي',
  ];
  const areas = [
    'Maadi',
    'Mohandessin',
    'Eskendereya',
    'Dokki',
    'Giza',
    'Nasr City',
  ];
  const arabicAreas = [
    'المعادي',
    'المهندسين',
    'الإسكندرية',
    'الدقي',
    'الجيزة',
    'مدينة نصر',
  ];
  String encode(String kind, String id, Map<String, dynamic> row) =>
      jsonEncode({
        'kind': kind,
        'id': id,
        'record': {...row, 'id': id},
      });
  yield encode('category', 'cafes', {'name_en': 'Cafes', 'name_ar': 'مقاهي'});
  yield encode('category', 'shops', {'name_en': 'Shops', 'name_ar': 'متاجر'});
  yield encode('vibe', 'family', {'name_en': 'Family', 'name_ar': 'عائلي'});
  yield encode('vibe', 'quiet', {'name_en': 'Quiet', 'name_ar': 'هادئ'});
  for (var i = 0; i < areas.length; i++) {
    yield encode('area', 'area-$i', {
      'name_en': areas[i],
      'name_ar': arabicAreas[i],
      'governorate_id': regionIds[i % regionIds.length],
    });
  }
  for (var i = 0; i < places; i++) {
    final region = i % 3;
    final area = i % areas.length;
    final name = i % english.length;
    final count = i % 25;
    final sum = count * (3 + i % 3);
    yield encode('place', 'fixture-$i', {
      'name': '${english[name]} ${areas[area]} $i',
      'name_en': '${english[name]} ${areas[area]} $i',
      'name_ar': '${arabic[name]} ${arabicAreas[area]} $i',
      'governorate_id': regionIds[region],
      'area_id': 'area-$area',
      'category_id': i % 2 == 0 ? 'cafes' : 'shops',
      'vibes': [i % 5 == 0 ? 'quiet' : 'family'],
      'latitude': [29.9, 30.1, 31.0][region] + (i % 130) / 700,
      'longitude': [31.0, 31.3, 29.7][region] + (i % 70) / 500,
      'status': 'active',
      'price_level': ['budget', 'moderate', 'expensive', null][i % 4],
      'rating_statistics': {'ratingCount': count, 'ratingSum': sum},
    });
  }
}
