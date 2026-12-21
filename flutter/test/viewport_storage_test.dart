import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:geolocator/geolocator.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/data/repositories/discover_repository_impl.dart';
import 'package:yalla_5roga/features/discover/data/models/suggested_place_model.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/entities/viewport_region.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';

class _Network implements NetworkInfo {
  bool online = true;
  @override
  Future<bool> get isConnected async => online;
}

class _Remote extends Fake implements DiscoverRemoteDataSource {
  final pages = <String?>[];
  int snapshotInvalidations = 0;
  int placeDetailRequests = 0;
  bool fail = false;

  @override
  Future<void> invalidateCachedCatalog() async => snapshotInvalidations++;

  @override
  Future<Map<String, dynamic>> placeRecord(
    String id, {
    bool useSnapshots = true,
  }) async {
    placeDetailRequests++;
    throw const ServerException('Unavailable', null, 404);
  }

  @override
  Future<({List<Map<String, dynamic>> rows, String? cursor})> areaPage(
    String bounds,
    String? cursor, {
    bool compact = false,
    Future<void>? cancelled,
  }) async {
    pages.add(cursor);
    if (fail && cursor != null) throw StateError('interrupted');
    return (
      rows: [
        {
          'id': cursor == null ? 'a' : 'b',
          'latitude': 1.0,
          'longitude': 1.0,
          'name': 'Venue',
          'category_id': 'cafes',
          'status': 'active',
        },
      ],
      cursor: cursor == null ? 'second' : null,
    );
  }

  @override
  SuggestedPlace parsePlace(Map<String, dynamic> r) => SuggestedPlace(
    id: r['id'],
    name: r['name'],
    area: '',
    vibe: OutingVibe.food,
    coverImageUrl: '',
    latitude: r['latitude'],
    longitude: r['longitude'],
    categoryId: r['category_id'] ?? '',
  );
}

class _Gps extends GeolocatorPlatform {
  int requests = 0;
  final pending = Completer<Position>();
  LocationPermission permission = LocationPermission.whileInUse;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    requests++;
    expect(locationSettings?.accuracy, LocationAccuracy.medium);
    return pending.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const filter = PlaceFilters(bounds: '0,0,2,2');
  final box = ViewportRegion.buffered(filter.bounds!).single;
  late Directory directory;
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp('viewport-store-');
    await databaseFactory.setDatabasesPath(directory.path);
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    for (final file
        in directory
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.db'))) {
      final db = await databaseFactory.openDatabase(file.path);
      await db.close();
    }
    await directory.delete(recursive: true);
  });
  test('byte pressure evicts stale viewport data and keeps manual downloads', () async {
    const budget = 1024 * 1024;
    final store = PlacesLocalStore('pressure', publicCacheBytes: budget);
    await store.seed('place', [_venue('manual')], detailed: true);
    final db = (await store.open())!;
    final timer = Stopwatch()..start();
    final rows = List.generate(
      310,
      (i) => {..._venue('v$i'), 'description': 'a' * 5000},
    );
    final control = PlacesLocalStore('control');
    await control.completeRegion(box, rows);
    await store.completeRegion(box, rows);
    Future<int> size(Database database) async =>
        Sqflite.firstIntValue(await database.rawQuery('PRAGMA page_count'))! *
        Sqflite.firstIntValue(await database.rawQuery('PRAGMA page_size'))!;
    final before = await size((await control.open())!);
    final after = await size(db);
    debugPrint(
      'Viewport pages $before -> $after bytes, paired writes ${timer.elapsedMilliseconds} ms',
    );
    expect(before, greaterThan(budget));
    expect(after, lessThanOrEqualTo(budget));
    expect(await store.place('manual'), isNotNull);
    expect(await store.missing(box.key), isNotEmpty);
  });

  test('upgrades version one without replacing the catalog', () async {
    final hash = sha256.convert(utf8.encode('old-origin')).toString();
    final path = '${directory.path}/places-v1-$hash.db';
    final old = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE catalog(kind TEXT,id TEXT,data TEXT, PRIMARY KEY(kind,id))',
          );
          await db.insert('catalog', {
            'kind': 'category',
            'id': 'cafes',
            'data': '{"id":"cafes"}',
          });
        },
      ),
    );
    await old.close();
    final store = PlacesLocalStore('old-origin');
    expect(await store.definitions('category'), [
      {'id': 'cafes'},
    ]);
    expect(await store.missing(filter.bounds!), isNotEmpty);
  });

  for (final extensions in [true, false]) {
    test(
      'complete catalog combines search and filters (extensions: $extensions)',
      () async {
        final store = PlacesLocalStore(
          'complete',
          useIndexExtensions: extensions,
        );
        await store.replaceCompactCatalog(
          Stream.fromIterable([
            _record('category', 'mall', {
              'name_en': 'Malls',
              'name_ar': 'مولات',
            }),
            _record('governorate', 'giza', {
              'name_en': 'Giza',
              'name_ar': 'الجيزة',
            }),
            _record('governorate', 'alex', {
              'name_en': 'Alexandria',
              'name_ar': 'الإسكندرية',
            }),
            _record('vibe', 'family', {
              'name_en': 'Family',
              'name_ar': 'عائلي',
            }),
            _record('place', 'giza-mall', {
              ..._venue('giza-mall'),
              'name': 'Pyramids Mall',
              'name_ar': 'بيراميدز مول',
              'category_id': 'mall',
              'category_group_id': 'shopping',
              'governorate_id': 'giza',
              'vibes': ['family'],
              'price_level': 'budget',
              'rating_statistics': {'ratingCount': 8, 'ratingSum': 35},
            }),
            _record('place', 'alex-mall', {
              ..._venue('alex-mall'),
              'name': 'Pyramids Mall',
              'name_ar': 'بيراميدز مول',
              'category_id': 'mall',
              'category_group_id': 'shopping',
              'governorate_id': 'alex',
              'vibes': ['family'],
              'price_level': 'moderate',
              'rating_statistics': {'ratingCount': 2, 'ratingSum': 10},
              'latitude': 31.2,
              'longitude': 29.9,
            }),
            _record('place', 'unrated', {
              ..._venue('unrated'),
              'name': 'Pyramids Cafe',
              'price_level': null,
            }),
          ]),
          checkpoint: () => _state('1'),
        );
        final remote = _Remote();
        final repository = DiscoverRepositoryImpl(
          remote: remote,
          networkInfo: _Network()..online = false,
          local: store,
        );
        final coverage = await repository.catalogCoverage();
        expect(coverage.complete, isTrue);
        expect(
          (await PlacesLocalStore(
            'complete',
            useIndexExtensions: extensions,
          ).catalogCoverage()).revision,
          '1',
        );
        final matches = await repository.localPlaces(
          const PlaceFilters(
            search: 'Piramids Mall',
            geography: (countryId: null, governorateId: 'alex', areaId: null),
            categoryGroups: {'shopping'},
            vibes: {'family'},
            budgets: {'medium'},
            minRating: 4.5,
          ),
        );
        expect(matches.places.map((place) => place.id), ['alex-mall']);
        final arabic = await store.places(
          const PlaceFilters(search: 'بيراميدز مول', minRating: 4),
        );
        expect(arabic.map((place) => place['id']).toSet(), {
          'giza-mall',
          'alex-mall',
        });
        final prefix = await store.places(const PlaceFilters(search: 'pyr'));
        expect(prefix.map((place) => place['id']), contains('giza-mall'));
        final viewport = await repository
            .viewport(
              const PlaceFilters(bounds: '29,30,31,32'),
              cancelled: Completer<void>().future,
            )
            .toList();
        expect(viewport.single.map((place) => place.id), ['alex-mall']);
        expect(remote.pages, isEmpty);
      },
    );
  }

  test(
    'interrupted or incomplete snapshot never replaces the installed catalog',
    () async {
      final store = PlacesLocalStore('interrupted');
      final old = _state('1');
      await store.replaceCompactCatalog(
        Stream.value(_record('place', 'old', _venue('old'))),
        checkpoint: () => old,
        expectedRecords: 1,
        expectedPlaces: 1,
      );
      Stream<Map<String, dynamic>> interrupted() async* {
        yield _record('place', 'new', _venue('new'));
        throw const FormatException('Interrupted transfer');
      }

      await expectLater(
        store.replaceCompactCatalog(
          interrupted(),
          checkpoint: () => _state('2'),
        ),
        throwsFormatException,
      );
      await expectLater(
        store.replaceCompactCatalog(
          Stream.value(_record('place', 'new', _venue('new'))),
          checkpoint: () => _state('2'),
          expectedRecords: 2,
          expectedPlaces: 2,
        ),
        throwsFormatException,
      );
      expect((await store.catalogCoverage()).revision, '1');
      expect(await store.place('old'), isNotNull);
      expect(await store.place('new'), isNull);
    },
  );

  test('a stale replacement preserves the newer committed catalog', () async {
    final store = PlacesLocalStore('stale-replacement');
    await store.replaceCompactCatalog(
      Stream.value(_record('place', 'new', _venue('new'))),
      checkpoint: () => _state('3'),
    );
    await expectLater(
      store.replaceCompactCatalog(
        Stream.value(_record('place', 'old', _venue('old'))),
        checkpoint: () => _state('2'),
      ),
      throwsFormatException,
    );
    expect((await store.catalogCoverage()).revision, '3');
    expect(await store.place('new'), isNotNull);
    expect(await store.place('old'), isNull);
  });

  test(
    'rebuilds a corrupt public database without losing private places',
    () async {
      const origin = 'corrupt-public-catalog';
      final store = PlacesLocalStore(origin);
      await store.replaceCompactCatalog(
        Stream.value(_record('place', 'old', _venue('old'))),
        checkpoint: () => _state('1'),
      );
      await store.savePrivate('owner', 'private:keep', 'Keep', 1, 1, '', '');
      final db = (await store.open())!;
      final path = db.path;
      await db.close();
      await File(path).writeAsString('unreadable public catalog', flush: true);

      final reopened = PlacesLocalStore(origin);
      expect((await reopened.catalogCoverage()).complete, isFalse);
      await reopened.replaceCompactCatalog(
        Stream.value(_record('place', 'new', _venue('new'))),
        checkpoint: () => _state('2'),
      );
      expect((await reopened.catalogCoverage()).revision, '2');
      expect(await reopened.place('new'), isNotNull);
      expect(
        (await reopened.privatePlaces('owner', filter)).single['id'],
        'private:keep',
      );
    },
  );

  for (final interrupted in [
    CatalogArtifactPhase.decompressing,
    CatalogArtifactPhase.installing,
    CatalogArtifactPhase.indexing,
    CatalogArtifactPhase.validating,
    CatalogArtifactPhase.activating,
  ]) {
    test(
      'recovers the SQLite activation checkpoint after ${interrupted.name}',
      () async {
        const origin = 'recover-staging';
        final store = PlacesLocalStore(origin);
        await store.replaceCompactCatalog(
          Stream.value(_record('place', 'old', _venue('old'))),
          checkpoint: () => _state('1'),
        );
        await store.savePrivate('owner', 'private:keep', 'Keep', 1, 1, '', '');
        final row = _record('place', 'new', _venue('new'));
        await expectLater(
          store.replaceCompactCatalog(
            Stream.value(row),
            checkpoint: () => _state('2'),
            stagedIdentity: 'verified-artifact',
            expectedRecords: 1,
            expectedPlaces: 1,
            onPhase: (phase) async {
              if (phase == interrupted) {
                throw StateError('simulated interruption');
              }
            },
          ),
          throwsStateError,
        );
        await (await store.open())!.close();

        final reopened = PlacesLocalStore(origin);
        expect((await reopened.catalogCoverage()).revision, '1');
        expect(await reopened.place('old'), isNotNull);
        expect(await reopened.place('new'), isNull);
        var reads = 0;
        Stream<Map<String, dynamic>> records() async* {
          reads++;
          yield row;
        }

        await reopened.replaceCompactCatalog(
          records(),
          checkpoint: () => _state('2'),
          stagedIdentity: 'verified-artifact',
          expectedRecords: 1,
          expectedPlaces: 1,
        );
        expect(
          reads,
          interrupted == CatalogArtifactPhase.decompressing ||
                  interrupted == CatalogArtifactPhase.installing
              ? 1
              : 0,
        );
        expect((await reopened.catalogCoverage()).revision, '2');
        expect(await reopened.place('old'), isNull);
        expect(await reopened.place('new'), isNotNull);
        expect(
          (await reopened.privatePlaces('owner', filter)).single['id'],
          'private:keep',
        );
      },
    );
  }

  test('continues indexing after an already committed stage batch', () async {
    const origin = 'recover-index-batch';
    const total = 800;
    final store = PlacesLocalStore(origin);
    final rows = [
      for (var i = 0; i < total; i++)
        _record('place', 'place-$i', _venue('place-$i')),
    ];
    var committed = 0;
    await expectLater(
      store.replaceCompactCatalog(
        Stream.fromIterable(rows),
        checkpoint: () => _state('2'),
        stagedIdentity: 'verified-artifact',
        expectedPlaces: total,
        onIndexed: (places) {
          expect(places, inExclusiveRange(0, total));
          committed = places;
          throw StateError('simulated interruption after the first batch');
        },
      ),
      throwsStateError,
    );
    expect((await store.catalogCoverage()).complete, isFalse);
    final db = (await store.open())!;
    final indexed = await db.rawQuery(
      'SELECT count(*) AS count FROM catalog_index',
    );
    expect(indexed.single['count'], committed);
    await db.close();
    final reopened = PlacesLocalStore(origin);
    final progress = <int>[];
    await reopened.replaceCompactCatalog(
      const Stream.empty(),
      checkpoint: () => throw StateError('should use the staged state'),
      stagedIdentity: 'verified-artifact',
      expectedPlaces: total,
      onIndexed: progress.add,
    );
    expect(progress.first, greaterThan(committed));
    expect(progress.last, total);
    expect((await reopened.catalogCoverage()).revision, '2');
  });
  test(
    'catalog activation evicts stale optional place detail fields',
    () async {
      final store = PlacesLocalStore('stale-details');
      final summary = _venue('a');
      final unrelated = _venue('b');
      final initial = _state('1');
      await store.replaceCompactCatalog(
        Stream.fromIterable([
          _record('place', 'a', summary),
          _record('place', 'b', unrelated),
        ]),
        checkpoint: () => initial,
      );
      await store.seed('place', [
        {...summary, 'description': 'Old description'},
        {...unrelated, 'description': 'Unchanged description'},
      ], detailed: true);
      expect((await store.place('a'))?['description'], 'Old description');
      final afterDelta = _state('2');
      await store.applyCompactChanges(initial, afterDelta, [
        _record('place', 'a', {...summary, 'name': 'Renamed'}),
      ]);
      expect((await store.place('a'))?['name'], 'Renamed');
      expect((await store.place('a'))?['description'], isNull);
      expect((await store.place('b'))?['description'], 'Unchanged description');

      await store.replaceCompactCatalog(
        Stream.fromIterable([
          _record('place', 'a', summary),
          _record('place', 'b', {...unrelated, 'name': 'Another name'}),
        ]),
        checkpoint: () => _state('3'),
      );
      expect((await store.place('b'))?['name'], 'Another name');
      expect((await store.place('b'))?['description'], isNull);
    },
  );

  test(
    'a temporary closure survives full and incremental catalog installs',
    () async {
      final store = PlacesLocalStore('temporary-closure');
      Map<String, dynamic> closed(String id) => {
        ..._venue(id),
        'status': 'temporarily_closed',
      };
      await store.replaceCompactCatalog(
        Stream.value(_record('place', 'a', closed('a'))),
        checkpoint: () => _state('1'),
        expectedRecords: 1,
        expectedPlaces: 1,
      );
      await store.applyCompactChanges(_state('1'), _state('2'), [
        _record('place', 'b', closed('b')),
      ]);
      expect((await store.place('a'))?['status'], 'temporarily_closed');
      expect((await store.place('b'))?['status'], 'temporarily_closed');
    },
  );

  test(
    'an unpublished venue is removed after forced online revalidation',
    () async {
      final store = PlacesLocalStore('origin');
      await store.seed('place', [
        {
          'id': 'withdrawn',
          'name': 'Withdrawn',
          'latitude': 1.0,
          'longitude': 1.0,
          'status': 'active',
          'place_images': [],
        },
      ], detailed: true);
      final repository = DiscoverRepositoryImpl(
        remote: _Remote(),
        networkInfo: _Network(),
        local: store,
      );

      final result = await repository.getPlace('withdrawn', forceRefresh: true);

      expect(result.isLeft(), isTrue);
      expect(await store.place('withdrawn'), isNull);
    },
  );

  test('canonical venue ids and approved bundled pin survive projection', () {
    final venue = SuggestedPlaceModel.fromJson({
      ..._venue('physical-branch'),
      'area_id': 'area-id',
      'governorate_id': 'governorate-id',
      'country_id': 'country-id',
      'category_id': 'beaches',
      'map_pin_asset_key': 'assets/map/pins/outdoor_attractions.png',
      'price_level': null,
      'place_prices': [
        {'label': 'invalid'},
        {'label': 'Valid ticket', 'amount': '12.50', 'currency': 'EGP'},
      ],
    });
    final place = Place.fromJson(venue.toOutingPlace().copyWith().toJson());
    final features =
        YallaMapMarkers.collection([place], language: 'en')['features'] as List;

    expect(place.id, 'physical-branch');
    expect(place.areaId, 'area-id');
    expect(place.governorateId, 'governorate-id');
    expect(place.countryId, 'country-id');
    expect(features.single['properties']['icon'], 'yalla-outdoor_attractions');
    expect(venue.hasKnownPrice, isFalse);
    expect(venue.prices.single.amount, 12.50);
  });

  test(
    'offline catalog intersects canonical geography and viewport bounds',
    () async {
      final store = PlacesLocalStore('origin');
      const geography = (
        countryId: 'country',
        governorateId: 'gov',
        areaId: 'area',
      );
      final filters = filter.copyWith(geography: geography);
      final row = {
        ..._venue('selected'),
        'country_id': 'country',
        'governorate_id': 'gov',
        'area_id': 'area',
      };
      await store.seed('place', [
        row,
        {...row, 'id': 'outside-area', 'area_id': 'other-area'},
        {...row, 'id': 'outside-bounds', 'latitude': 8.0},
        _venue('legacy'),
      ]);

      expect(filters.query(), containsPair('country_id', 'country'));
      expect(filters.query(), containsPair('governorate_id', 'gov'));
      expect(filters.query(), containsPair('area_id', 'area'));
      expect(
        filters.matches(SuggestedPlaceModel.fromJson(row).toOutingPlace()),
        isTrue,
      );
      expect((await store.places(filters)).map((row) => row['id']), [
        'selected',
      ]);
    },
  );

  test(
    'automatic eviction invalidates coverage and preserves manual downloads',
    () async {
      final store = PlacesLocalStore('origin', maxViewportRows: 1);
      const far = ViewportRegion(10, 10, 11, 11);
      final downloaded = {
        'id': 'download',
        'name': 'Offline',
        'latitude': 10.6,
        'longitude': 10.6,
        'status': 'active',
        'place_images': [],
      };
      final old = {
        'id': 'old',
        'name': 'Old',
        'latitude': 10.5,
        'longitude': 10.5,
        'status': 'active',
      };
      await store.completeRegion(far, [downloaded, old]);
      await store.seed('place', [downloaded], detailed: true);
      await store.completeRegion(box, [
        {'id': 'visible', 'name': 'Visible', 'latitude': 1.0, 'longitude': 1.0},
      ]);
      await store.evictOutside(filter.bounds!);
      expect(await store.place('old'), isNull);
      expect(await store.place('download'), isNotNull);
      expect(await store.place('visible'), isNotNull);
      expect(await store.missing(far.key), isNotEmpty);
    },
  );

  test(
    'buffer wraps at the date line, subtraction leaves only new coverage',
    () {
      final parts = ViewportRegion.buffered('179,-1,-179,1');
      expect(parts.length, 2);
      expect(parts.first.east, 180);
      expect(parts.last.west, -180);
      expect(box.subtract(box), isEmpty);
      expect(
        ViewportRegion.buffered('-180,-85,180,85').single.key,
        '-180.0,-90.0,180.0,90.0',
      );
    },
  );
  test('partial cursor traversal leaves old rows and coverage intact; restart and filters reuse SQLite', () async {
    final remote = _Remote(), net = _Network();
    final store = PlacesLocalStore('origin');
    final repo = DiscoverRepositoryImpl(
      remote: remote,
      networkInfo: net,
      local: store,
    );
    final cancel = Completer<void>();
    Stream<List<SuggestedPlace>> stream() =>
        repo.viewport(filter, cancelled: cancel.future);
    remote.fail = true;
    await expectLater(stream().toList(), throwsStateError);
    expect(await store.missing(filter.bounds!), isNotEmpty);
    expect(await store.places(filter), isEmpty);
    remote.fail = false;
    await Future.wait([stream().toList(), stream().toList()]);
    expect(remote.pages, [null, 'second', null, 'second']);
    expect(await store.missing('0.1,0.1,2.1,2.1'), isEmpty);
    await (await store.open())!.close();
    final reopened = PlacesLocalStore('origin');
    final restart = DiscoverRepositoryImpl(
      remote: remote,
      networkInfo: net,
      local: reopened,
    );
    expect(
      (await restart
              .viewport(
                filter.copyWith(categories: {'cafes'}),
                cancelled: cancel.future,
              )
              .first)
          .length,
      2,
    );
    net.online = false;
    expect(
      (await restart.viewport(filter, cancelled: cancel.future).last).length,
      2,
    );
    expect(remote.pages.length, 4);
    cancel.complete();
  });
  test('authoritative empty region removes only scoped public rows and survives reopen', () async {
    final store = PlacesLocalStore('origin');
    final far = ViewportRegion(10, 10, 11, 11);
    await store.completeRegion(far, [
      {'id': 'far', 'name': 'Far', 'latitude': 10.5, 'longitude': 10.5},
    ]);
    await store.completeRegion(box, [
      {'id': 'old', 'name': 'Old', 'latitude': 1.0, 'longitude': 1.0},
    ]);
    await store.savePrivate('alice', 'private:x', 'Garden', 1, 1, 'parks', '');
    await store.savePrivate('bob', 'private:x', 'Other', 1, 1, '', '');
    await store.savePrivate('alice', 'private:x', 'Renamed', 1, 1, 'parks', '');
    await expectLater(
      store.savePrivate('alice', 'private:y', 'Duplicate', 1, 1, '', ''),
      throwsA(isA<DatabaseException>()),
    );
    await store.completeRegion(box, []);
    expect(await store.place('old'), isNull);
    expect(await store.place('far'), isNotNull);
    expect(await store.missing(filter.bounds!), isEmpty);
    expect(
      (await store.privatePlaces('alice', filter)).single['name'],
      'Renamed',
    );
    await store.deletePrivate('bob', 'private:x');
    expect(await store.privatePlaces('bob', filter), isEmpty);
    expect(await store.privatePlaces('alice', filter), hasLength(1));
  });
  test('simultaneous GPS consumers share a balanced fix and permission revocation wins over cache', () async {
    final platform = GeolocatorPlatform.instance;
    final gps = _Gps();
    GeolocatorPlatform.instance = gps;
    addTearDown(() => GeolocatorPlatform.instance = platform);
    const service = MapLocation();
    final a = service.locateFix(requestPermission: false),
        b = service.locateFix(requestPermission: false);
    await Future<void>.delayed(Duration.zero);
    expect(gps.requests, 1);
    gps.pending.complete(
      Position(
        longitude: 0,
        latitude: 0,
        timestamp: DateTime.now(),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );
    expect(await a, await b);
    expect(
      (await service.locateFix(requestPermission: false)).point,
      isNotNull,
    );
    expect(gps.requests, 1);
    gps.permission = LocationPermission.denied;
    expect((await service.locateFix(requestPermission: false)).point, isNull);
  });
}

Map<String, dynamic> _venue(String id) => {
  'id': id,
  'name': 'Venue $id',
  'latitude': 1.0,
  'longitude': 1.0,
  'status': 'active',
};

CompactCatalogState _state(String revision) =>
    CompactCatalogState.fromWire(_page(revision, const []));

Map<String, dynamic> _page(
  String revision,
  List<Map<String, dynamic>> changes, {
  bool more = false,
}) => {
  'schema_version': 1,
  'generation': 'g1',
  'revision': revision,
  'cursor': 'cursor-$revision',
  'has_more': more,
  'changes': changes,
  'rating_prior': {'weight': 20, 'sum': 42, 'count': 10},
};

Map<String, dynamic> _record(
  String kind,
  String id,
  Map<String, dynamic>? data,
) => {
  'kind': kind,
  'id': id,
  'record': data == null ? null : {...data, 'id': id},
};
