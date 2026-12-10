import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' as native_sqlite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/features/discover/data/datasources/catalog_snapshot.dart';
import 'package:yalla_5roga/features/discover/data/datasources/discover_remote_datasource.dart';
import 'package:yalla_5roga/features/discover/data/datasources/places_local_store.dart';
import 'package:yalla_5roga/features/discover/data/repositories/discover_repository_impl.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_carousel.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const profileSwipes = bool.fromEnvironment('DISCOVER_PROFILE_SWIPE');

  testWidgets(
    'the carousel, marker lookup and SQLite work without Places HTTP',
    (tester) async {
      final usesHostDatabase = Platform.isWindows || Platform.isLinux;
      if (usesHostDatabase) {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
      }
      final factory = usesHostDatabase
          ? databaseFactoryFfi
          : native_sqlite.databaseFactorySqflitePlugin;
      final directory = await Directory.systemTemp.createTemp(
        'discover-offline-',
      );
      final previousPath = await factory.getDatabasesPath();
      await factory.setDatabasesPath(directory.path);
      addTearDown(() async {
        await factory.setDatabasesPath(previousPath);
        await directory.delete(recursive: true);
      });
      final store = PlacesLocalStore('integration-discover-offline');
      final previousPlatform = debugDefaultTargetPlatformOverride;
      late final Database db;
      try {
        if (usesHostDatabase) {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
        }
        db = (await store.open())!;
      } finally {
        if (usesHostDatabase) {
          debugDefaultTargetPlatformOverride = previousPlatform;
        }
      }
      addTearDown(db.close);
      await store.replaceCompactCatalog(
        Stream.fromIterable([
          for (var index = 0; index < 160; index++)
            _venue(index, index < 140 ? 31.05 : 31.30),
        ]),
        checkpoint: () => const CompactCatalogState(
          generation: 'fixture',
          revision: '1',
          cursor: '1',
          weight: 8,
          priorSum: 0,
          priorCount: 0,
        ),
      );
      final requestPaths = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://discover.invalid'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestPaths.add(options.path);
            handler.reject(DioException(requestOptions: options));
          },
        ),
      );
      final repository = DiscoverRepositoryImpl(
        remote: DiscoverRemoteDataSource(ApiClient(dio)),
        networkInfo: const _Disconnected(),
        local: store,
      );
      final map = DiscoverMapProvider(
        repository,
        location: const MapLocation(),
      );
      final saved = DiscoverProvider(repository: repository);
      addTearDown(map.dispose);
      addTearDown(saved.dispose);
      map.setBounds('30.98,29.90,31.27,30.19', zoom: 15);
      await map.load();
      expect(map.cardCount, 20);
      expect(map.markerPlaces, isNotEmpty);
      final firstId = map.cardAt(0)!.id;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: saved,
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: AnimatedBuilder(
                animation: map,
                builder: (_, _) => Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: 300,
                    child: DiscoverPlaceCarousel(
                      catalog: map,
                      onDetails: (_) {},
                      onCreate: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final marker = map.markerPlaces.firstWhere(
        (pin) => map.cardIndexOf(pin.id) < 0,
      );
      await map.toggleMarker(marker);
      await tester.pumpAndSettle();
      expect(find.text(marker.name), findsOneWidget);
      expect(map.mapController.camera.position, isNull);
      map.clearSelection();
      await tester.pumpAndSettle();

      final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
      final rssBefore = profileSwipes ? ProcessInfo.currentRss : 0;
      if (profileSwipes) {
        final carousel = find.byType(PageView);
        final swipe = Offset(-tester.getSize(carousel).width * .8, 0);
        await binding.watchPerformance(() async {
          for (var i = 0; i < 24; i++) {
            await tester.timedDrag(
              carousel,
              swipe,
              const Duration(milliseconds: 240),
            );
            await tester.pumpAndSettle();
          }
        }, reportKey: 'discover_carousel');
        expect(pages.page, greaterThanOrEqualTo(20));
      }
      for (final index in [15, 35, 55, 75, 95, 115, 135]) {
        pages.jumpToPage(index);
        await tester.pumpAndSettle();
        await _until(tester, () => map.cardCount > index + 5);
      }
      expect(map.cardAt(0), isNull);
      final cachedAtEnd = map.cachedCardCount;
      final rssAtEnd = profileSwipes ? ProcessInfo.currentRss : 0;
      expect(cachedAtEnd, lessThanOrEqualTo(100));
      expect(map.isOutsideViewport(map.cardAt(150)!), isTrue);
      pages.jumpToPage(0);
      await _until(tester, () => map.cardAt(0) != null);
      expect(pages.page, 0);
      expect(map.cardAt(0)?.id, firstId);

      map.deactivate();
      await map.activate();
      expect(map.cardCount, 160);

      await map.update(
        const PlaceFilters(search: 'museum 012', categories: {'archive'}),
      );
      await tester.pumpAndSettle();
      expect(map.cardCount, 1);
      expect(map.cardAt(0)?.id, 'place-012');
      expect(requestPaths, isEmpty);
      if (profileSwipes) {
        binding.reportData!['discover_storage'] = {
          'rss_before_swipes_bytes': rssBefore,
          'rss_at_end_of_scroll_bytes': rssAtEnd,
          'cached_cards_at_end_of_scroll': cachedAtEnd,
          'places_http_requests': requestPaths.length,
        };
      }
    },
  );
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!ready() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 30));
  }
  expect(ready(), isTrue);
}

Map<String, dynamic> _venue(int index, double longitude) {
  final label = index.toString().padLeft(3, '0');
  final id = 'place-$label';
  return {
    'kind': 'place',
    'id': id,
    'record': {
      'id': id,
      'name': 'Museum $label',
      'name_ar': 'متحف $label',
      'latitude': 30.0,
      'longitude': longitude,
      'category_id': index == 12 ? 'archive' : 'museum',
      'area': 'Giza',
      'status': 'active',
    },
  };
}

class _Disconnected implements NetworkInfo {
  const _Disconnected();
  @override
  Future<bool> get isConnected async => false;
}
