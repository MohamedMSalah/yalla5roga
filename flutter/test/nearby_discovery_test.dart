import 'dart:async';

import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:yalla_5roga/features/discover/data/repositories/discover_repository_impl.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/data/models/suggested_place_model.dart';
import 'package:yalla_5roga/core/network/network_info.dart';

import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/data/datasources/retained_places.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discovery_cells.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';

PlaceRow row(int i) => {
  'id': '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
  'name': 'مقهى الإسكندرية $i',
  'name_en': 'Alexandria Cafe $i',
  'category_id': 'cafes',
  'latitude': 30.001 + i % 100 * .00001,
  'longitude': 31.001,
  'area_id': '00000000-0000-4000-8000-000000000011',
  'governorate_id': '00000000-0000-4000-8000-000000000012',
  'map_pin_asset_key': 'assets/map/pins/cafes.png',
  'vibes': ['food', 'friends'],
};
PlaceRow snapshot(int n, int start) => {
  'reset': true,
  'revision': 'v$start',
  'cursor': 'c$start',
  'limited': true,
  'rows': List.generate(n, (i) => row(i + start)),
  'removed': [],
};

class _Network implements NetworkInfo {
  bool online = true;
  @override
  Future<bool> get isConnected async => online;
}

class _Remote extends Fake implements DiscoverRemoteDataSource {
  final requests = <String>[];
  @override
  SuggestedPlace parsePlace(PlaceRow json) =>
      SuggestedPlaceModel.fromJson(json);
  @override
  Future<PlaceRow> compact(
    PlaceRow body, {
    bool history = false,
    Future<void>? cancelled,
  }) async {
    requests.add(history ? 'history' : body['mode'] as String);
    if (history)
      return {
        'reset': true,
        'cursor': 'history',
        'rows': [
          {...row(1), 'available': true, 'visited': true},
        ],
      };
    if (body['mode'] == 'nearby') return snapshot(2, 1);
    final result = {
      ...row(77),
      'name': 'Distant museum',
      'latitude': 31.201,
      'longitude': 29.901,
    };
    if (body['mode'] == 'cells')
      return {
        'revision': 'v1',
        'pages': [
          for (final _ in body['cells'] as List)
            {
              'rows': [result],
              'limited': false,
            },
        ],
      };
    return {
      'rows': [result],
      'limited': false,
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('storage pressure preserves saved and current places', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('nearby-pressure-');
    await databaseFactory.setDatabasesPath(dir.path);
    final local = PlacesLocalStore('pressure', nearbyOnly: true);
    final cache = RetainedPlaces(local);
    final db = (await cache.ready())!;
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
    await cache.apply('A', snapshot(2500, 1), history: false, anchor: 'first');
    await cache.apply('A', {
      'reset': true, 'cursor': 'saved',
      'rows': [{...row(2), 'saved': true, 'available': true}],
    }, history: true);
    await cache.apply('A', {...snapshot(2, 4000), 'revision': 'v1'},
        history: false, anchor: 'second');
    expect(await db.query('retained', where: 'nearby=2'), hasLength(2500));
    final small = RetainedPlaces(local, target: await cache.bytes());
    await small.apply('A', {
      'reset': false, 'cursor': 'next', 'revision': 'v2', 'rows': [],
    }, history: false, anchor: 'second', cursor: 'c4000');
    expect(await db.query('retained'), hasLength(3));
    expect(await db.query('retained', where: 'saved=1'), hasLength(1));
    expect((await small.state('A'))!['cursor'], 'next');
    expect(await small.bytes(), lessThan(small.target));
  });

  test('actual movement drives retention while distant map and search stay transient', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('nearby-app-');
    await databaseFactory.setDatabasesPath(dir.path);
    final store = PlacesLocalStore('app', nearbyOnly: true);
    final remote = _Remote(), network = _Network();
    final repo = DiscoverRepositoryImpl(
      remote: remote,
      networkInfo: network,
      local: store,
      accountId: () => 'A',
    );
    await repo.checkCatalogVersion();
    expect(remote.requests, ['history']);
    await repo.actualPosition(30, 31);
    await repo.actualPosition(30.0001, 31);
    expect(remote.requests, ['history', 'history', 'nearby']);
    final cancel = Completer<void>();
    const away = PlaceFilters(bounds: '29.9,31.2,29.909,31.209');
    final view = await repo.nearbyPages(away, cancel.future, null).last;
    expect(view.places.single.id, row(77)['id']);
    const search = PlaceFilters(search: 'museum');
    expect(
      (await repo.nearbyPages(search, cancel.future, null).last)
          .places
          .single
          .name,
      'Distant museum',
    );
    final db = (await store.open())!;
    expect(await db.query('retained'), hasLength(2));
    expect(await db.query('catalog', where: "kind='place'"), isEmpty);
    network.online = false;
    final offline = await repo.nearbyPages(away, cancel.future, null).last;
    expect(offline.offline, isTrue);
    expect(offline.places, hasLength(2));
    expect(
      (await repo.nearbyPages(search, cancel.future, null).last).places,
      isEmpty,
    );
    expect(remote.requests, [
      'history',
      'history',
      'nearby',
      'cells',
      'search',
    ]);
    cancel.complete();
    await db.close();
  });
  test('movement, overlapping reasons, rollback, tombstones, owner isolation and file sizes', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('nearby-');
    await databaseFactory.setDatabasesPath(dir.path);
    final legacy = PlacesLocalStore('host');
    final db = (await legacy.open())!;
    await legacy.seed('place', [row(0)]);
    await legacy.savePrivate('A', 'private:1', 'personal', 30, 31, 'cafes', '');
    await db.close();
    final local = PlacesLocalStore('host', nearbyOnly: true);
    final kept = RetainedPlaces(local);
    final sql = (await kept.ready())!;
    expect(await sql.query('catalog', where: "kind='place'"), isEmpty);
    expect(await local.privatePlaces('A', const PlaceFilters()), hasLength(1));
    await kept.apply('A', snapshot(3, 0), history: false);
    await kept.apply('A', {
      'reset': true,
      'cursor': 'history',
      'rows': [
        {...row(0), 'visited': true},
        row(1),
      ],
    }, history: true);
    expect(await sql.query('retained'), hasLength(3));
    expect((await sql.query('retained', orderBy: 'id'))[1]['visited'], 0);
    await expectLater(
      kept.apply('A', {
        'reset': true,
        'cursor': 'bad',
        'revision': 'bad',
        'removed': [],
        'rows': [
          row(6),
          {'id': 'broken'},
        ],
      }, history: false),
      throwsA(anything),
    );
    expect((await kept.state('A'))!['cursor'], 'c0');
    expect(await sql.query('retained'), hasLength(3));
    await kept.apply(
      'A',
      {
        'reset': false,
        'cursor': 'd',
        'revision': 'd',
        'rows': [
          row(4),
          {...row(2), 'name': 'updated'},
        ],
        'removed': [row(0)['id'], row(1)['id']],
      },
      history: false,
      cursor: 'c0',
    );
    await kept.apply('A', {
      'reset': true,
      'cursor': 'history',
      'rows': [
        {...row(0), 'available': false, 'visited': true},
        row(1),
      ],
    }, history: true);
    expect(
      await kept.query('A', const PlaceFilters(search: 'updated')),
      hasLength(1),
    );
    expect(
      await kept.query('A', const PlaceFilters(search: 'الاسكندريه')),
      hasLength(2),
    );
    expect(await kept.query('B', const PlaceFilters()), isEmpty);
    expect((await sql.query('retained', orderBy: 'id')).first['visited'], 1);
    await expectLater(
      kept.apply(
        'A',
        snapshot(2, 10)..['reset'] = false,
        history: false,
        cursor: 'old',
      ),
      throwsStateError,
    );
    final low = RetainedPlaces(local, target: 100);
    await expectLater(
      low.apply('A', snapshot(1, 0), history: false),
      throwsStateError,
    );
    expect((await kept.state('A'))!['cursor'], 'd');
    for (final population in [10000, 50000, 100000, 300000, 500000, 1000000]) {
      final watch = Stopwatch()..start();
      await kept.apply('A', snapshot(5000, population), history: false);
      final elapsed = watch.elapsedMilliseconds;
      expect(
        await kept.query('A', const PlaceFilters(search: 'alexandria')),
        hasLength(160),
      );
      expect(
        Sqflite.firstIntValue(
          await sql.rawQuery('select count(*) from retained'),
        ),
        5002,
      );
      final tail = await kept.query(
        'A',
        const PlaceFilters(),
        skip: 5000,
        cap: 51,
      );
      expect(
        tail,
        hasLength(1),
      ); // One suppressed historical record is unavailable.
      final bytes = await kept.bytes();
      expect(bytes, inInclusiveRange(1, 100000000));
      debugPrint(
        'offset=$population rows=5002 bytes=$bytes importMs=$elapsed searchMs=${watch.elapsedMilliseconds - elapsed} main=${await File(sql.path).length()} free=${await sql.rawQuery("PRAGMA freelist_count")}',
      );
    }
    await kept.apply('A', snapshot(2, 2), history: false, anchor: 'a');
    await kept.apply(
      'A',
      snapshot(2, 8)..['revision'] = 'v2',
      history: false,
      anchor: 'b',
    );
    expect(await sql.query('retained', where: 'nearby=2'), hasLength(2));
    await kept.apply('A', {
      'reset': true,
      'cursor': 'saved',
      'rows': [
        {...row(40000), 'outing': false, 'saved': true},
        {...row(40001), 'outing': false, 'upcoming': true},
        {...row(40002), 'outing': false, 'referenced': true},
      ],
    }, history: true);
    for (var i = 0; i < 27; i++) {
      await kept.apply('A', snapshot(1000, i * 1100), history: false);
      expect(await sql.query('retained', where: 'saved+upcoming+referenced=1'), hasLength(3));
      expect(Sqflite.firstIntValue(await sql.rawQuery('SELECT count(*) FROM retained')), 1003);
      if (i == 0 || i == 26) debugPrint('movement=$i rows=1003 bytes=${await kept.bytes()}');
    }
    await kept.apply('A', snapshot(5000, 0), history: false);
    debugPrint('saved rows=5003 bytes=${await kept.bytes()}');
    await kept.apply('A', {'reset':true,'cursor':'drop','rows':[]},history:true);
    expect(await sql.query('retained', where: 'saved+upcoming+referenced>0'), isEmpty);
    await kept.switchAccount('B');
    expect(await sql.query('retained'), isEmpty);
    await sql.close();
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('real pilot package when supplied', () async {
    const path = String.fromEnvironment('NEARBY_FIXTURE');
    if (path.isEmpty) return;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('real-nearby-');
    await databaseFactory.setDatabasesPath(dir.path);
    final local = PlacesLocalStore('pilot', nearbyOnly: true);
    final store = RetainedPlaces(local);
    final sql = (await store.ready())!;
    final reply = jsonDecode(await File(path).readAsString()) as PlaceRow;
    final watch = Stopwatch()..start();
    final small = {...reply, 'rows': (reply['rows'] as List).take(1000).toList()};
    await store.apply(null, small, history: false);
    debugPrint('initial sample rows=${small['rows'].length} bytes=${await store.bytes()}');
    watch.reset();
    await store.apply(null, reply, history: false);
    final elapsed = watch.elapsedMilliseconds;
    final count = Sqflite.firstIntValue(
      await sql.rawQuery('select count(*) from retained'),
    );
    expect(count, (reply['rows'] as List).length);
    debugPrint(
      'real rows=$count importMs=$elapsed main=${await File(sql.path).length()} bytes=${await store.bytes()}',
    );
    final centers = File('${File(path).parent.path}/centers.json');
    if (await centers.exists()) {
      final views = jsonDecode(await centers.readAsString()) as List;
      expect(views, hasLength(27));
      final before = await store.bytes();
      var calls = 0;
      final cache = DiscoveryCells((request) async {
        calls++;
        return {
          'revision': 'v1',
          'pages': [for (final _ in request['cells'] as List)
            {'rows': (reply['rows'] as List).take(160).toList(), 'limited': true}],
        };
      });
      for (final view in views) {
        final x = view['longitude'] as num, y = view['latitude'] as num;
        await cache.read(PlaceFilters(bounds: '${x-.01},${y-.01},${x+.01},${y+.01}'), () => false);
      }
      expect(cache.bytes, lessThanOrEqualTo(cache.budget));
      expect(cache.length, lessThanOrEqualTo(cache.maxEntries));
      expect(await store.bytes(), before);
      debugPrint('governorates=27 calls=$calls entries=${cache.length} estimate=${cache.bytes} persistentDelta=0');
    }
    final times = <int>[];
    for (var i = 0; i < 30; i++) {
      final timer = Stopwatch()..start();
      await store.query(null, const PlaceFilters(search: 'coffee'));
      times.add(timer.elapsedMicroseconds);
    }
    times.sort();
    debugPrint('local search us p50=${times[14]} p95=${times[28]} p99=${times[29]}');
    await for (final file in dir.list(recursive: true)) {
      if (file is File) debugPrint('cache file ${file.uri.pathSegments.last} bytes=${await file.length()}');
    }
    await sql.close();
  }, skip: const String.fromEnvironment('NEARBY_FIXTURE').isEmpty);

  test(
    'eastward pan fills spare slots and reuses the predicted cell',
    () async {
      final batches = <List>[];
      final cache = DiscoveryCells((request) async {
        final cells = request['cells'] as List;
        batches.add(cells);
        return {
          'revision': '1',
          'pages': [
            for (var i = 0; i < cells.length; i++)
              {'rows': [], 'limited': i > 0},
          ],
        };
      });
      for (final bounds in [
        '31.001,30.001,31.009,30.009',
        '31.011,30.001,31.019,30.009',
        '31.021,30.001,31.029,30.009',
      ]) {
        final page = await cache.read(
          PlaceFilters(bounds: bounds),
          () => false,
        );
        if (batches.length == 2 && bounds.startsWith('31.011'))
          expect(page.limited, isFalse);
      }
      expect(batches, hasLength(2));
      expect(batches.last, [
        [0, 3101, 3000],
        [0, 3102, 3000],
      ]);
    },
  );
  test(
    'bounded cells coalesce, signal density and skip superseded movement',
    () async {
      var calls = 0;
      final cache = DiscoveryCells(
        (request) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 4));
          return {
            'revision': '1',
            'pages': [
              for (final _ in request['cells'] as List)
                {
                  'rows': [row(0)],
                  'limited': true,
                },
            ],
          };
        },
        maxEntries: 2,
        budget: 20000,
      );
      const f = PlaceFilters(bounds: '31,30,31.009,30.009');
      final pages = await Future.wait([
        cache.read(f, () => false),
        cache.read(f, () => false),
        cache.read(f, () => true),
      ]);
      expect(calls, 1);
      expect(pages.first.rows, hasLength(1));
      expect(pages.last.rows, isEmpty);
      expect(pages.first.limited, isTrue);
      for (var i = 32; i < 42; i++) {
        await cache.read(
          PlaceFilters(bounds: '$i,30,$i.009,30.009'),
          () => false,
        );
      }
      expect(cache.length, lessThanOrEqualTo(2));
      expect(cache.bytes, lessThan(20000));
      await cache.read(f, () => false);
      expect(calls, 12);
      debugPrint(
        'cells calls=$calls entries=${cache.length} estimate=${cache.bytes}',
      );
    },
  );
}
