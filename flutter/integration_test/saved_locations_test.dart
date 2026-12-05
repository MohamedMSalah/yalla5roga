import 'package:dartz/dartz.dart' show Either, Left, Right, Unit, unit;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';
import 'package:yalla_5roga/features/saved_locations/data/datasources/saved_location_snapshot_store.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/default_starting_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/add_edit_location_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_card.dart';

const _locale = L10n(Locale('en'));
const _point = LatLng(30.04, 31.21);
const _owner = 'device-saved-locations-fixture';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('configures, edits and manages saved locations on the device', (
    tester,
  ) async {
    final api = _Locations();
    final provider = SavedLocationsProvider(api, _owner);
    addTearDown(provider.dispose);
    await tester.pumpWidget(_app(provider, const MyLocationsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_locale.savedLocationParents));
    await tester.pumpAndSettle();
    expect(find.text(_locale.savedLocationCustomName), findsNothing);
    final action = find.byType(GradientActionButton);
    expect(tester.widget<GradientActionButton>(action).onTap, isNull);

    await tester.enterText(find.byType(TextField).first, 'Dokki');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.text('El Tahrir Street'));
    await tester.pumpAndSettle();
    expect(find.text('El Tahrir Street, Dokki'), findsOneWidget);

    await _tapInList(tester, find.text(_locale.savedLocationCustom));
    final name = find.widgetWithText(
      TextField,
      _locale.savedLocationCustomName,
    );
    expect(name, findsOneWidget);
    expect(tester.widget<GradientActionButton>(action).onTap, isNull);
    await _tapInList(tester, find.text(_locale.savedLocationParents));
    expect(name, findsNothing);
    await _tapInList(tester, find.byType(Switch));
    await _tapInList(tester, action);
    expect(api.rows.single.type, SavedLocationType.parentsHouse);
    expect(api.rows.single.latitude, _point.latitude);
    expect(api.rows.single.longitude, _point.longitude);
    expect(api.defaultId, api.rows.single.id);
    expect(find.text(_locale.startingDefaultIndicator), findsOneWidget);

    await _tapInList(tester, find.byType(SavedLocationCard));
    await _tapInList(tester, find.text(_locale.savedLocationWork));
    await _tapInList(tester, action);
    expect(api.rows.single.type, SavedLocationType.work);
    expect(api.defaultId, api.rows.single.id);

    await _tapInList(tester, find.byType(PopupMenuButton<VoidCallback>));
    await tester.tap(find.text(_locale.startingLocationClear).last);
    await tester.pumpAndSettle();
    expect(api.defaultId, isNull);
    expect(find.text(_locale.startingDefaultIndicator), findsNothing);

    await _tapInList(tester, find.byType(PopupMenuButton<VoidCallback>));
    await tester.tap(find.text(_locale.savedLocationDelete).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_locale.savedLocationDelete).last);
    await tester.pumpAndSettle();
    expect(api.rows, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('renders Arabic RTL in a dark theme and keeps an offline draft', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SavedLocationSnapshotStore(
      OfflineSnapshots(prefs, () => _owner, 'https://fixture.invalid'),
    );
    final api = _Locations();
    final provider = SavedLocationsProvider(api, _owner, localStore: store);
    addTearDown(provider.dispose);
    const l = L10n(Locale('ar'));
    await tester.pumpWidget(
      _app(provider, const MyLocationsPage(), locale: l.locale, dark: true),
    );
    await tester.pumpAndSettle();
    final types = tester.element(find.text(l.savedLocationQuickTypes));
    expect(Directionality.of(types), TextDirection.rtl);
    expect(Theme.of(types).brightness, Brightness.dark);
    await _tapInList(tester, find.text(l.savedLocationGym));
    await tester.enterText(find.byType(TextField).first, 'Dokki');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.text('El Tahrir Street'));
    await tester.pumpAndSettle();
    api.offline = true;
    await _tapInList(tester, find.byType(GradientActionButton));
    expect(find.text(l.savedLocationPending), findsOneWidget);
    expect(api.rows, isEmpty);
    expect(store.pending(_owner), hasLength(1));
    expect(store.pending('different account'), isEmpty);

    final restored = SavedLocationsProvider(api, _owner, localStore: store);
    addTearDown(restored.dispose);
    api.offline = false;
    await restored.recover();
    expect(restored.locations.single.type, SavedLocationType.gym);
    expect(restored.defaultLocation, isNull);
    expect(restored.pending, isEmpty);
    expect(store.pending(_owner), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('moves the physical MapLibre map beneath the fixed pin', (
    tester,
  ) async {
    final api = _Locations();
    final provider = SavedLocationsProvider(api, _owner);
    addTearDown(provider.dispose);
    final lookup = _Lookup();
    await tester.pumpWidget(
      _app(provider, const MyLocationsPage(), lookup: lookup),
    );
    await tester.pumpAndSettle();
    await _tapInList(tester, find.text(_locale.savedLocationHome));
    await _tapInList(tester, find.text(_locale.savedLocationMapAction));
    final confirm = find.widgetWithText(
      CustomButton,
      _locale.selectMapLocation,
    );
    final visualPin = find.byIcon(Icons.location_on_rounded);
    expect(visualPin, findsOneWidget);
    await _waitFor(
      tester,
      () => tester.widget<CustomButton>(confirm).onPressed != null,
    );
    final center = tester.getCenter(visualPin);
    await tester.dragFrom(center + const Offset(0, 28), const Offset(72, -75));
    await _waitFor(
      tester,
      () => tester.widget<CustomButton>(confirm).onPressed != null,
    );
    expect(tester.getCenter(visualPin), center);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.byType(AddEditLocationPage), findsOneWidget);
    expect(lookup.reversed, isNotNull);
    expect(lookup.reversed, isNot(const LatLng(30.0444, 31.2357)));
    await _tapInList(tester, find.byType(GradientActionButton));
    expect(api.rows.single.latitude, lookup.reversed!.latitude);
    expect(api.rows.single.longitude, lookup.reversed!.longitude);
    expect(api.rows.single.address, 'El Tahrir Street, Dokki');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('uses the physical device GPS without setting a default', (
    tester,
  ) async {
    final api = _Locations();
    final provider = SavedLocationsProvider(api, _owner);
    addTearDown(provider.dispose);
    final lookup = _Lookup();
    await tester.pumpWidget(
      _app(provider, const MyLocationsPage(), lookup: lookup),
    );
    await tester.pumpAndSettle();
    await _tapInList(tester, find.text(_locale.savedLocationUniversity));
    await _tapInList(tester, find.text(_locale.currentLocation));
    await _waitFor(tester, () => lookup.reversed != null);
    await _tapInList(tester, find.byType(GradientActionButton));
    final saved = api.rows.single;
    expect(saved.latitude == lookup.reversed!.latitude, isTrue);
    expect(saved.longitude == lookup.reversed!.longitude, isTrue);
    expect(api.defaultId, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _waitFor(WidgetTester tester, bool Function() ready) async {
  final stopwatch = Stopwatch()..start();
  while (!ready() && stopwatch.elapsed < const Duration(seconds: 25)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(ready(), isTrue);
}

Future<void> _tapInList(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Widget _app(
  SavedLocationsProvider locations,
  Widget page, {
  Locale locale = const Locale('en'),
  bool dark = false,
  _Lookup? lookup,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider.value(value: locations),
    Provider<LocationRepository>.value(value: lookup ?? _Lookup()),
  ],
  child: GetMaterialApp(
    home: page,
    locale: locale,
    supportedLocales: L10n.supportedLocales,
    localizationsDelegates: const [
      L10n.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
    builder: (context, child) {
      Responsive.init(context);
      return child!;
    },
  ),
);

class _Lookup implements LocationRepository {
  LatLng? reversed;
  static const _result = LocationLookup(
    hits: [
      LocationHit(
        id: 'address',
        name: 'El Tahrir Street',
        area: 'Dokki',
        latitude: 30.04,
        longitude: 31.21,
      ),
    ],
  );

  @override
  Future<LocationLookup> search(
    String query, {
    required String language,
    required Future<void> cancelled,
  }) async => _result;

  @override
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  }) async {
    reversed = LatLng(latitude, longitude);
    return _result;
  }
}

class _Locations extends Fake implements SavedLocationUseCases {
  final rows = <SavedLocation>[];
  String? defaultId;
  bool offline = false;

  @override
  Future<Either<Failure, List<SavedLocation>>> list() async =>
      offline ? const Left(NetworkFailure()) : Right(List.of(rows));

  @override
  Future<Either<Failure, DefaultStartingLocation?>> getDefault() async {
    if (offline) return const Left(NetworkFailure());
    final selected = rows.where((row) => row.id == defaultId).firstOrNull;
    return Right(
      selected == null ? null : DefaultStartingLocation.personal(selected),
    );
  }

  @override
  Future<Either<Failure, SavedLocation>> save(
    SavedLocationDraft draft, {
    String? id,
  }) async {
    if (offline) return const Left(NetworkFailure());
    final savedId = id ?? draft.clientId!;
    if (draft.setAsDefault) defaultId = savedId;
    final index = rows.indexWhere((row) => row.id == savedId);
    final saved = SavedLocation(
      id: savedId,
      name: draft.name,
      type: draft.type,
      latitude: draft.latitude,
      longitude: draft.longitude,
      address: draft.address,
      approximateArea: draft.approximateArea,
      isDefault: defaultId == savedId,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 2),
    );
    if (index == -1) {
      rows.add(saved);
    } else {
      rows[index] = saved;
    }
    return Right(saved);
  }

  @override
  Future<Either<Failure, Unit>> clearDefault() async {
    defaultId = null;
    return const Right(unit);
  }

  @override
  Future<Either<Failure, Unit>> delete(String id) async {
    if (defaultId == id) defaultId = null;
    rows.removeWhere((row) => row.id == id);
    return const Right(unit);
  }
}
