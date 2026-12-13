import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'package:dartz/dartz.dart' show Either, Right;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_nav_layout.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';
import 'package:yalla_5roga/core/widgets/navigation/liquid_glass_bottom_nav_bar.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_location_local_store.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_page.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_card.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_carousel.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_chips.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_view.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_branch_picker.dart';
import 'package:yalla_5roga/features/home/presentation/widgets/cards/explore_place_card.dart';
import 'package:yalla_5roga/features/invites/presentation/providers/invite_deep_link_provider.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/push_messaging_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/saved_outing.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/location_repository.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/outings_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/pick_location_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/create_outing_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_rating_statistics.dart';
import 'package:yalla_5roga/features/shell/presentation/pages/main_shell.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

const _cafe = Place(id: 'catalog', name: 'Cairo Cafe', area: 'Downtown');
const _lobby = Place(name: 'Lobby', area: '', latitude: 30, longitude: 31);
const _roof = Place(name: 'Rooftop', area: '', latitude: 30, longitude: 31);
const _l10n = L10n(Locale('en'));

class _Lookup implements LocationRepository {
  final searches = <Completer<LocationLookup>>[];
  final reverses = <Completer<LocationLookup>>[];
  int cancelled = 0;

  @override
  Future<LocationLookup> search(
    String query, {
    required String language,
    required Future<void> cancelled,
  }) {
    unawaited(cancelled.then((_) => this.cancelled++));
    final request = Completer<LocationLookup>();
    searches.add(request);
    return request.future;
  }

  @override
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  }) {
    unawaited(cancelled.then((_) => this.cancelled++));
    final request = Completer<LocationLookup>();
    reverses.add(request);
    return request.future;
  }
}

class _Denied extends MapLocation {
  const _Denied();
  @override
  Future<MapLocationFix?> previous() async => null;
  @override
  Future<MapLocationFix> locateFix({required bool requestPermission}) async => (
    point: null,
    issue: MapLocationIssue.denied,
    accuracy: null,
    timestamp: null,
  );
  @override
  Future<({LatLng? point, MapLocationIssue? issue})> locate({
    required bool requestPermission,
  }) async => (point: null, issue: MapLocationIssue.denied);
}

// Native rendering is represented by its platform boundary, never by raster tiles.
class _MapPlatform extends ml.MapLibrePlatform {
  _MapPlatform({this.styleLoaded = true, this.onPan});

  final VoidCallback? onPan;
  final cameraMoves = <ml.CameraUpdate>[];

  final bool styleLoaded;
  bool created = false;
  @override
  Widget buildView(
    Map<String, dynamic> params,
    ml.OnPlatformViewCreatedCallback onCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestures,
  ) {
    if (!created) {
      created = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onCreated(1);
        if (styleLoaded) {
          scheduleMicrotask(() => onMapStyleLoadedPlatform(null));
        }
      });
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: onPan == null ? null : (_) => onPan!(),
      child: const SizedBox.expand(),
    );
  }

  @override
  Future<void> initPlatform(int id) async {}
  @override
  Future<ml.CameraPosition?> updateMapOptions(
    Map<String, dynamic> update,
  ) async => null;
  @override
  Future<bool?> animateCamera(ml.CameraUpdate update, {Duration? duration}) =>
      moveCamera(update);
  @override
  Future<bool?> moveCamera(ml.CameraUpdate update) async {
    cameraMoves.add(update);
    return true;
  }

  @override
  Future<ml.LatLngBounds> getVisibleRegion() async => ml.LatLngBounds(
    southwest: const ml.LatLng(29.9, 30.9),
    northeast: const ml.LatLng(30.1, 31.1),
  );
  @override
  Future<ml.LatLng> toLatLng(math.Point point) async => const ml.LatLng(30, 31);
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _SavedLocations extends Fake implements SavedLocationUseCases {
  @override
  Future<Either<Failure, SavedLocationSnapshot>> load() async =>
      const Right((locations: [], defaultLocation: null));
}

class _NotificationsRepository implements NotificationsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DiscoverRepository
    implements DiscoverRepository, DiscoverLocalCatalog, PlaceGeographyCatalog {
  @override
  Stream<CatalogInstallationProgress?> get catalogInstallation =>
      const Stream.empty();

  _DiscoverRepository({this.extraPlaces = const [], this.recommendations});

  final List<SuggestedPlace> extraPlaces;
  final List<SuggestedPlace>? recommendations;
  final localQueries = <PlaceFilters>[];
  int remoteQueries = 0;

  static const cafe = SuggestedPlace(
    id: 'discover-cafe',
    name: 'Cairo Cafe',
    area: 'Downtown',
    countryId: 'egypt',
    governorateId: 'cairo',
    areaId: 'downtown',
    latitude: 30,
    longitude: 31.09,
    vibe: OutingVibe.food,
    coverImageUrl: '',
    categoryId: 'coffee',
    vibeIds: ['quiet'],
    priceLevel: PriceLevel.moderate,
    ratingStatistics: PlaceRatingStatistics(
      averageRating: 4.2,
      ratingCount: 5,
      writtenReviewCount: 0,
      distribution: RatingDistribution(
        one: 0,
        two: 0,
        three: 0,
        four: 4,
        five: 1,
      ),
    ),
  );

  @override
  List<SuggestedPlace>? cachedRecommendations() => recommendations;

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getRecommendations({
    bool forceRefresh = false,
  }) async => Right(recommendations ?? const []);

  @override
  Stream<void> get catalogChanges => const Stream.empty();
  @override
  Future<Either<Failure, CatalogGeography>> getGeography({
    bool forceRefresh = false,
  }) async => const Right(
    CatalogGeography(
      countries: [
        CatalogGeographyOption(id: 'egypt', nameEn: 'Egypt', nameAr: 'مصر'),
      ],
      governorates: [
        CatalogGeographyOption(
          id: 'cairo',
          parentId: 'egypt',
          nameEn: 'Cairo',
          nameAr: 'القاهرة',
        ),
      ],
      areas: [
        CatalogGeographyOption(
          id: 'downtown',
          parentId: 'cairo',
          nameEn: 'Downtown district',
          nameAr: 'وسط البلد',
          aliases: ['Wust El Balad'],
        ),
      ],
    ),
  );
  @override
  Future<Either<Failure, List<SuggestedPlace>>> getSavedPlaces({
    bool forceRefresh = false,
  }) async => const Right([]);
  @override
  Future<Either<Failure, List<CatalogDefinition>>> getDefinitions(
    String kind, {
    bool forceRefresh = false,
  }) async => Right(switch (kind) {
    'category_groups' => const [
      CatalogDefinition(
        id: 'food',
        nameEn: 'Food',
        nameAr: 'أكل',
        icon: 'restaurant',
      ),
    ],
    'categories' => const [
      CatalogDefinition(
        id: 'coffee',
        nameEn: 'Coffee shops',
        nameAr: 'مقاهي',
        icon: 'coffee',
        group: 'food',
      ),
      CatalogDefinition(
        id: 'bakery',
        nameEn: 'Bakeries',
        nameAr: 'مخابز',
        icon: 'store',
        group: 'food',
      ),
    ],
    'vibes' => const [
      CatalogDefinition(
        id: 'quiet',
        nameEn: 'Quiet',
        nameAr: 'هادئ',
        icon: 'favorite',
      ),
    ],
    _ => const <CatalogDefinition>[],
  });

  @override
  Future<void> checkCatalogVersion({bool force = false}) async {}

  @override
  Future<CatalogCoverage> catalogCoverage() async =>
      (complete: true, hasCatalog: true, generation: 'local', revision: '1');

  @override
  Future<RatingPlacePage> localPlaces(
    PlaceFilters filters, {
    String? owner,
    int offset = 0,
    int limit = 100,
    Future<void>? cancelled,
  }) async {
    localQueries.add(filters);
    final minimum = filters.minRating;
    return (
      places:
          offset == 0 &&
              (minimum == null || minimum <= 4.2) &&
              (filters.budgets.isEmpty || filters.budgets.contains('medium')) &&
              filters.matches(cafe.toOutingPlace())
          ? [cafe, ...extraPlaces]
          : <SuggestedPlace>[],
      rankingAvailable: true,
      nextCursor: null,
    );
  }

  @override
  Future<Either<Failure, List<SuggestedPlace>>> queryPlaces(
    PlaceFilters filters, {
    int offset = 0,
    bool forceRefresh = false,
    Future<void>? cancelled,
  }) async {
    remoteQueries++;
    return const Right([]);
  }

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getPlaces({
    OutingVibe? vibe,
    bool forceRefresh = false,
  }) async => const Right([cafe]);

  @override
  Future<Either<Failure, List<SuggestedPlace>>> getFeaturedPlaces({
    bool forceRefresh = false,
  }) async => const Right([]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BranchRepository extends _DiscoverRepository {
  final offsets = <int>[];

  @override
  Future<Either<Failure, List<SuggestedPlace>>> queryPlaces(
    PlaceFilters filters, {
    int offset = 0,
    bool forceRefresh = false,
    Future<void>? cancelled,
  }) async {
    expect(filters.brandId, 'brand');
    offsets.add(offset);
    return Right([
      for (
        var index = offset;
        index < math.min(offset + filters.pageSize, 51);
        index++
      )
        SuggestedPlace(
          id: 'branch-$index',
          name: 'Branch $index',
          area: '',
          vibe: OutingVibe.food,
          coverImageUrl: '',
          brandId: 'brand',
        ),
    ]);
  }
}

class _AuthRepository extends Fake implements AuthRepository {}

class _PushMessaging extends Fake implements PushMessagingRepository {}

class _DeepLinks extends ChangeNotifier implements InviteDeepLinkProvider {
  @override
  void setPlaceNavigationReady(bool ready) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OutingsRepository extends Fake implements OutingsRepository {}

class _LoadedOutings extends OutingsProvider {
  _LoadedOutings() : super(repository: _OutingsRepository());

  @override
  bool get hasLoaded => true;
}

class _ShellSync extends ChangeNotifier implements AppSyncProvider {
  final bootstrap = Completer<void>();

  @override
  SyncStatus get status => SyncStatus.idle;

  @override
  Future<void> start() => bootstrap.future;

  @override
  void openLists() {}

  @override
  void retainRealtime(
    Object owner, {
    String? groupId,
    String? outingId,
    bool revalidate = true,
  }) {}

  @override
  void releaseRealtime(Object owner) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home) => GetMaterialApp(
  localizationsDelegates: const [
    L10n.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: const [Locale('en'), Locale('ar')],
  home: home,
);

LocationLookup _result(String name) => LocationLookup(
  hits: [
    LocationHit(id: name, name: name, area: '', latitude: 30, longitude: 31),
  ],
);

void main() {
  setUp(() {
    final original = ml.MapLibrePlatform.createInstance;
    ml.MapLibrePlatform.createInstance = _MapPlatform.new;
    addTearDown(() => ml.MapLibrePlatform.createInstance = original);
  });

  testWidgets(
    'Home place cards select their place in the retained Discover tab',
    (tester) async {
      final mapPlatform = _MapPlatform();
      ml.MapLibrePlatform.createInstance = () => mapPlatform;
      const remotePlace = SuggestedPlace(
        id: 'recommendation',
        name: 'Alexandria Bookshop',
        area: 'Alexandria',
        latitude: 31.2,
        longitude: 29.9,
        vibe: OutingVibe.food,
        coverImageUrl: '',
      );
      const cafe = _DiscoverRepository.cafe;
      final repository = _DiscoverRepository(
        recommendations: [cafe, remotePlace],
      );
      final shell = ShellProvider();
      addTearDown(shell.dispose);
      await tester.binding.setSurfaceSize(const Size(420, 1040));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final sync = _ShellSync();
      addTearDown(sync.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shell),
            ChangeNotifierProvider<AppSyncProvider>.value(value: sync),
            ChangeNotifierProvider<InviteDeepLinkProvider>(
              create: (_) => _DeepLinks(),
            ),
            ChangeNotifierProvider(
              create: (_) => AuthProvider(repository: _AuthRepository()),
            ),
            ChangeNotifierProvider<OutingsProvider>(
              create: (_) => _LoadedOutings(),
            ),
            ChangeNotifierProvider(
              create: (_) => FcmProvider(messaging: _PushMessaging()),
            ),
            ChangeNotifierProvider(
              create: (_) => DiscoverProvider(repository: repository),
            ),
            ChangeNotifierProvider(
              create: (_) =>
                  NotificationsProvider(repository: _NotificationsRepository()),
            ),
          ],
          child: _app(const MainShell()),
        ),
      );
      await tester.pumpAndSettle();

      Finder homeCard(String name) => find.descendant(
        of: find.byType(ExplorePlaceCard),
        matching: find.text(name),
      );
      DiscoverMapProvider catalog() =>
          tester.widget<DiscoverMapView>(find.byType(DiscoverMapView)).catalog;
      void expectCameraFocus(SuggestedPlace place) {
        final update = mapPlatform.cameraMoves.last.toJson() as List<Object?>;
        expect(update.first, 'newCameraPosition');
        final position = ml.CameraPosition.fromMap(update[1])!;
        expect(position.target.latitude, closeTo(place.latitude!, 1e-9));
        expect(position.target.longitude, closeTo(place.longitude!, 1e-9));
      }

      await tester.tap(homeCard(cafe.name));
      expect(shell.index, 3);
      await tester.pumpAndSettle();
      final discover = catalog();
      expect(discover.selectedPlace?.id, cafe.id);
      expectCameraFocus(cafe);

      await tester.enterText(find.byType(TextField), 'Unmatched search');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(discover.selectedPlace, isNull);
      await tester.tap(find.bySemanticsLabel(_l10n.navHome));
      await tester.pumpAndSettle();
      await tester.tap(homeCard(remotePlace.name));
      await tester.pumpAndSettle();

      expect(catalog(), same(discover));
      await discover.load();
      await tester.pumpAndSettle();
      expect(discover.searchController.text, 'Unmatched search');
      expect(discover.selectedPlace?.id, remotePlace.id);
      expectCameraFocus(remotePlace);
      expect(
        discover.markerPlaces.map((place) => place.id),
        contains(remotePlace.id),
      );
      expect(
        tester
            .widgetList<DiscoverPlaceCard>(find.byType(DiscoverPlaceCard))
            .where((card) => card.selected)
            .map((card) => card.place.id),
        [remotePlace.id],
      );
      await tester.pumpWidget(const SizedBox.shrink());
      sync.bootstrap.complete();
      await tester.pump();
    },
  );
  testWidgets('branch list reaches the next page and selects its physical ID', (
    tester,
  ) async {
    final repository = _BranchRepository();
    SuggestedPlace? selected;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => DiscoverProvider(repository: repository),
        child: _app(
          Scaffold(
            body: PlaceBranchList(
              current: const SuggestedPlace(
                id: 'current',
                name: 'Current branch',
                area: '',
                vibe: OutingVibe.food,
                coverImageUrl: '',
                brandId: 'brand',
              ),
              onSelected: (branch) => selected = branch,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Current branch'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Branch 50'),
      400,
      maxScrolls: 30,
    );
    await tester.pumpAndSettle();
    expect(repository.offsets, [0, 50]);
    await tester.tap(find.text('Branch 50'));
    expect(selected?.id, 'branch-50');
  });

  testWidgets('basemap timeout falls back to a local map style', (
    tester,
  ) async {
    var views = 0;
    ml.MapLibrePlatform.createInstance = () =>
        _MapPlatform(styleLoaded: views++ > 0);
    final controller = YallaMapController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _app(Scaffold(body: YallaMapView(controller: controller))),
    );
    await tester.pumpAndSettle();
    expect(views, 1);
    await tester.pump(const Duration(seconds: 18));
    await tester.pumpAndSettle();

    final renderer = tester.widget<ml.MapLibreMap>(find.byType(ml.MapLibreMap));
    final style = jsonDecode(renderer.styleString) as Map<String, dynamic>;
    expect(style['sources'], isEmpty);
    expect(style['layers'], isNotEmpty);
    expect(views, 2);
    expect(find.text(_l10n.mapBasemapUnavailable), findsOneWidget);
    expect(find.byType(MapCurrentLocationButton), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('debounces input and cancels stale search and reverse requests', (
    tester,
  ) async {
    final lookup = _Lookup();
    final picker = PickLocationProvider(
      geocoding: lookup,
      catalog: const [_cafe],
      language: 'en',
      maxSelections: 1,
    );
    addTearDown(picker.dispose);

    picker.search('Ca');
    await tester.pump(const Duration(milliseconds: 200));
    picker.search('Cairo');
    expect(picker.results.single.id, _cafe.id);
    await tester.pump(const Duration(milliseconds: 349));
    expect(lookup.searches, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(lookup.searches, hasLength(1));
    picker.search('Roof');
    await tester.pump(const Duration(milliseconds: 350));
    lookup.searches.last.complete(_result('New'));
    await tester.pump();
    lookup.searches.first.complete(_result('Old'));
    await tester.pump();
    expect(picker.results.single.name, 'New');

    final oldPin = picker.pin(const LatLng(30, 31), 'Custom');
    picker.startMoving();
    final newPin = picker.pin(const LatLng(32, 33), 'Custom');
    lookup.reverses.last.complete(_result('Latest'));
    await newPin;
    lookup.reverses.first.complete(_result('Stale'));
    await oldPin;
    expect(picker.candidate?.name, 'Latest');
    expect(picker.candidate?.latitude, 32);
    expect(lookup.cancelled, 2);
  });

  test('ordered candidates and catalog UUID survive drafts', () {
    final picker = PickLocationProvider(
      geocoding: _Lookup(),
      catalog: const [_cafe],
      language: 'en',
      maxSelections: 5,
    );
    addTearDown(picker.dispose);
    picker.choose(_lobby);
    expect(picker.add(), true);
    picker.choose(_lobby);
    expect(picker.add(), false);
    picker.choose(_roof);
    expect(picker.add(), true);
    picker.choose(_cafe);
    expect(picker.add(), true);
    picker.move(2, 0);
    picker.remove(1);
    final form = CreateOutingProvider(
      groups: const [],
      contacts: const [],
      catalogPlaces: const [_cafe],
      specialEventImage: (_) => '',
    );
    addTearDown(form.dispose);
    form.replaceMapSelection(picker.selected);
    final draft = OutingDraft.fromJson(form.toDraft().toJson());
    expect(draft.selectedPlaces.map((p) => p.name), ['Cairo Cafe', 'Rooftop']);
    expect(draft.selectedPlaces.first.id, 'catalog');
    expect(draft.selectedPlaces.first.latitude, isNull);
    form.replaceMapSelection(const [_cafe]);
    final fixed = OutingDraft.fromJson(form.toDraft().toJson()).location;
    expect(fixed.placeId, 'catalog');
    expect(fixed.latitude, isNull);
  });

  testWidgets(
    'route cancellation, permission denial and catalog single selection',
    (tester) async {
      final lookup = _Lookup();
      List<Place>? result;
      await tester.pumpWidget(
        Provider<LocationRepository>.value(
          value: lookup,
          child: _app(
            Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<List<Place>>(
                      MaterialPageRoute(
                        builder: (_) => PickLocationPage(
                          catalog: const [_cafe],
                          location: const _Denied(),
                        ),
                      ),
                    );
                  },
                  child: const Text('Open picker'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open picker'));
      await tester.pumpAndSettle();
      expect(find.byType(YallaMapView), findsOneWidget);
      await tester.tap(find.byTooltip(_l10n.yourLocation));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.locationPermissionDenied), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.tap(find.text('Open picker'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Cairo');
      await tester.pump();
      await tester.tap(find.text('Cairo Cafe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.confirmLocation));
      await tester.pumpAndSettle();
      expect(result?.single.id, _cafe.id);
      expect(lookup.searches, isEmpty);
    },
  );

  testWidgets(
    'embedded map confirms selected places without popping the wizard',
    (tester) async {
      final selected = <Place>[];
      final pins = [
        _cafe,
        const Place(
          id: 'bistro',
          name: 'Bistro',
          area: 'Cairo',
          latitude: 30.05,
          longitude: 31.23,
        ),
      ];
      await tester.pumpWidget(
        Provider<LocationRepository>.value(
          value: _Lookup(),
          child: _app(
            Scaffold(
              body: PickLocationPage(
                catalog: pins,
                selected: [_cafe],
                maxSelections: 5,
                onConfirm: selected.addAll,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final continueButton = find.widgetWithText(
        ElevatedButton,
        _l10n.continueToDetails,
      );
      expect(tester.widget<ElevatedButton>(continueButton).onPressed, isNull);
      final picker = tester
          .element(find.byType(YallaMapView))
          .read<PickLocationProvider>();
      picker.choose(pins.last);
      expect(picker.add(), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(continueButton);
      expect(selected.map((place) => place.id), [_cafe.id, 'bistro']);
      expect(find.byType(YallaMapView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'map waits for the pointer to lift before resolving camera center',
    (tester) async {
      final controller = YallaMapController();
      addTearDown(controller.dispose);
      final idle = <LatLng>[];
      var movements = 0;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: YallaMapView(
              controller: controller,
              center: cairoMapCenter,
              onUserMove: () => movements++,
              onUserIdle: idle.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(const Offset(300, 180));
      await gesture.moveBy(const Offset(80, 0));
      tester.widget<ml.MapLibreMap>(find.byType(ml.MapLibreMap)).onCameraMove!(
        const ml.CameraPosition(target: ml.LatLng(30, 31), zoom: 12),
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(movements, 1);
      expect(idle, isEmpty);
      await gesture.up();
      tester
          .widget<ml.MapLibreMap>(find.byType(ml.MapLibreMap))
          .onCameraIdle!();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 350));
      expect(idle, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Discover combines grouped local filters and selects a bottom card',
    (tester) async {
      final repository = _DiscoverRepository();
      final discover = DiscoverProvider(repository: repository);
      addTearDown(discover.dispose);
      await discover.load();
      await tester.binding.setSurfaceSize(const Size(420, 1040));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: discover),
            ChangeNotifierProvider(
              create: (_) =>
                  NotificationsProvider(repository: _NotificationsRepository()),
            ),
          ],
          child: _app(Scaffold(body: DiscoverPage(location: const _Denied()))),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(find.byType(YallaMapView), findsOneWidget);
      final location = find.byKey(const ValueKey('discover-location-filter'));
      await tester.ensureVisible(location);
      await tester.tap(location);
      await tester.pumpAndSettle();
      for (final label in ['Egypt', 'Cairo']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField).last, 'Wust El Balad');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Downtown district'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.catalogApplyGeography));
      await tester.pumpAndSettle();
      expect(find.text('Location: Downtown district'), findsOneWidget);

      final category = find.byKey(const ValueKey('discover-category-filter'));
      await tester.ensureVisible(category);
      await tester.tap(category);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coffee shops').last);
      await tester.tap(find.text('Bakeries'));
      await tester.tap(find.text(_l10n.catalogApplyGeography));
      await tester.pumpAndSettle();
      expect(find.text('Category: 2'), findsOneWidget);

      final rating = find.byKey(const ValueKey('discover-rating-filter'));
      await tester.ensureVisible(rating);
      await tester.tap(rating);
      await tester.pumpAndSettle();
      expect(find.text('3.5+ stars'), findsOneWidget);
      expect(find.text('5.0 stars'), findsOneWidget);
      await tester.tap(find.text('4.0+ stars'));
      await tester.pumpAndSettle();
      expect(find.text('Rating: 4.0+'), findsOneWidget);
      expect(find.text('4.0+ stars'), findsNothing);

      final budget = find.byKey(const ValueKey('discover-budget-filter'));
      await tester.ensureVisible(budget);
      await tester.tap(budget);
      await tester.pumpAndSettle();
      await tester.tap(find.text(r'$$'));
      await tester.pumpAndSettle();
      expect(find.text(r'Budget: $$'), findsOneWidget);
      expect(find.text('Cairo Cafe'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Unknown');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Cairo Cafe'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Cairo');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Cairo Cafe'), findsOneWidget);
      expect(find.byType(MapSelectedLocationCard), findsNothing);
      expect(
        tester.widget<YallaMapView>(find.byType(YallaMapView)).places.single.id,
        _DiscoverRepository.cafe.id,
      );
      await tester.ensureVisible(budget);
      await tester.tap(budget);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.discoverAnyBudget));
      await tester.pumpAndSettle();
      final filters = repository.localQueries.last;
      expect(filters.search, 'Cairo');
      expect(filters.geography.areaId, 'downtown');
      expect(filters.categories, {'coffee', 'bakery'});
      expect(filters.minRating, 4.0);
      expect(filters.budgets, isEmpty);
      expect(repository.remoteQueries, 0);
      await tester.ensureVisible(find.text('Cairo Cafe'));
      await tester.tap(find.text('Cairo Cafe'));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.discoverCreateOutingHere), findsOneWidget);
    },
  );

  for (final (locale, brightness, size, scale) in [
    (const Locale('en'), Brightness.light, const Size(412, 820), 1.0),
    (const Locale('ar'), Brightness.dark, const Size(320, 640), 2.0),
    (const Locale('en'), Brightness.dark, const Size(800, 360), 1.3),
  ]) {
    testWidgets(
      'Discover floats and synchronizes at $size, $locale, $brightness',
      (tester) async {
        const second = SuggestedPlace(
          id: 'second-venue',
          name: 'Family garden and historic museum',
          nameAr: 'حديقة العائلة والمتحف التاريخي',
          area: 'Cairo',
          address: '27 Long tree-lined street near the museum entrance, Downtown Cairo',
          latitude: 30.01,
          longitude: 31.10,
          vibe: OutingVibe.outdoor,
          coverImageUrl: '',
        );
        var views = 0;
        var pans = 0;
        ml.MapLibrePlatform.createInstance = () {
          views++;
          return _MapPlatform(onPan: () => pans++);
        };
        final repository = _DiscoverRepository(extraPlaces: [second]);
        final discover = DiscoverProvider(repository: repository);
        addTearDown(discover.dispose);
        final locations = SavedLocationsProvider(_SavedLocations(), 'account');
        addTearDown(locations.dispose);
        final keyboardInset = ValueNotifier(0.0);
        addTearDown(keyboardInset.dispose);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final l10n = L10n(locale);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: discover),
              ChangeNotifierProvider.value(value: locations),
              ChangeNotifierProvider(
                create: (_) => NotificationsProvider(
                  repository: _NotificationsRepository(),
                ),
              ),
            ],
            child: GetMaterialApp(
              locale: locale,
              supportedLocales: L10n.supportedLocales,
              localizationsDelegates: const [
                L10n.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => ValueListenableBuilder<double>(
                valueListenable: keyboardInset,
                builder: (context, inset, _) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    padding: const EdgeInsets.only(top: 20, bottom: 12),
                    viewInsets: EdgeInsets.only(bottom: inset),
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
              ),
              home: AppBottomNavLayout(
                pages: const [
                  SizedBox(),
                  SizedBox(),
                  SizedBox(),
                  DiscoverPage(location: _Denied()),
                  SizedBox(),
                ],
                items: List.filled(
                  5,
                  AppBottomNavItem(icon: Icons.map, label: l10n.discover),
                ),
                currentIndex: 3,
                onChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final map = find.byType(YallaMapView);
        final carousel = find.byType(DiscoverPlaceCarousel);
        final pageView = find.descendant(
          of: carousel,
          matching: find.byType(PageView),
        );
        final navigation = find.byType(LiquidGlassBottomNavBar);
        final search = find.byType(TextField);
        final controls = find.byTooltip(l10n.mapAppearance);
        final layers = tester.getRect(controls);
        final orientation = find.byTooltip(l10n.mapResetNorth);
        final locate = tester.getRect(find.byTooltip(l10n.yourLocation));
        final filters = tester.getRect(find.byType(DiscoverFilterChips));
        expect(layers.size, const Size.square(48));
        expect(layers.top, greaterThan(filters.bottom));
        final nativeMap = tester.widget<ml.MapLibreMap>(
          find.byType(ml.MapLibreMap),
        );
        expect(nativeMap.attributionButtonMargins?.x, greaterThan(48));
        if (size.height < 390) {
          expect(orientation, findsNothing);
          expect(layers.right, lessThan(locate.left));
          expect(layers.center.dy, closeTo(locate.center.dy, .01));
          await tester.tap(controls);
          await tester.pumpAndSettle();
          await tester.tap(find.text(l10n.mapResetNorth));
          await tester.pumpAndSettle();
        } else {
          expect(layers.bottom, lessThan(locate.top));
          expect(layers.center.dx, closeTo(locate.center.dx, .01));
          final north = tester.getRect(orientation);
          expect(north.size, layers.size);
          expect(north.top, greaterThan(layers.bottom));
          expect(north.bottom, lessThan(locate.top));
          expect(north.center.dx, closeTo(locate.center.dx, .01));
          final divider = find.descendant(
            of: find.byType(DiscoverMapControls),
            matching: find.byType(Divider),
          );
          expect(divider, findsOneWidget);
        }
        final myLocations = find.text(l10n.myLocations);
        expect(myLocations, findsOneWidget);
        expect(find.text(l10n.smartMeetup), findsNothing);
        expect(tester.getRect(map), Offset.zero & size);
        expect(tester.getTopLeft(search).dy, greaterThan(20));
        expect(
          tester.getRect(controls).overlaps(tester.getRect(carousel)),
          isFalse,
        );
        expect(
          tester.getRect(controls).overlaps(tester.getRect(search)),
          isFalse,
        );
        expect(
          tester.getRect(carousel).bottom,
          lessThan(tester.getRect(navigation).top),
        );
        expect(
          find.descendant(
            of: navigation,
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
        expect(
          tester.widget<PageView>(pageView).scrollDirection,
          Axis.horizontal,
        );

        final catalog = tester.widget<DiscoverPlaceCarousel>(carousel).catalog;
        final first = catalog.places.first;
        final next = catalog.places[1];
        final firstCard = find.ancestor(
          of: find.text(first.localizedName(l10n)),
          matching: find.byType(DiscoverPlaceCard),
        );
        catalog.select(first);
        await tester.pumpAndSettle();
        final rect = tester.getRect(carousel);
        final origin = Offset(
          tester.getRect(firstCard).center.dx,
          rect.center.dy,
        );
        await tester.dragFrom(origin, const Offset(0, -70));
        await tester.pumpAndSettle();
        expect(tester.getRect(carousel), rect);
        expect(catalog.selectedPlaceId, first.id);
        final mapGap = size.width >= 620
            ? Offset(size.width / 2, rect.center.dy)
            : Offset(8, rect.center.dy);
        await tester.dragFrom(mapGap, const Offset(52, 12));
        await tester.pumpAndSettle();
        expect(pans, greaterThan(0));

        final dx = locale.languageCode == 'ar' ? 210.0 : -210.0;
        await tester.dragFrom(origin, Offset(dx, 0));
        await tester.pumpAndSettle();
        expect(catalog.selectedPlaceId, next.id);
        final surface = tester.widget<YallaMapView>(map);
        expect(surface.selection.focusedId, next.id);
        final nextCard = find.ancestor(
          of: find.text(next.localizedName(l10n)),
          matching: find.byType(DiscoverPlaceCard),
        );
        final viewport = tester.getRect(pageView);
        final card = tester.getRect(nextCard);
        expect(card.top, greaterThanOrEqualTo(viewport.top));
        expect(card.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(card.left, greaterThanOrEqualTo(viewport.left - 1));
        expect(card.right, lessThanOrEqualTo(viewport.right + 1));
        expect(tester.getRect(carousel).bottom, rect.bottom);

        surface.onPlaceTap!(
          surface.places.firstWhere((place) => place.id == first.id),
        );
        await tester.pumpAndSettle();
        final controller = tester.widget<PageView>(pageView).controller!;
        expect(controller.page, closeTo(0, .01));
        expect(views, 1);
        expect(surface.showOfflineResourcesMessage, isFalse);
        if (size.height > 600) {
          final cardHeight = tester.getRect(firstCard).height;
          final camera = catalog.mapController.camera.position;
          final activeFilters = catalog.filters;
          final remoteQueries = repository.remoteQueries;
          keyboardInset.value = 300;
          await tester.pumpAndSettle();
          expect(navigation, findsNothing);
          expect(tester.getRect(firstCard).height, closeTo(cardHeight, .01));
          expect(
            tester.getRect(carousel).bottom,
            lessThanOrEqualTo(size.height - 300),
          );
          expect(
            tester.widget<PageView>(pageView).scrollDirection,
            Axis.horizontal,
          );
          expect(catalog.selectedPlaceId, first.id);
          expect(catalog.filters, activeFilters);
          expect(catalog.mapController.camera.position, camera);
          expect(repository.remoteQueries, remoteQueries);
          keyboardInset.value = 0;
          await tester.pumpAndSettle();
          expect(navigation, findsOneWidget);
          expect(tester.getRect(firstCard).height, closeTo(cardHeight, .01));
          expect(catalog.selectedPlaceId, first.id);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Discover map toolbar keeps its actions and emits haptics', (
    tester,
  ) async {
    final feedback = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') feedback.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    DiscoverBasemap? selected;
    var reset = false;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Center(
            child: DiscoverMapControls(
              basemap: DiscoverBasemap.automatic,
              onBasemapChanged: (value) => selected = value,
              onResetNorth: () => reset = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(_l10n.mapAppearance));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<DiscoverBasemap>, _l10n.mapDay),
    );
    await tester.pumpAndSettle();
    expect(selected, DiscoverBasemap.day);
    await tester.tap(find.byTooltip(_l10n.mapResetNorth));
    await tester.pumpAndSettle();
    expect(reset, isTrue);
    expect(
      feedback.where((value) => value == 'HapticFeedbackType.selectionClick'),
      hasLength(2),
    );
  });

  testWidgets('Discover filter choices fit a narrow dark Arabic layout', (
    tester,
  ) async {
    const locale = Locale('ar');
    const l10n = L10n(locale);
    final catalog = DiscoverMapProvider(
      _DiscoverRepository(),
      location: const _Denied(),
    );
    addTearDown(catalog.dispose);
    await catalog.loadDefinitions(force: true);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.discoverTheme(ThemeData.dark()),
        locale: locale,
        supportedLocales: const [Locale('en'), locale],
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: AlignmentDirectional.topStart,
            child: ListenableBuilder(
              listenable: catalog,
              builder: (_, _) => DiscoverFilterChips(catalog: catalog),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DiscoverFilterChips), findsOneWidget);
    final rating = find.byKey(
      const ValueKey('discover-rating-filter'),
      skipOffstage: false,
    );
    await tester.ensureVisible(rating);
    expect(Directionality.of(tester.element(rating)), TextDirection.rtl);
    await tester.tap(rating);
    await tester.pumpAndSettle();
    expect(find.text(l10n.discoverAnyRating), findsOneWidget);
    await tester.tapAt(const Offset(160, 610));
    await tester.pumpAndSettle();
    expect(find.text(l10n.discoverAnyRating), findsNothing);

    final category = find.byKey(const ValueKey('discover-category-filter'));
    await tester.ensureVisible(category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'مخابز');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CheckboxListTile, 'مخابز'), findsOneWidget);
    expect(find.text('مقاهي'), findsNothing);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'مخابز'));
    await tester.tap(find.text(l10n.catalogApplyGeography));
    await tester.pumpAndSettle();
    expect(catalog.filters.categories, {'bakery'});
    expect(tester.takeException(), isNull);
  });
}
