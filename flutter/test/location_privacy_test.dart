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
    initialRoute: '/privacy',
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
  Future<LocationPrivacySettings?> readCachedSettings() async => cachedSettings;

  @override
  Future<void> cacheSettings(LocationPrivacySettings? settings) async {
    cachedSettings = settings;
  }

  @override
  Future<Either<Failure, LocationPrivacySettings>> getSettings() async {
    if (!online) return const Left(NetworkFailure());
    return Right(cachedSettings = _settings());
  }

  @override
  Future<Either<Failure, LocationPrivacySettings>> updateVisibility(
    LocationVisibility next, {
    LocationVisibility? expected,
  }) async {
    if (!online) return const Left(NetworkFailure());
    visibility = next;
    expectedPrivacy = expected;
    return Right(cachedSettings = _settings());
  }

  @override
  Future<List<GroupLocationPrivacy>?> readCachedGroups() async => null;

  @override
  Future<void> cacheGroups(List<GroupLocationPrivacy> groups) async {}

  @override
  Future<Either<Failure, List<GroupLocationPrivacy>>> getGroupPrivacy() async {
    groupReads++;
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
  }) async => Right(groupOverride = visibility);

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
