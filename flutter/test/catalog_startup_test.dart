import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/data/repositories/discover_repository_impl.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late PlacesLocalStore store;
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp('catalog-startup-');
    await databaseFactory.setDatabasesPath(directory.path);
    store = PlacesLocalStore('https://catalog.example');
  });
  tearDown(() async {
    await (await store.open())?.close();
    await directory.delete(recursive: true);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'a cold start checks the catalog once while screens join the same work',
    () async {
      final remote = _Remote();
      final repository = DiscoverRepositoryImpl(
        remote: remote,
        local: store,
        networkInfo: _Network(),
      );
      final pending = repository.checkCatalogVersion();
      final joined = repository.checkCatalogVersion(force: true);
      expect(identical(pending, joined), isTrue);
      await remote.started.future;
      expect(
        repository.currentCatalogInstallation?.phase,
        CatalogInstallationPhase.manifest,
      );
      remote.finish();
      await pending;
      expect(remote.calls, 1);
    },
  );

  test('an explicit pause survives recreation and waits for resume', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final remote = _Remote();
    final network = _Network()..online = false;
    DiscoverRepositoryImpl create() => DiscoverRepositoryImpl(
      remote: remote,
      local: store,
      networkInfo: network,
      catalogPreferences: preferences,
    );
    final original = create();
    await original.checkCatalogVersion();
    expect(
      original.currentCatalogInstallation?.phase,
      CatalogInstallationPhase.waiting,
    );
    await original.pauseCatalog();
    network.online = true;
    final restored = create();
    await restored.checkCatalogVersion();
    expect(
      restored.currentCatalogInstallation?.phase,
      CatalogInstallationPhase.paused,
    );
    expect(remote.calls, 0);
    final resumed = restored.retryCatalog();
    await remote.started.future;
    remote.finish();
    await resumed;
    expect(remote.calls, 1);
    await restored.pauseCatalog();
    expect(
      restored.currentCatalogInstallation?.phase,
      CatalogInstallationPhase.failed,
    );
  });
}

class _Network implements NetworkInfo {
  bool online = true;

  @override
  Future<bool> get isConnected async => online;
}

class _Remote implements DiscoverRemoteDataSource {
  final started = Completer<void>();
  final response = Completer<CatalogVersion>();
  int calls = 0;

  @override
  Future<void> invalidateCachedCatalog() async {}

  @override
  Future<CatalogVersion> catalogVersion() {
    if (++calls == 1) started.complete();
    return response.future;
  }

  void finish() => response.complete((
    generation: 'generation',
    version: 'legacy',
    cursor: null,
    revision: null,
    manifestUrl: null,
    compactSchemaVersion: null,
    ratingPriorWeight: null,
  ));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
