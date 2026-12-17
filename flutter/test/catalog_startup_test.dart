import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/data/repositories/discover_repository_impl.dart';

class _Network implements NetworkInfo {
  @override
  Future<bool> get isConnected async => true;
}

class _Api extends Fake implements DiscoverRemoteDataSource {
  final calls = <Map<String, dynamic>>[];
  bool fail = false;
  @override
  Future<Map<String, dynamic>> compact(
    Map<String, dynamic> body, {
    bool history = false,
    Future<void>? cancelled,
  }) async {
    calls.add(body);
    if (fail) throw const SocketException('offline');
    return {
      'reset': body['cursor'] == null,
      'revision': 'r1',
      'cursor': 'next',
      'rows': [],
      'removed': [],
      'limited': true,
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('startup waits for a current fix and retries the committed cursor without a pack', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('nearby-startup-');
    await databaseFactory.setDatabasesPath(dir.path);
    final store = PlacesLocalStore('startup', nearbyOnly: true);
    addTearDown(() async {
      await (await store.open())?.close();
      await dir.delete(recursive: true);
      debugDefaultTargetPlatformOverride = null;
    });
    final api = _Api();
    DiscoverRepositoryImpl make() => DiscoverRepositoryImpl(
      remote: api,
      networkInfo: _Network(),
      local: store,
    );
    final repo = make();
    await repo.checkCatalogVersion();
    await repo.actualPosition(null, null);
    expect(api.calls, isEmpty);
    await repo.actualPosition(30, 31);
    await repo.actualPosition(30.0001, 31.0001);
    expect(api.calls.single, {
      'mode': 'nearby',
      'center': [30.0, 31.0],
      'radius': 5000,
      'limit': 5000,
    });
    final catalog = await repo.offlineCatalog();
    expect(catalog.nationwide, isFalse);
    expect(catalog.available, isEmpty);
    expect(repo.offlineCoverageLimited, isTrue);
    api.fail = true;
    await repo.checkCatalogVersion(force: true);
    expect((await repo.catalogCoverage()).revision, 'r1');
    api.fail = false;
    final restarted = make();
    await restarted.checkCatalogVersion();
    expect(api.calls.length, 2);
    await restarted.actualPosition(30, 31);
    expect(api.calls.last['cursor'], 'next');
    await restarted.actualPosition(31, 30);
    expect(api.calls.last.containsKey('cursor'), isFalse);
    await restarted.actualPosition(null, null);
    await restarted.checkCatalogVersion(force: true);
    expect(api.calls.length, 4);
  });
}
