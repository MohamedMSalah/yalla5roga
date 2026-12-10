import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keyset walks ties and excludes earlier geographic rings', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final folder = await Directory.systemTemp.createTemp('discover-keyset-');
    addTearDown(() => folder.delete(recursive: true));
    await databaseFactory.setDatabasesPath(folder.path);
    final store = PlacesLocalStore('keyset');
    final db = (await store.open())!;
    addTearDown(db.close);

    final venues = [
      for (var i = 0; i < 67; i++)
        {
          'id': 'p${i.toString().padLeft(3, '0')}',
          'name': 'Pyramids Mall $i',
          'latitude': 30.0,
          'longitude': i < 62 ? 31.0 : 31.2,
          'category_id': i == 6 ? 'park' : 'mall',
          'updated_at': '2026-11-01T00:00:00Z',
          'place_images': [
            {'image_url': 'https://example.com/gallery.jpg'},
          ],
        },
    ];
    Future<void> install(String revision) => store.replaceCompactCatalog(
      Stream.fromIterable([
        for (final venue in venues)
          {'kind': 'place', 'id': venue['id'], 'record': venue},
      ]),
      checkpoint: () => CompactCatalogState(
        generation: 'fixture',
        revision: revision,
        cursor: revision,
        weight: 8,
        priorSum: 0,
        priorCount: 0,
      ),
    );
    await install('1');
    final inner = DiscoverViewport.parse('30.8,29.9,31.1,30.1')!;
    final outer = DiscoverViewport.parse('30.7,29.8,31.3,30.2')!;
    const filters = PlaceFilters(categories: {'mall'}, search: 'Piramids Mall');

    final first = await store.browsePage(filters, viewport: inner);
    expect(first.rows, hasLength(20));
    expect(first.next, isNotNull);
    expect(first.rows.first.containsKey('place_images'), isFalse);
    final withoutRTree = PlacesLocalStore('keyset', useIndexExtensions: false);
    expect(
      (await withoutRTree.browsePage(
        filters,
        viewport: inner,
      )).rows.map((row) => row['id']),
      orderedEquals(first.rows.map((row) => row['id'])),
    );
    final seen = <Object?>{...first.rows.map((row) => row['id'])};
    var next = first.next;
    while (next != null) {
      final page = await store.browsePage(
        filters,
        viewport: inner,
        after: next,
      );
      for (final row in page.rows) {
        expect(seen.add(row['id']), isTrue);
      }
      next = page.next;
    }
    final nearby = await store.browsePage(
      filters,
      viewport: outer,
      excluding: inner,
    );
    expect(nearby.rows, hasLength(5));
    expect(seen, hasLength(61));
    expect(seen, isNot(contains('p006')));
    for (final row in nearby.rows) {
      expect(seen.add(row['id']), isTrue);
    }
    final grid = await store.browseMarkerRows(
      const PlaceFilters(categories: {'mall'}),
      viewport: outer,
      grid: 5,
      limit: 25,
    );
    expect(grid, hasLength(2));
    expect(grid.every((row) => !row.containsKey('cover_image_url')), isTrue);
    await install('2');
    await expectLater(
      store.browsePage(filters, viewport: inner, after: first.next),
      throwsStateError,
    );
  });
}
