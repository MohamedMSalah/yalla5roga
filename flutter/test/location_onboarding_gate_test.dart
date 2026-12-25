import 'dart:async';

import 'package:dartz/dartz.dart' show Either, Left, Right;
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/group_location_privacy.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/location_privacy_settings.dart';
import 'package:yalla_5roga/features/location_privacy/domain/repositories/location_privacy_repository.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/default_starting_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_location_local_store.dart';
import 'package:yalla_5roga/features/saved_locations/domain/usecases/saved_location_usecases.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/add_edit_location_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/location_onboarding_gate.dart';

const _l = L10n(Locale('en'));
const _account = 'gate-test-account';

SavedLocation _loc({String id = 'loc-1', String name = 'Home'}) => SavedLocation(
  id: id,
  name: name,
  type: SavedLocationType.home,
  latitude: 30.0444,
  longitude: 31.2357,
  isDefault: true,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

SavedLocationSnapshot _snapshotWith(List<SavedLocation> rows) => (
  locations: rows,
  defaultLocation: rows.isEmpty
      ? null
      : DefaultStartingLocation.personal(rows.first),
);

void main() {
  setUp(() {
    final createPlatform = ml.MapLibrePlatform.createInstance;
    ml.MapLibrePlatform.createInstance = _MapSurface.new;
    addTearDown(() => ml.MapLibrePlatform.createInstance = createPlatform);
    final prevGeo = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _DeniedGeolocator();
    addTearDown(() => GeolocatorPlatform.instance = prevGeo);
  });

  Future<
    ({
      AuthProvider auth,
      SavedLocationsProvider locations,
      _FakeLocationsUseCases remote,
      _FakeLocationStore localStore,
      _FakePrivacyRepo privacyRepo,
      ValueNotifier<int> shellMounts,
      ValueNotifier<int> shellDisposals,
      GlobalKey<NavigatorState> navigator,
    })
  >
  pumpGate(
    WidgetTester tester, {
    required User user,
    bool? cachedSetupRequired,
    SavedLocationSnapshot? cachedSnapshot,
    required Either<Failure, SavedLocationSnapshot> Function() onLoad,
    bool newAccount = false,
    Locale locale = const Locale('en'),
    bool dark = false,
    double textScale = 1.0,
  }) async {
    final authRepo = _FakeAuthRepo(user);
    final auth = AuthProvider(repository: authRepo);
    await auth.restoreSession();
    final privacyRepo = _FakePrivacyRepo(cachedRequired: cachedSetupRequired);
    final privacy = LocationPrivacyProvider(privacyRepo, _FakeGroups(), _account);
    final remote = _FakeLocationsUseCases(onLoad);
    final localStore = _FakeLocationStore(cachedSnapshot);
    final locations = SavedLocationsProvider(
      remote,
      _account,
      localStore: localStore,
    );
    addTearDown(auth.dispose);
    addTearDown(privacy.dispose);
    addTearDown(locations.dispose);
    final shellMounts = ValueNotifier<int>(0);
    final shellDisposals = ValueNotifier<int>(0);
    final navigator = GlobalKey<NavigatorState>();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: privacy),
          ChangeNotifierProvider.value(value: locations),
          Provider<LocationRepository>.value(value: _FakeLookup()),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          locale: locale,
          supportedLocales: L10n.supportedLocales,
          theme: dark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true),
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) {
            Responsive.init(context);
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            );
          },
          home: LocationOnboardingGate(
            newAccount: newAccount,
            shellBuilder: (context) => _StubShell(
              onMount: () => shellMounts.value++,
              onDispose: () => shellDisposals.value++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (
      auth: auth,
      locations: locations,
      remote: remote,
      localStore: localStore,
      privacyRepo: privacyRepo,
      shellMounts: shellMounts,
      shellDisposals: shellDisposals,
      navigator: navigator,
    );
  }

  testWidgets(
    'existing user with stale completed flags cannot bypass empty backend locations',
    (tester) async {
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Existing User',
          phone: '',
          locationOnboardingCompleted: true,
          isLegacyLocationSetupSession: true,
        ),
        cachedSetupRequired: false,
        onLoad: () => Right(_snapshotWith(const [])),
      );

      expect(ctx.remote.loadCalls, 1);
      expect(find.byType(AddEditLocationPage), findsOneWidget);
      expect(find.text(_l.savedLocationSetUpFirst), findsOneWidget);
      expect(find.byType(_StubShell), findsNothing);
      expect(ctx.shellMounts.value, 0);
      expect(ctx.auth.user?.locationOnboardingCompleted, isFalse);
      expect(ctx.privacyRepo.cachedRequired, isTrue);
    },
  );

  testWidgets(
    'existing user with valid backend saved location enters shell',
    (tester) async {
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Existing User',
          phone: '',
          locationOnboardingCompleted: false,
        ),
        cachedSetupRequired: true,
        onLoad: () => Right(_snapshotWith([_loc()])),
      );

      expect(find.byType(_StubShell), findsOneWidget);
      expect(find.byType(AddEditLocationPage), findsNothing);
      expect(ctx.shellMounts.value, 1);
      expect(ctx.auth.user?.locationOnboardingCompleted, isTrue);
      expect(ctx.privacyRepo.cachedRequired, isFalse);
    },
  );

  testWidgets(
    'deleting the last saved location on a pushed route immediately pops and locks setup',
    (tester) async {
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Owner',
          phone: '',
          locationOnboardingCompleted: true,
        ),
        onLoad: () => Right(_snapshotWith([_loc(id: 'only-one')])),
      );

      expect(find.byType(_StubShell), findsOneWidget);
      unawaited(
        ctx.navigator.currentState!.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('My Locations Route')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My Locations Route'), findsOneWidget);

      final deleted = await ctx.locations.delete('only-one');
      expect(deleted, isTrue);
      await tester.pumpAndSettle();

      expect(find.text('My Locations Route'), findsNothing);
      expect(find.byType(_StubShell), findsNothing);
      expect(ctx.shellDisposals.value, 1);
      expect(find.byType(AddEditLocationPage), findsOneWidget);
      expect(ctx.privacyRepo.cachedRequired, isTrue);
      expect(ctx.auth.user?.locationOnboardingCompleted, isFalse);

      // Back navigation must not bypass mandatory setup.
      await ctx.navigator.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(AddEditLocationPage), findsOneWidget);
      expect(find.byType(_StubShell), findsNothing);
    },
  );

  testWidgets(
    'multi-device deletion detected on refresh immediately pops pushed routes and locks setup',
    (tester) async {
      var remoteLocations = [_loc(id: 'remote-1')];
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Owner',
          phone: '',
          locationOnboardingCompleted: true,
        ),
        onLoad: () => Right(_snapshotWith(remoteLocations)),
      );

      expect(find.byType(_StubShell), findsOneWidget);
      unawaited(
        ctx.navigator.currentState!.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Pushed Deep Link Page')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pushed Deep Link Page'), findsOneWidget);

      remoteLocations = [];
      await ctx.locations.invalidateLoaded();
      await tester.pumpAndSettle();

      expect(find.text('Pushed Deep Link Page'), findsNothing);
      expect(find.byType(_StubShell), findsNothing);
      expect(find.byType(AddEditLocationPage), findsOneWidget);
    },
  );

  testWidgets(
    'failed API request is never treated as empty and retries cleanly into shell',
    (tester) async {
      var attempt = 0;
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Owner',
          phone: '',
          locationOnboardingCompleted: true,
        ),
        onLoad: () {
          attempt++;
          if (attempt == 1) return const Left(ServerFailure('boom'));
          return Right(_snapshotWith([_loc()]));
        },
      );

      expect(find.text(_l.locationSetupCheckFailed), findsOneWidget);
      expect(find.byType(_StubShell), findsNothing);
      expect(find.byType(AddEditLocationPage), findsNothing);
      expect(ctx.shellMounts.value, 0);

      await tester.tap(find.text(_l.retry));
      await tester.pumpAndSettle();
      expect(find.byType(_StubShell), findsOneWidget);
      expect(ctx.shellMounts.value, 1);
    },
  );

  testWidgets(
    'offline mode with valid cached location enters shell; failed refresh keeps shell; empty reconnect locks setup',
    (tester) async {
      var online = false;
      var remoteList = <SavedLocation>[];
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Owner',
          phone: '',
          locationOnboardingCompleted: true,
        ),
        cachedSnapshot: _snapshotWith([_loc(id: 'cached-1')]),
        onLoad: () => online
            ? Right(_snapshotWith(remoteList))
            : const Left(NetworkFailure()),
      );

      expect(find.byType(_StubShell), findsOneWidget);
      expect(find.byType(AddEditLocationPage), findsNothing);

      // Failed background refresh must never be treated as empty.
      await ctx.locations.invalidateLoaded();
      await tester.pumpAndSettle();
      expect(find.byType(_StubShell), findsOneWidget);
      expect(find.byType(AddEditLocationPage), findsNothing);

      // Reconnect revealing multi-device deletion locks setup immediately.
      online = true;
      await ctx.locations.invalidateLoaded();
      await tester.pumpAndSettle();
      expect(find.byType(_StubShell), findsNothing);
      expect(find.byType(AddEditLocationPage), findsOneWidget);
    },
  );

  testWidgets(
    'deleting default location while another exists keeps shell active and promotes remaining',
    (tester) async {
      final home = _loc(id: 'home-1', name: 'Home');
      final work = SavedLocation(
        id: 'work-2',
        name: 'Work',
        type: SavedLocationType.work,
        latitude: 30.06,
        longitude: 31.22,
        isDefault: false,
        createdAt: DateTime.utc(2026, 1, 2),
        updatedAt: DateTime.utc(2026, 1, 2),
      );
      final ctx = await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'Owner',
          phone: '',
          locationOnboardingCompleted: true,
        ),
        onLoad: () => Right(_snapshotWith([home, work])),
      );
      ctx.remote.nextDeleteDefault = DefaultStartingLocation.personal(work);

      expect(find.byType(_StubShell), findsOneWidget);
      final deleted = await ctx.locations.delete('home-1');
      expect(deleted, isTrue);
      await tester.pumpAndSettle();

      expect(find.byType(_StubShell), findsOneWidget);
      expect(find.byType(AddEditLocationPage), findsNothing);
      expect(ctx.locations.locations.map((l) => l.id), ['work-2']);
      expect(ctx.locations.defaultLocation?.referenceId, 'work-2');
      expect(ctx.locations.requiresMandatorySetup, isFalse);
    },
  );

  testWidgets(
    'mandatory location setup renders cleanly in Arabic RTL dark mode at narrow width and 1.6x text scale',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const ar = L10n(Locale('ar'));

      await pumpGate(
        tester,
        user: const User(
          id: _account,
          name: 'New User',
          phone: '',
          locationOnboardingCompleted: false,
        ),
        newAccount: true,
        locale: ar.locale,
        dark: true,
        textScale: 1.6,
        onLoad: () => Right(_snapshotWith(const [])),
      );

      final heading = tester.element(find.text(ar.savedLocationSetUpFirst));
      expect(Directionality.of(heading), TextDirection.rtl);
      expect(Theme.of(heading).brightness, Brightness.dark);
      expect(find.byType(AddEditLocationPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'account switch resets gate and re-verifies the new account against backend',
    (tester) async {
      const accountB = 'gate-test-account-b';
      final userA = const User(
        id: _account,
        name: 'User A',
        phone: '',
        locationOnboardingCompleted: true,
      );
      final userB = const User(
        id: accountB,
        name: 'User B',
        phone: '',
        locationOnboardingCompleted: true,
      );
      final authRepo = _SwitchableAuthRepo(userA);
      final auth = AuthProvider(repository: authRepo);
      await auth.restoreSession();
      final privacyRepo = _FakePrivacyRepo(cachedRequired: false);
      final privacy = LocationPrivacyProvider(privacyRepo, _FakeGroups(), _account);
      var returnEmpty = false;
      final remote = _FakeLocationsUseCases(
        () => Right(_snapshotWith(returnEmpty ? const [] : [_loc()])),
      );
      final locations = SavedLocationsProvider(remote, _account);
      addTearDown(auth.dispose);
      addTearDown(privacy.dispose);
      addTearDown(locations.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider.value(value: privacy),
            ChangeNotifierProvider.value(value: locations),
            Provider<LocationRepository>.value(value: _FakeLookup()),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) {
              Responsive.init(context);
              return child!;
            },
            home: LocationOnboardingGate(
              shellBuilder: (_) => _StubShell(onMount: () {}, onDispose: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(_StubShell), findsOneWidget);

      // Switch to account B whose backend has 0 saved locations.
      returnEmpty = true;
      locations.bindAccount(accountB);
      privacy.bindAccount(accountB);
      authRepo.current = userB;
      await auth.restoreSession();
      await tester.pumpAndSettle();

      expect(find.byType(_StubShell), findsNothing);
      expect(find.byType(AddEditLocationPage), findsOneWidget);
      expect(remote.loadCalls, 2);
    },
  );
}

class _StubShell extends StatefulWidget {
  const _StubShell({required this.onMount, required this.onDispose});

  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_StubShell> createState() => _StubShellState();
}

class _StubShellState extends State<_StubShell> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('Main Shell'));
}

class _FakeAuthRepo extends Fake implements AuthRepository {
  _FakeAuthRepo(this._user);

  User _user;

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

class _FakeGroups extends Fake implements GroupsRepository {}

class _FakePrivacyRepo extends Fake implements LocationPrivacyRepository {
  _FakePrivacyRepo({this.cachedRequired});

  bool? cachedRequired;

  @override
  Future<bool?> readLocationSetupRequired() async => cachedRequired;

  @override
  Future<LocationPrivacySettings?> readCachedSettings() async => null;

  @override
  Future<List<PendingLocationPrivacyChange>> readPendingPrivacy() async =>
      const [];

  @override
  Future<void> cacheLocationSetupRequired(bool value) async {
    cachedRequired = value;
  }
}

class _FakeLocationsUseCases extends Fake implements SavedLocationUseCases {
  _FakeLocationsUseCases(this._onLoad);

  final Either<Failure, SavedLocationSnapshot> Function() _onLoad;
  int loadCalls = 0;
  DefaultStartingLocation? nextDeleteDefault;

  @override
  Future<Either<Failure, SavedLocationSnapshot>> load() async {
    loadCalls++;
    return _onLoad();
  }

  @override
  Future<Either<Failure, DefaultStartingLocation?>> delete(String id) async =>
      Right(nextDeleteDefault);
}

class _SwitchableAuthRepo extends Fake implements AuthRepository {
  _SwitchableAuthRepo(this.current);

  User current;

  @override
  bool get hasFirebaseSession => true;

  @override
  Future<Either<Failure, User>> getCachedUser() async => Right(current);

  @override
  Future<Either<Failure, User>> saveUser(User user) async {
    current = user;
    return Right(user);
  }
}

class _FakeLocationStore implements SavedLocationLocalStore {
  _FakeLocationStore(this._cached);

  SavedLocationSnapshot? _cached;

  @override
  Future<SavedLocationSnapshot?> read(String owner) async => _cached;

  @override
  Future<bool> write(String owner, SavedLocationSnapshot? view) async {
    _cached = view;
    return true;
  }

  @override
  Future<List<PendingLocationChange>> pending(String owner) async => const [];

  @override
  Future<bool> writePending(
    String owner,
    List<PendingLocationChange> changes,
  ) async => true;
}

class _FakeLookup extends Fake implements LocationRepository {
  @override
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  }) async => const LocationLookup(available: false);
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
