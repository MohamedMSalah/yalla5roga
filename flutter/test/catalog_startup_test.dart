import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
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

  test(
    'an active app checks again when its catalog freshness expires',
    () async {
      final remote = _Remote()..finish();
      final repository = DiscoverRepositoryImpl(
        remote: remote,
        networkInfo: _Network(),
        catalogFreshness: const Duration(milliseconds: 30),
      );
      addTearDown(() => repository.catalogForegroundChanged(false));

      repository.catalogForegroundChanged(true);
      await repository.checkCatalogVersion();
      expect(remote.calls, 1);
      await remote.second.future.timeout(const Duration(seconds: 1));
      repository.catalogForegroundChanged(false);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(remote.calls, 2);
    },
  );

  test('manifest revalidation reuses a cached body on HTTP 304', () async {
    final validators = <Object?>[];
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          validators.add(request.headers['If-None-Match']);
          final initial = validators.length == 1;
          handler.resolve(
            Response<ResponseBody>(
              requestOptions: request,
              statusCode: initial ? 200 : 304,
              headers: Headers.fromMap({
                'etag': ['"first"'],
              }),
              data: ResponseBody.fromString(
                initial ? '{"revision":"5"}' : '',
                initial ? 200 : 304,
              ),
            ),
          );
        },
      ),
    );
    final remote = DiscoverRemoteDataSource(ApiClient(dio));
    final uri = Uri.parse('https://catalog.example/manifest.json');

    expect(await remote.catalogManifest(uri), {'revision': '5'});
    expect(await remote.catalogManifest(uri), {'revision': '5'});
    expect(validators, [null, '"first"']);
  });
}

class _Network implements NetworkInfo {
  bool online = true;

  @override
  Future<bool> get isConnected async => online;
}

class _Remote implements DiscoverRemoteDataSource {
  final started = Completer<void>();
  final second = Completer<void>();
  final response = Completer<CatalogVersion>();
  int calls = 0;

  @override
  Future<void> invalidateCachedCatalog() async {}

  @override
  Future<CatalogVersion> catalogVersion() {
    final call = ++calls;
    if (call == 1) started.complete();
    if (call == 2) second.complete();
    return response.future;
  }

  void finish() => response.complete((
    generation: 'generation',
    version: 'legacy',
    cursor: null,
    revision: null,
    manifestUrl: null,
    publication: null,
    compactSchemaVersion: null,
    ratingPriorWeight: null,
  ));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
