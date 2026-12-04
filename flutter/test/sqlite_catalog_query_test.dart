import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';

const _state = CompactCatalogState(
  generation: 'test',
  revision: '1',
  cursor: 'first',
  weight: 20,
  priorSum: 42,
  priorCount: 10,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlacesLocalStore store;
  late Database db;
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('catalog-query-');
    addTearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await db.close();
      await dir.delete(recursive: true);
    });
    await databaseFactory.setDatabasesPath(dir.path);
    store = PlacesLocalStore('catalog-query');
    db = (await store.open())!;
  });

  for (final (tier, name) in [
    ('prefix', 'Nile Garden'),
    ('infix', 'Old Nile Garden'),
  ]) {
    test(
      'dense name $tier matches retain rank and page past the fuzzy window',
      () async {
        Map<String, dynamic> place(
          String id,
          String name, {
          int ratings = 0,
          String area = 'giza',
        }) => _record('place', id, {
          ..._venue(id),
          'name': name,
          'area_id': area,
          'rating_statistics': {
            'ratingCount': ratings,
            'ratingSum': ratings * 5,
          },
        });
        await store.replaceCompactCatalog(
          Stream.fromIterable([
            for (var i = 0; i < 330; i++)
              place('venue-${i.toString().padLeft(3, '0')}', name),
            place('venue-high', name, ratings: 20),
            place('venue-exact', 'Nile'),
            place('venue-other-area', 'Nile', area: 'cairo'),
            _record('place', 'venue-alias', {
              ..._venue('venue-alias'),
              'area_id': 'giza',
              'aliases': ['Nile'],
            }),
          ]),
          checkpoint: () => _state,
        );

        const scoped = PlaceFilters(
          search: 'Nile',
          geography: (countryId: null, governorateId: null, areaId: 'giza'),
        );
        final top = await store.places(scoped, limit: 2);
        expect(top.map((row) => row['id']), ['venue-exact', 'venue-high']);
        final later = await store.places(scoped, skip: 321, limit: 2);
        expect(later.map((row) => row['id']), ['venue-319', 'venue-320']);
        final afterDirect = await store.places(scoped, skip: 332, limit: 1);
        expect(afterDirect.map((row) => row['id']), ['venue-alias']);
      },
    );
  }

  test(
    'version five keeps installed rows when the area sort index upgrades',
    () async {
      await store.replaceCompactCatalog(
        Stream.value(_record('place', 'existing', _venue('existing'))),
        checkpoint: () => _state,
      );
      await db.execute('DROP INDEX catalog_area_id');
      await db.execute(
        "CREATE INDEX catalog_area_id ON catalog(area_id) WHERE kind='place' AND data IS NOT NULL",
      );
      await db.setVersion(5);
      await db.close();
      store = PlacesLocalStore('catalog-query');
      db = (await store.open())!;
      final index = await db.rawQuery('PRAGMA index_info(catalog_area_id)');
      expect(index.map((column) => column['name']), [
        'area_id',
        'updated',
        'id',
      ]);
      expect((await store.compactState())?.cursor, _state.cursor);
      expect((await store.place('existing'))?['id'], 'existing');
    },
  );
}

Map<String, dynamic> _venue(String id) => {
  'id': id,
  'name': 'Venue $id',
  'latitude': 1.0,
  'longitude': 1.0,
  'status': 'active',
};

Map<String, dynamic> _record(
  String kind,
  String id,
  Map<String, dynamic> record,
) => {'kind': kind, 'id': id, 'record': record};
