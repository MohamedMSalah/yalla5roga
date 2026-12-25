import 'dart:async';

import 'package:dartz/dartz.dart' show Either, Left, Right;
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_location_local_store.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/add_edit_location_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';

import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/group_location_privacy.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/location_privacy_settings.dart';
import 'package:yalla_5roga/features/location_privacy/domain/repositories/location_privacy_repository.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/location_onboarding_gate.dart';
import 'package:yalla_5roga/features/shell/presentation/pages/main_shell.dart';

import 'support/location_screen_capture.dart';

const _l = L10n(Locale('en'));

void main() {
  testWidgets(
    'registration and restored pending sessions hold Home and block back',
    (tester) async {
      final createPlatform = ml.MapLibrePlatform.createInstance;
      ml.MapLibrePlatform.createInstance = _MapSurface.new;
      addTearDown(() => ml.MapLibrePlatform.createInstance = createPlatform);
      _denyLocation();
      final auth = AuthProvider(repository: _PendingAuth());
      await auth.restoreSession();
      addTearDown(auth.dispose);
      final preferences = _PendingSetup();
      final privacy = LocationPrivacyProvider(
        preferences,
        _Groups(),
        'fixture-account',
      );
      final locationsApi = _Locations();
      final locations = SavedLocationsProvider(locationsApi, 'fixture-account');
      addTearDown(privacy.dispose);
      addTearDown(locations.dispose);
      final navigator = GlobalKey<NavigatorState>();

      Widget app() => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: privacy),
          ChangeNotifierProvider.value(value: locations),
          Provider<LocationRepository>.value(value: _Lookup()),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) {
            Responsive.init(context);
            return child!;
          },
          home: const Scaffold(body: Text('Previous screen')),
        ),
      );
      void openGate({required bool newlyRegistered}) {
        unawaited(
          navigator.currentState!.push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  LocationOnboardingGate(newAccount: newlyRegistered),
            ),
          ),
        );
      }

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      openGate(newlyRegistered: true);
      await tester.pumpAndSettle();
      final first = tester.widget<AddEditLocationPage>(
        find.byType(AddEditLocationPage),
      );
      expect(locationsApi.loadCalls, 0);
      expect(find.byType(MainShell), findsNothing);
      expect(await navigator.currentState!.maybePop(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(AddEditLocationPage), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      locationsApi.pendingLoad =
          Completer<Either<Failure, SavedLocationSnapshot>>();
      openGate(newlyRegistered: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(locationsApi.loadCalls, 1);
      expect(find.byType(MainShell), findsNothing);
      expect(find.byType(AddEditLocationPage), findsNothing);
      locationsApi.pendingLoad!.complete(const Left(NetworkFailure()));
      await tester.pumpAndSettle();
      final restored = tester.widget<AddEditLocationPage>(
        find.byType(AddEditLocationPage),
      );
      expect(restored.setupClientId, first.setupClientId);
      expect(find.text(_l.onboardingSkip), findsNothing);
      expect(find.byType(MainShell), findsNothing);
    },
  );

  testWidgets(
    'first setup saves the manually selected point only after server confirmation',
    (tester) async {
      final createPlatform = ml.MapLibrePlatform.createInstance;
      ml.MapLibrePlatform.createInstance = _MapSurface.new;
      addTearDown(() => ml.MapLibrePlatform.createInstance = createPlatform);
      _denyLocation();
      await tester.binding.setSurfaceSize(const Size(412, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = _Locations();
      final captureKey = GlobalKey();
      await loadLocationCaptureFonts(tester);
      final local = _LocationStore();
      final provider = SavedLocationsProvider(
        api,
        'fixture-account',
        localStore: local,
      );
      addTearDown(provider.dispose);
      var completed = false;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            Provider<LocationRepository>.value(value: _Lookup()),
          ],
          child: RepaintBoundary(
            key: captureKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.dark,
                fontFamily: locationCaptureFontFamily,
              ),
              localizationsDelegates: const [
                L10n.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              builder: (context, child) {
                Responsive.init(context);
                return child!;
              },
              home: StatefulBuilder(
                builder: (context, setState) => completed
                    ? const Scaffold(body: Text('Setup complete'))
                    : AddEditLocationPage(
                        onSetupComplete: () => setState(() => completed = true),
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l.savedLocationSetUpFirst), findsOneWidget);
      for (final type in [
        _l.savedLocationHome,
        _l.savedLocationWork,
        _l.savedLocationGym,
        _l.savedLocationUniversity,
        _l.savedLocationParents,
        _l.savedLocationCustom,
      ]) {
        expect(find.text(type), findsOneWidget);
      }
      final name = find.widgetWithText(TextField, _l.savedLocationName);
      await tester.tap(find.text(_l.savedLocationWork));
      await tester.pump();
      expect(
        tester.widget<TextField>(name).controller!.text,
        _l.savedLocationWork,
      );
      await tester.enterText(name, 'The Workshop');
      await tester.tap(find.text(_l.savedLocationHome));
      await tester.pump();
      expect(tester.widget<TextField>(name).controller!.text, 'The Workshop');
      final save = find.widgetWithText(
        GradientActionButton,
        _l.savedLocationSaveAndContinue,
      );
      expect(tester.widget<GradientActionButton>(save).onTap, isNull);

      final gps = find.text(_l.savedLocationUseGps);
      await tester.ensureVisible(gps);
      await tester.pumpAndSettle();
      await tester.tap(gps);
      await tester.pumpAndSettle();
      expect(find.text(_l.savedLocationPermissionSettings), findsOneWidget);

      const point = LatLng(30.04, 31.21);
      tester.widget<YallaMapView>(find.byType(YallaMapView)).onTap!(point);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await captureLocationScreen(
        tester,
        captureKey,
        'saved-location-editor-host-no-map.png',
      );
      final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switchTile.value, isTrue);
      expect(switchTile.onChanged, isNull);

      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(completed, isFalse);
      expect(local.queueWrites, 0);
      expect(provider.pending, isEmpty);
      expect(provider.writeFailure, isA<NetworkFailure>());

      api.offline = false;
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(completed, isTrue);
      expect(find.text('Setup complete'), findsOneWidget);
      expect(api.received?.name, 'The Workshop');
      expect(api.received?.latitude, point.latitude);
      expect(api.received?.longitude, point.longitude);
      expect(api.received?.address, isNull);
      expect(api.received?.setAsDefault, isFalse);
      await tester.pump(const Duration(seconds: 2));
    },
  );
}

class _PendingAuth extends Fake implements AuthRepository {
  User _user = const User(
    id: 'fixture-account',
    name: 'Fixture',
    phone: '',
    locationOnboardingCompleted: false,
  );

  @override
  bool get hasFirebaseSession => true;

  @override
  Future<Either<Failure, User>> getCachedUser() async => Right(_user);

  @override
  Future<Either<Failure, User>> saveUser(User user) async {
    _user = user;
    return Right(user);
  }
}

class _Groups extends Fake implements GroupsRepository {}

class _PendingSetup extends Fake implements LocationPrivacyRepository {
  final result = Completer<Either<Failure, LocationPrivacySettings>>();
  int requests = 0;

  @override
  Future<Either<Failure, LocationPrivacySettings>> getSettings() {
    requests++;
    return result.future;
  }

  @override
  Future<bool?> readLocationSetupRequired() async => null;
  @override
  Future<LocationPrivacySettings?> readCachedSettings() async => null;
  @override
  Future<List<PendingLocationPrivacyChange>> readPendingPrivacy() async =>
      const [];
  @override
  Future<void> cacheLocationSetupRequired(bool value) async {}
}

void _denyLocation() {
  final previous = GeolocatorPlatform.instance;
  GeolocatorPlatform.instance = _DeniedGeolocator();
  addTearDown(() => GeolocatorPlatform.instance = previous);
}

class _DeniedGeolocator extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.deniedForever;
}

class _MapSurface extends ml.MapLibrePlatform {
  @override
  Widget buildView(
    Map<String, dynamic> params,
    ml.OnPlatformViewCreatedCallback onCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestures,
  ) => const SizedBox.expand();
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Lookup extends Fake implements LocationRepository {
  @override
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  }) async => const LocationLookup(available: false);
}

class _Locations extends Fake implements SavedLocationUseCases {
  bool offline = true;
  int loadCalls = 0;
  Completer<Either<Failure, SavedLocationSnapshot>>? pendingLoad;
  SavedLocationDraft? received;

  @override
  Future<Either<Failure, SavedLocationSnapshot>> load() async {
    loadCalls++;
    if (pendingLoad != null) return pendingLoad!.future;
    return const Right((locations: [], defaultLocation: null));
  }

  @override
  Future<Either<Failure, SavedLocation>> save(
    SavedLocationDraft draft, {
    String? id,
  }) async {
    if (offline) return const Left(NetworkFailure());
    received = draft;
    return Right(
      SavedLocation(
        id: draft.clientId!,
        name: draft.name,
        type: draft.type,
        latitude: draft.latitude,
        longitude: draft.longitude,
        isDefault: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
  }
}

class _LocationStore implements SavedLocationLocalStore {
  int queueWrites = 0;
  @override
  Future<SavedLocationSnapshot?> read(String owner) async => null;
  @override
  Future<bool> write(String owner, SavedLocationSnapshot? view) async => true;
  @override
  Future<List<PendingLocationChange>> pending(String owner) async => const [];
  @override
  Future<bool> writePending(
    String owner,
    List<PendingLocationChange> changes,
  ) async {
    queueWrites++;
    return true;
  }
}
