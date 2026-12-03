import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'package:dartz/dartz.dart' show Either, Right;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_page.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/saved_outing.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/location_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/pick_location_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/create_outing_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';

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
        scheduleMicrotask(() => onMapStyleLoadedPlatform(null));
      });
    }
    return const ColoredBox(
      color: Colors.transparent,
      child: SizedBox.expand(),
    );
  }

  @override
  Future<void> initPlatform(int id) async {}
  @override
  Future<ml.CameraPosition?> updateMapOptions(
    Map<String, dynamic> update,
  ) async => null;
  @override
  Future<bool?> animateCamera(
    ml.CameraUpdate update, {
    Duration? duration,
  }) async => true;
  @override
  Future<bool?> moveCamera(ml.CameraUpdate update) async => true;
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

class _NotificationsRepository implements NotificationsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DiscoverRepository implements DiscoverRepository, PlaceGeographyCatalog {
  static const cafe = SuggestedPlace(
    id: 'discover-cafe',
    name: 'Cairo Cafe',
    area: 'Downtown',
    countryId: 'egypt',
    governorateId: 'cairo',
    areaId: 'downtown',
    latitude: 30,
    longitude: 31,
    vibe: OutingVibe.food,
    coverImageUrl: '',
  );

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
  }) async => const Right([]);
  @override
  Future<Either<Failure, List<SuggestedPlace>>> queryPlaces(
    PlaceFilters filters, {
    int offset = 0,
    bool forceRefresh = false,
    Future<void>? cancelled,
  }) async =>
      Right(offset == 0 && filters.matches(cafe.toOutingPlace()) ? [cafe] : []);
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

Widget _app(Widget home) => GetMaterialApp(
  localizationsDelegates: const [
    L10n.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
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

  testWidgets('Discover filters its map and selects a place preview', (
    tester,
  ) async {
    final discover = DiscoverProvider(repository: _DiscoverRepository());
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
    await tester.tap(find.text(_l10n.catalogGeography));
    await tester.pumpAndSettle();
    final fields = find.byType(DropdownButtonFormField<String>);
    expect(
      tester.widget<DropdownButtonFormField<String>>(fields.at(1)).onChanged,
      isNull,
    );
    for (final (index, label) in [
      (0, 'Egypt'),
      (1, 'Cairo'),
      (2, 'Downtown district'),
    ]) {
      await tester.tap(fields.at(index));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(_l10n.catalogApplyGeography));
    await tester.pumpAndSettle();
    expect(find.text('Cairo Cafe'), findsWidgets);
    expect(find.text(_l10n.catalogClearFilters), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Unknown');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Cairo Cafe'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Cairo');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cairo Cafe').first);
    await tester.tap(find.text('Cairo Cafe').first);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.discoverCreateOutingHere), findsOneWidget);
  });
}
