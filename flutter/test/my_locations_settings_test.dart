import 'package:dartz/dartz.dart' show Either, Left, Right;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/group_location_privacy.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/location_privacy_settings.dart';
import 'package:yalla_5roga/features/location_privacy/domain/repositories/location_privacy_repository.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/default_starting_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_location_local_store.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_card.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/routing_capabilities.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/domain/repositories/transportation_preferences_repository.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';

import 'support/location_screen_capture.dart';

const _owner = 'locations-widget-fixture';
const _l = L10n(Locale('en'));

void main() {
  testWidgets(
    'shows the default first and applies its replacement in a sheet',
    (tester) async {
      final locations = _Locations();
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadLocationCaptureFonts(tester);
      final captureKey = GlobalKey();
      await _show(tester, locations, captureKey: captureKey, dark: true);
      await captureLocationScreen(tester, captureKey, 'my-locations-dark.png');
      expect(find.text(_l.savedLocationList), findsOneWidget);
      expect(find.text(_l.savedLocationQuickTypes), findsNothing);
      expect(find.text(_l.defaultStartingLocation), findsNothing);
      expect(
        tester
            .widgetList<SavedLocationCard>(find.byType(SavedLocationCard))
            .map((card) => card.location.name),
        ['Work point', 'Home point'],
      );
      final change = find.text(_l.startingLocationChange);
      expect(
        tester.getTopLeft(change).dy,
        greaterThan(tester.getBottomLeft(find.text('Home point')).dy),
      );
      await tester.tap(change);
      await tester.pumpAndSettle();
      expect(find.byType(RadioListTile<String>), findsNWidgets(2));

      await tester.tap(
        find.widgetWithText(RadioListTile<String>, 'Home point'),
      );
      await tester.pumpAndSettle();
      await captureLocationScreen(
        tester,
        captureKey,
        'default-location-sheet-dark.png',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(locations.current.referenceId, 'home');
      expect(
        tester
            .widgetList<SavedLocationCard>(find.byType(SavedLocationCard))
            .where((card) => card.isDefault)
            .single
            .location
            .name,
        'Home point',
      );
    },
  );

  testWidgets('wraps My Locations at compact width in Arabic and large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const arabic = L10n(Locale('ar'));
    await _show(
      tester,
      _Locations(),
      locale: arabic.locale,
      dark: true,
      scale: 1.8,
    );
    final heading = tester.element(find.text(arabic.savedLocationList));
    expect(Directionality.of(heading), TextDirection.rtl);
    expect(Theme.of(heading).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers supported transportation inside My Locations', (
    tester,
  ) async {
    final repository = _Transportation();
    await _show(tester, _Locations(), transportation: repository);
    final selector = find.text(_l.transportationDefault);
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    final walking = find.text(_l.transportationWalking).last;
    await tester.ensureVisible(walking);
    expect(find.text(_l.transportationMetro), findsNothing);
    await tester.tap(walking);
    await tester.pumpAndSettle();
    expect(repository.mode, TransportationMode.walking);
    expect(find.byType(MyLocationsPage), findsOneWidget);
  });

  for (final (locale, width, scale) in [
    (const Locale('ar'), 320.0, 2.0),
    (const Locale('en'), 1000.0, 1.0),
  ]) {
    testWidgets(
      'shows the offline notice below the heading in ${locale.languageCode}',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final locations = _Locations();
        final l = L10n(locale);
        await _show(tester, locations, locale: locale, scale: scale);
        expect(find.byType(AppOfflineIndicator), findsNothing);

        locations.offline = true;
        final page = tester.element(find.byType(RefreshIndicator));
        await page.read<SavedLocationsProvider>().refresh();
        await tester.pumpAndSettle();

        final notice = find.byType(AppOfflineIndicator);
        final heading = find.text(l.savedLocationList);
        final firstCard = find.byType(SavedLocationCard).first;
        expect(find.text(l.offlineStatus), findsOneWidget);
        expect(
          tester.getTopLeft(notice).dy,
          greaterThan(tester.getBottomLeft(heading).dy),
        );
        expect(
          tester.getTopLeft(firstCard).dy,
          greaterThan(tester.getBottomLeft(notice).dy),
        );
        expect(tester.getSize(notice).width, tester.getSize(firstCard).width);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _show(
  WidgetTester tester,
  _Locations locations, {
  _Transportation? transportation,
  GlobalKey? captureKey,
  bool dark = false,
  Locale locale = const Locale("en"),
  double scale = 1,
}) async {
  final saved = SavedLocationsProvider(locations, _owner);
  final transport = TransportationPreferencesProvider(
    transportation ?? _Transportation(),
    _owner,
  );
  final privacy = LocationPrivacyProvider(_Privacy(), _Groups(), _owner);
  addTearDown(saved.dispose);
  addTearDown(transport.dispose);
  addTearDown(privacy.dispose);
  final app = MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: saved),
      ChangeNotifierProvider.value(value: transport),
      ChangeNotifierProvider.value(value: privacy),
    ],
    child: GetMaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: L10n.supportedLocales,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: locationCaptureFontFamily,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      localizationsDelegates: const [
        L10n.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) {
        Responsive.init(context);
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        );
      },
      home: const MyLocationsPage(),
    ),
  );
  await tester.pumpWidget(RepaintBoundary(key: captureKey, child: app));
  await tester.pumpAndSettle();
}

class _Locations extends Fake implements SavedLocationUseCases {
  bool offline = false;
  final rows = [
    _location('home', 'Home point', SavedLocationType.home),
    _location('work', 'Work point', SavedLocationType.work),
  ];
  late DefaultStartingLocation current = DefaultStartingLocation.personal(
    rows.last,
  );

  @override
  Future<Either<Failure, SavedLocationSnapshot>> load() async => offline
      ? const Left(NetworkFailure())
      : Right((locations: rows, defaultLocation: current));

  @override
  Future<Either<Failure, DefaultStartingLocation>> setDefault(
    StartingLocationSource source,
    String id,
  ) async {
    current = DefaultStartingLocation.personal(
      rows.singleWhere((row) => row.id == id),
    );
    return Right(current);
  }
}

SavedLocation _location(String id, String name, SavedLocationType type) =>
    SavedLocation(
      id: id,
      name: name,
      type: type,
      latitude: 30,
      longitude: 31,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

class _Transportation extends Fake
    implements TransportationPreferencesRepository {
  TransportationMode mode = TransportationMode.car;

  @override
  Future<Either<Failure, TransportationPreference>>
  getTransportationPreference() async =>
      Right(TransportationPreference(defaultMode: mode));

  @override
  Future<Either<Failure, TransportationPreference>>
  updateTransportationPreference(
    TransportationMode? value, {
    TransportationPreference? expected,
  }) async {
    mode = value!;
    return Right(TransportationPreference(defaultMode: mode));
  }

  @override
  Future<Either<Failure, List<RoutingCapabilities>>>
  getRoutingCapabilities() async => Right([
    for (final mode in [TransportationMode.car, TransportationMode.walking])
      RoutingCapabilities(
        mode: mode,
        canStorePreference: true,
        supportsRoutes: true,
        supportsMatrices: true,
        supportsDistance: true,
        supportsDuration: true,
        supportsAlternatives: false,
        supportsIsochrones: false,
        supportsDepartureTime: false,
        unavailabilityReasonCode: null,
      ),
  ]);
}

class _Privacy extends Fake implements LocationPrivacyRepository {
  @override
  Future<LocationPrivacySettings?> readCachedSettings() async => null;

  @override
  Future<void> cacheSettings(LocationPrivacySettings? value) async {}
  @override
  Future<List<PendingLocationPrivacyChange>> readPendingPrivacy() async =>
      const [];
  @override
  Future<Either<Failure, LocationPrivacySettings>> getSettings() async => Right(
    LocationPrivacySettings(
      visibility: LocationVisibility.approximate,
      automaticUsageEnabled: false,
      consentAt: null,
      consentPolicyVersion: null,
      requiredPolicyVersion: LocationPrivacySettings.supportedPolicyVersion,
      updatedAt: DateTime.utc(2026),
      setupStatus: LocationSetupStatus.consentRequired,
    ),
  );
}

class _Groups extends Fake implements GroupsRepository {}
