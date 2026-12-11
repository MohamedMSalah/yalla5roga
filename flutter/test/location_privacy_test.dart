import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_info_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/group_location_privacy.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/location_privacy_settings.dart';
import 'package:yalla_5roga/features/location_privacy/domain/repositories/location_privacy_repository.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/pages/location_privacy_page.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_location_privacy_sheet.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

import 'support/location_screen_capture.dart';

void main() {
  testWidgets('Group Info restores effective privacy without a GET', (
    tester,
  ) async {
    final repository = _PrivacyRepository();
    final previous = LocationPrivacyProvider(repository, _Groups(), 'owner');
    await Future.wait([previous.refreshSettings(), previous.refreshGroups()]);
    previous.dispose();
    repository
      ..settingsReads = 0
      ..groupReads = 0
      ..online = false;
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);

    await tester.pumpWidget(_app(provider, initialRoute: '/group-settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Location Privacy'), 160);
    expect(find.text('Approximate Area · Using Default'), findsOneWidget);
    await tester.tap(find.text('My Location Privacy'));
    await tester.pumpAndSettle();
    expect(find.byType(GroupLocationPrivacySheet), findsOneWidget);
    await _pick(tester, 'Hidden');
    expect(find.text('Hidden · Custom'), findsOneWidget);
    expect(repository.settingsReads, 0);
    expect(repository.groupReads, 0);
    expect(repository.pending.single.groupId, 'family');
  });

  testWidgets('a cold Group Info waits for explicit privacy loading', (
    tester,
  ) async {
    final repository = _PrivacyRepository();
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);

    await tester.pumpWidget(_app(provider, initialRoute: '/group-settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Location Privacy'), 160);
    expect(find.text('Tap to load your privacy setting'), findsOneWidget);
    expect(repository.settingsReads, 0);
    expect(repository.groupReads, 0);

    await tester.tap(find.text('My Location Privacy'));
    await tester.pumpAndSettle();
    expect(find.byType(GroupLocationPrivacySheet), findsOneWidget);
    expect(repository.settingsReads, 1);
    expect(repository.groupReads, 1);
  });

  testWidgets(
    'privacy page displays three choices and routing consent separately',
    (tester) async {
      final repository = _PrivacyRepository();
      final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
      addTearDown(provider.dispose);

      await tester.pumpWidget(_app(provider));
      await tester.pumpAndSettle();

      expect(find.text('Default Privacy'), findsOneWidget);
      expect(find.text('Exact Location'), findsOneWidget);
      expect(find.text('Approximate Area'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
      await tester.scrollUntilVisible(find.byType(SwitchListTile), 160);
      expect(find.byType(SwitchListTile), findsOneWidget);
      expect(provider.settings?.visibility, LocationVisibility.approximate);
    },
  );

  testWidgets('both group privacy entry points use the same sheet and state', (
    tester,
  ) async {
    final repository = _PrivacyRepository();
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);
    final navigator = GlobalKey<NavigatorState>();

    await tester.pumpWidget(_app(provider, navigator: navigator));
    await tester.pumpAndSettle();
    final group = find.text('Family');
    await tester.scrollUntilVisible(group, 180);
    expect(find.text('Approximate Area · Using Default'), findsOneWidget);
    await tester.tap(group);
    await tester.pumpAndSettle();
    expect(find.byType(GroupLocationPrivacySheet), findsOneWidget);
    expect(find.text('Currently Approximate Area'), findsOneWidget);
    await _pick(tester, 'Hidden');
    expect(find.text('Hidden · Custom'), findsOneWidget);

    navigator.currentState!.pushNamed('/group-settings');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Location Privacy'), 160);
    expect(find.text('Hidden · Custom'), findsOneWidget);
    await tester.tap(find.text('My Location Privacy'));
    await tester.pumpAndSettle();
    expect(find.byType(GroupLocationPrivacySheet), findsOneWidget);
    await _pick(tester, 'Use Default Privacy');
    expect(find.text('Approximate Area · Using Default'), findsOneWidget);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Approximate Area · Using Default'), findsOneWidget);
    expect(repository.groupReads, 1);
  });

  testWidgets('render dark privacy screens with an active group member', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1060);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _PrivacyRepository()
      ..groupOverride = LocationVisibility.exact;
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);
    final navigator = GlobalKey<NavigatorState>();
    final captureKey = GlobalKey();
    await loadLocationCaptureFonts(tester);
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: _app(
          provider,
          dark: true,
          navigator: navigator,
          fontFamily: locationCaptureFontFamily,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approximate Area'), findsOneWidget);
    await captureLocationScreen(
      tester,
      captureKey,
      'location-privacy-dark.png',
    );

    await tester.scrollUntilVisible(find.text('Family'), 160);
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.byType(GroupLocationPrivacySheet), findsOneWidget);
    final activeSheet = find.byType(GroupLocationPrivacySheet);
    await tester.tap(
      find.descendant(of: activeSheet, matching: find.text('Hidden')),
    );
    await tester.pumpAndSettle();
    await captureLocationScreen(
      tester,
      captureKey,
      'group-location-privacy-sheet-dark.png',
    );
    navigator.currentState!.pop();
    await tester.pumpAndSettle();

    navigator.currentState!.pushNamed('/group-settings');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('My Location Privacy'), 140);
    expect(find.text('Exact Location · Custom'), findsOneWidget);
    await captureLocationScreen(
      tester,
      captureKey,
      'group-info-location-privacy-dark.png',
    );
  });

  testWidgets('privacy layout works in narrow dark Arabic with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final provider = LocationPrivacyProvider(
      _PrivacyRepository(),
      _Groups(),
      'owner',
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(_app(provider, arabic: true));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.byType(LocationPrivacyPage))),
      TextDirection.rtl,
    );
    await tester.scrollUntilVisible(find.text('Family'), 180);
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.byType(GroupLocationPrivacySheet), findsOneWidget);
    final sheet = find.byType(GroupLocationPrivacySheet);
    expect(Theme.of(tester.element(sheet)).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });

  test(
    'offline tightening is pending and replay never loosens server state',
    () async {
      final repository = _PrivacyRepository();
      final first = LocationPrivacyProvider(repository, _Groups(), 'owner');
      await first.refreshSettings();
      repository.online = false;
      expect(await first.updateVisibility(LocationVisibility.exact), isFalse);
      expect(repository.pending, isEmpty);
      expect(await first.updateVisibility(LocationVisibility.hidden), isTrue);
      expect(first.settings?.visibility, LocationVisibility.approximate);
      expect(first.displayVisibility, LocationVisibility.hidden);
      expect(first.hasPendingPrivacy, isTrue);
      first.dispose();

      final restored = LocationPrivacyProvider(repository, _Groups(), 'owner');
      addTearDown(restored.dispose);
      await restored.refreshSettings();
      expect(restored.displayVisibility, LocationVisibility.hidden);
      expect(restored.hasPendingPrivacy, isTrue);
      repository.online = true;
      await restored.refreshLoaded();
      await Future<void>.delayed(Duration.zero);
      expect(repository.visibility, LocationVisibility.hidden);
      expect(repository.expectedPrivacy, LocationVisibility.approximate);
      expect(restored.hasPendingPrivacy, isFalse);
      restored.bindAccount('other');
      expect(restored.displayVisibility, isNull);
      expect(restored.groups, isNull);
    },
  );

  test(
    'replay clears a pending draft if the server is already stricter',
    () async {
      final repository = _PrivacyRepository()
        ..visibility = LocationVisibility.exact;
      final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
      addTearDown(provider.dispose);
      await provider.refreshSettings();
      repository.online = false;
      expect(
        await provider.updateVisibility(LocationVisibility.approximate),
        isTrue,
      );
      expect(provider.hasPendingPrivacy, isTrue);

      repository
        ..visibility = LocationVisibility.hidden
        ..online = true;
      await provider.refreshLoaded();
      await Future<void>.delayed(Duration.zero);
      expect(repository.visibility, LocationVisibility.hidden);
      expect(repository.expectedPrivacy, isNull);
      expect(provider.displayVisibility, LocationVisibility.hidden);
      expect(provider.hasPendingPrivacy, isFalse);
    },
  );

  test('global changes preserve an explicit group override', () async {
    final repository = _PrivacyRepository()
      ..groupOverride = LocationVisibility.exact;
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);
    await Future.wait([provider.refreshSettings(), provider.refreshGroups()]);
    expect(await provider.updateVisibility(LocationVisibility.hidden), isTrue);
    expect(
      provider.groupVisibility(provider.groupById('family')!),
      LocationVisibility.exact,
    );
    expect(await provider.updateGroupPrivacy('family', null), isTrue);
    expect(
      provider.groupVisibility(provider.groupById('family')!),
      LocationVisibility.hidden,
    );
  });

  test(
    'a global edit updates inherited group privacy before confirmation',
    () async {
      final repository = _PrivacyRepository();
      final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
      addTearDown(provider.dispose);
      await Future.wait([provider.refreshSettings(), provider.refreshGroups()]);

      final release = Completer<void>();
      repository.writeDelay = release.future;
      final update = provider.updateVisibility(LocationVisibility.hidden);
      final group = provider.groupById('family')!;
      expect(provider.groupVisibility(group), LocationVisibility.hidden);
      expect(provider.groupPrivacyPending(group), isTrue);
      expect(
        repository.cachedSettings?.visibility,
        LocationVisibility.approximate,
      );

      release.complete();
      expect(await update, isTrue);
      expect(repository.cachedSettings?.visibility, LocationVisibility.hidden);
      expect(provider.groupPrivacyPending(group), isFalse);
    },
  );

  test('a group edit rolls back when the backend rejects it', () async {
    final repository = _PrivacyRepository()
      ..groupOverride = LocationVisibility.hidden;
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);
    await Future.wait([provider.refreshSettings(), provider.refreshGroups()]);

    final release = Completer<void>();
    repository
      ..writeDelay = release.future
      ..online = false;
    final update = provider.updateGroupPrivacy('family', null);
    final group = provider.groupById('family')!;
    expect(provider.groupVisibility(group), LocationVisibility.approximate);
    expect(provider.groupPrivacyPending(group), isTrue);

    release.complete();
    expect(await update, isFalse);
    expect(provider.groupVisibility(group), LocationVisibility.hidden);
    expect(repository.cachedGroups?.single.override, LocationVisibility.hidden);
    expect(repository.pending, isEmpty);
  });

  test('membership invalidation evicts an unopened group from disk', () async {
    final repository = _PrivacyRepository()
      ..groupOverride = LocationVisibility.exact;
    final previous = LocationPrivacyProvider(repository, _Groups(), 'owner');
    await previous.refreshGroups();
    previous.dispose();

    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);
    provider.invalidateGroup('family');
    await provider.observeGroupPrivacy();
    expect(provider.groupById('family'), isNull);
    expect(repository.cachedGroups, isEmpty);
    expect(repository.groupReads, 1);
  });

  test('a late cache read cannot restore a previous account', () async {
    final repository = _PrivacyRepository();
    final delayed = Completer<LocationPrivacySettings?>();
    final provider = LocationPrivacyProvider(repository, _Groups(), 'owner');
    addTearDown(provider.dispose);

    repository.delayedSettingsRead = delayed.future;
    final previous = provider.restoreCachedPrivacy();
    provider.bindAccount('other');
    repository.delayedSettingsRead = null;
    await provider.restoreCachedPrivacy();

    delayed.complete(repository._settings());
    await previous;
    expect(provider.displayVisibility, isNull);
    expect(provider.hasPendingPrivacy, isFalse);
    expect(repository.settingsReads, 0);
  });
}

Future<void> _pick(WidgetTester tester, String text) async {
  final sheet = find.byType(GroupLocationPrivacySheet);
  final choice = find.descendant(of: sheet, matching: find.text(text));
  await tester.ensureVisible(choice);
  await tester.tap(choice);
  await tester.pumpAndSettle();
  final apply = find.descendant(of: sheet, matching: find.text('Apply'));
  await tester.ensureVisible(apply);
  await tester.tap(apply);
  await tester.pumpAndSettle();
}

Widget _app(
  LocationPrivacyProvider provider, {
  String initialRoute = '/privacy',
  GlobalKey<NavigatorState>? navigator,
  bool arabic = false,
  bool dark = false,
  String? fontFamily,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider.value(value: provider),
    ChangeNotifierProvider<AuthProvider>(create: (_) => _AuthProvider()),
    ChangeNotifierProvider<GroupsProvider>(create: (_) => _GroupsProvider()),
    ChangeNotifierProvider<OutingsProvider>(create: (_) => _OutingsProvider()),
    ChangeNotifierProvider<AppSyncProvider>(create: (_) => _SyncProvider()),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    navigatorKey: navigator,
    initialRoute: initialRoute,
    locale: Locale(arabic ? 'ar' : 'en'),
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: _theme(dark || arabic, fontFamily),
    builder: (context, child) => arabic
        ? MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.45)),
            child: child!,
          )
        : child!,
    home: const Scaffold(),
    routes: {
      '/privacy': (_) => const LocationPrivacyPage(),
      '/group-settings': (_) => const GroupInfoPage(groupId: 'family'),
    },
  ),
);

ThemeData _theme(bool dark, String? fontFamily) {
  final palette = dark ? AppPalette.dark : AppPalette.light;
  return ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    extensions: [palette],
    fontFamily: fontFamily,
    scaffoldBackgroundColor: palette.background,
    colorSchemeSeed: palette.brand,
    appBarTheme: AppBarTheme(backgroundColor: palette.background),
  );
}

const _family = Group(
  id: 'family',
  name: 'Family',
  outings: 2,
  image: '',
  bio: 'Weekend plans and family outings.',
  members: [
    GroupMember(id: 'other', name: 'Salma', avatar: '', role: GroupRole.owner),
    GroupMember(id: 'owner', name: 'Nour', avatar: ''),
  ],
);

class _AuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  User get user => const User(id: 'owner', name: 'Nour', phone: '');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GroupsProvider extends ChangeNotifier implements GroupsProvider {
  @override
  bool get isLeaving => false;

  @override
  void openGroup(String id) {}

  @override
  void closeGroup(String id) {}

  @override
  Group? findById(String id) => id == _family.id ? _family : null;

  @override
  Future<Group?> ensureGroupLoaded(
    String groupId, {
    bool forceRefresh = false,
    bool allowStale = true,
  }) async => findById(groupId);

  @override
  bool canParticipate(Group group, String? accountId) =>
      accountId != null && group.memberById(accountId) != null;

  @override
  bool canManage(Group group) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OutingsProvider extends ChangeNotifier implements OutingsProvider {
  @override
  Map<String, int> get groupOutingCounts => {'family': 2};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SyncProvider extends ChangeNotifier implements AppSyncProvider {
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

class _Groups extends Fake implements GroupsRepository {}

class _PrivacyRepository extends Fake implements LocationPrivacyRepository {
  bool online = true;
  LocationVisibility visibility = LocationVisibility.approximate;
  LocationVisibility? groupOverride;
  LocationVisibility? expectedPrivacy;
  LocationPrivacySettings? cachedSettings;
  Future<LocationPrivacySettings?>? delayedSettingsRead;
  List<GroupLocationPrivacy>? cachedGroups;
  Future<void>? writeDelay;
  var settingsReads = 0;
  var groupReads = 0;
  List<PendingLocationPrivacyChange> pending = [];

  LocationPrivacySettings _settings() => LocationPrivacySettings(
    visibility: visibility,
    automaticUsageEnabled: false,
    consentAt: null,
    consentPolicyVersion: null,
    requiredPolicyVersion: LocationPrivacySettings.supportedPolicyVersion,
    updatedAt: DateTime.utc(2026),
    setupStatus: LocationSetupStatus.consentRequired,
  );

  @override
  Future<LocationPrivacySettings?> readCachedSettings() async =>
      delayedSettingsRead == null ? cachedSettings : await delayedSettingsRead;

  @override
  Future<void> cacheSettings(LocationPrivacySettings? settings) async {
    cachedSettings = settings;
  }

  @override
  Future<Either<Failure, LocationPrivacySettings>> getSettings() async {
    settingsReads++;
    if (!online) return const Left(NetworkFailure());
    return Right(cachedSettings = _settings());
  }

  @override
  Future<Either<Failure, LocationPrivacySettings>> updateVisibility(
    LocationVisibility next, {
    LocationVisibility? expected,
  }) async {
    await writeDelay;
    if (!online) return const Left(NetworkFailure());
    visibility = next;
    expectedPrivacy = expected;
    return Right(cachedSettings = _settings());
  }

  @override
  Future<List<GroupLocationPrivacy>?> readCachedGroups() async => cachedGroups;

  @override
  Future<void> cacheGroups(List<GroupLocationPrivacy> groups) async {
    cachedGroups = groups;
  }

  @override
  Future<Either<Failure, List<GroupLocationPrivacy>>> getGroupPrivacy() async {
    groupReads++;
    if (!online) return const Left(NetworkFailure());
    return Right([
      GroupLocationPrivacy(
        groupId: 'family',
        name: 'Family',
        imageUrl: '',
        override: groupOverride,
      ),
    ]);
  }

  @override
  Future<Either<Failure, LocationVisibility?>> updateGroupPrivacy(
    String groupId,
    LocationVisibility? visibility, {
    LocationVisibility? expected,
  }) async {
    await writeDelay;
    if (!online) return const Left(NetworkFailure());
    return Right(groupOverride = visibility);
  }

  @override
  Future<List<PendingLocationPrivacyChange>> readPendingPrivacy() async =>
      pending;

  @override
  Future<bool> savePendingPrivacy(
    List<PendingLocationPrivacyChange> changes,
  ) async {
    pending = changes;
    return true;
  }
}
