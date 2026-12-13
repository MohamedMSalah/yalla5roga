import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/widgets/navigation/liquid_glass_bottom_nav_bar.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart'
    show SuggestedPlace;
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_history_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/lists/group_outings_list.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_vote.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/outings_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_discovery.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_results.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/smart_meetup_realtime_event.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/pages/group_smart_meetup_page.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';

void main() {
  testWidgets(
    'member actions share a row and Smart meet opens the current group',
    (tester) async {
      final sync = await _pumpPage(tester);
      final create = find.widgetWithText(FilledButton, 'Create an outing');
      final smartMeet = find.widgetWithText(FilledButton, 'Smart meet');

      expect(tester.getCenter(create).dy, tester.getCenter(smartMeet).dy);
      expect(
        tester
            .widget<LiquidGlassBottomNavBar>(
              find.byType(LiquidGlassBottomNavBar),
            )
            .currentIndex,
        1,
      );
      expect(sync.realtimeGroups, contains('friends'));
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('No active votes yet'), findsOneWidget);

      await tester.tap(smartMeet);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<GroupSmartMeetupPage>(find.byType(GroupSmartMeetupPage))
            .groupId,
        'friends',
      );
      expect(find.text('Start Search'), findsOneWidget);
    },
  );

  testWidgets(
    'opens one ready map, keeps filters local and searches only when asked',
    (tester) async {
      final discovery = _MeetupDiscovery();
      final realtime = _MeetupRealtime();
      const l10n = L10n(Locale('en'));
      await _pumpPage(tester, discovery: discovery, realtime: realtime);
      await tester.tap(find.widgetWithText(FilledButton, 'Smart meet'));
      await tester.pumpAndSettle();

      final canvas = find.byType(YallaMapView);
      final map = tester.state(canvas);
      final nativeMap = tester.state(find.byType(ml.MapLibreMap));
      final locations = tester.widget<YallaMapView>(canvas).personalLocations;
      expect(locations.map((marker) => marker.point), contains(_visiblePoint));
      expect(locations.where((marker) => marker.isDefault), hasLength(1));
      expect(locations, hasLength(2));
      expect(find.text(l10n.smartMeetTitle), findsOneWidget);
      expect(find.text(l10n.smartMeetupParticipantCount(4)), findsOneWidget);
      expect(discovery.commands, isEmpty);

      await tester.tap(find.text(l10n.smartMeetupAnyBudget));
      await tester.pumpAndSettle();
      await tester.tap(
        find.textContaining(l10n.meetupAffordable).hitTestable().first,
      );
      await tester.tap(find.text(l10n.smartMeetupApply));
      await tester.pumpAndSettle();
      expect(discovery.commands, isEmpty);
      expect(tester.state(canvas), same(map));

      await tester.tap(find.text('Start Search'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(discovery.commands, hasLength(1));
      final command = discovery.commands.single as RestartMeetupSearch;
      expect(command.preferences, isNull);
      expect(command.searchPreferences?.budgetLevels, {BudgetLevel.affordable});
      expect(tester.state(canvas), same(map));
      expect(tester.state(find.byType(ml.MapLibreMap)), same(nativeMap));
      expect(tester.widget<YallaMapView>(canvas).personalLocations, locations);
      expect(find.text(l10n.smartMeetupStartSearch), findsNothing);
      expect(find.text(l10n.smartMeetTitle), findsOneWidget);
      realtime.stage(MeetupDiscoveryStage.validatingParticipants);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(l10n.smartMeetupCheckingParticipants), findsOneWidget);
      expect(tester.takeException(), isNull);

      Get.back<void>();
      await tester.pumpAndSettle();
      expect(discovery.commands.last, isA<CancelMeetupSearch>());
    },
  );

  testWidgets('results and continuation keep the same map and previous pins', (
    tester,
  ) async {
    const l10n = L10n(Locale('en'));
    final discovery = _MeetupDiscovery();
    final realtime = _MeetupRealtime();
    await _pumpPage(tester, discovery: discovery, realtime: realtime);
    await tester.tap(find.widgetWithText(FilledButton, 'Smart meet'));
    await tester.pumpAndSettle();

    final canvas = find.byType(YallaMapView);
    final mapState = tester.state(canvas);
    await tester.tap(find.text(l10n.smartMeetupStartSearch));
    await tester.pump();
    discovery.finish([_recommendation(1, 'batch')]);
    realtime.finished('batch');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    var map = tester.widget<YallaMapView>(canvas);
    expect(map.places.map((place) => place.id), ['venue-1']);
    expect(find.text(l10n.smartMeetupPlacesFound(1)), findsOneWidget);
    map.onPlaceTap!(map.places.single);
    await tester.pump();
    expect(find.text(l10n.smartMeetupViewDetails), findsOneWidget);
    expect(find.text(l10n.smartMeetupUseForOuting), findsOneWidget);
    map.onTap!(_visiblePoint);
    await tester.pump();
    expect(find.text(l10n.smartMeetupUseForOuting), findsNothing);

    await tester.tap(find.text(l10n.meetupSearchMoreAction));
    await tester.pump();
    expect(discovery.commands.last, isA<MoreMeetupSearch>());
    expect(tester.widget<YallaMapView>(canvas).places.single.id, 'venue-1');
    discovery.finish([
      _recommendation(1, 'batch'),
      _recommendation(2, 'next-batch'),
    ]);
    realtime.finished('next-batch');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    map = tester.widget<YallaMapView>(canvas);
    expect(map.places.map((place) => place.id), ['venue-1', 'venue-2']);
    expect(tester.state(canvas), same(mapState));
    expect(find.text(l10n.smartMeetupPlacesFound(2)), findsOneWidget);

    await tester.tap(find.text(l10n.meetupSearchMoreAction));
    await tester.pump();
    discovery.finish([
      _recommendation(1, 'batch'),
      _recommendation(2, 'next-batch'),
    ], exhausted: true);
    realtime.finished('last-batch');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(l10n.smartMeetupPlacesFound(2)), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, l10n.meetupSearchMoreAction),
          )
          .onPressed,
      isNull,
    );
    Get.back<void>();
    await tester.pumpAndSettle();
  });

  testWidgets('group map filters scroll in Arabic with large text', (
    tester,
  ) async {
    const l10n = L10n(Locale('ar'));
    final discovery = _MeetupDiscovery();
    await _pumpPage(tester, locale: l10n.locale, discovery: discovery);
    final enter = find.widgetWithText(FilledButton, l10n.groupSmartMeetAction);
    await tester.ensureVisible(enter);
    await tester.pumpAndSettle();
    await tester.tap(enter.hitTestable());
    await tester.pumpAndSettle();

    final canvas = tester.element(find.byType(YallaMapView));
    expect(Directionality.of(canvas), TextDirection.rtl);
    expect(tester.takeException(), isNull, reason: 'opening the group map');
    final rating = find.text(l10n.smartMeetupAnyRating);
    await tester.ensureVisible(rating);
    await tester.pumpAndSettle();
    expect(
      tester.takeException(),
      isNull,
      reason: 'scrolling the group filters',
    );
    await tester.tap(rating.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text(l10n.smartMeetupResetFilters), findsOneWidget);
    expect(discovery.commands, isEmpty);
    expect(tester.takeException(), isNull, reason: 'opening the rating sheet');
    Get.back<void>();
    await tester.pumpAndSettle();
    Get.back<void>();
    await tester.pumpAndSettle();
  });

  testWidgets('opens both filtered lists even when the previews are empty', (
    tester,
  ) async {
    await _pumpPage(tester);
    final links = find.widgetWithText(TextButton, 'See all');
    expect(links, findsNWidgets(2));
    await tester.tap(links.first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<GroupHistoryPage>(find.byType(GroupHistoryPage)).section,
      GroupOutingsSection.activeVotes,
    );

    Get.back<void>();
    await tester.pumpAndSettle();
    await tester.ensureVisible(links.last);
    await tester.tap(links.last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<GroupHistoryPage>(find.byType(GroupHistoryPage)).section,
      GroupOutingsSection.upcoming,
    );
  });

  testWidgets(
    'keeps the preview scoped in Arabic at large text scale offline',
    (tester) async {
      final now = DateTime(2026, 11, 20);
      Outing outing(
        String id,
        DateTime date,
        OutingStatus status, {
        String group = 'friends',
      }) => Outing(
        id: id,
        image: '',
        title: id,
        meta: '',
        date: '',
        groupId: group,
        scheduledAt: date,
        status: status,
      );
      await _pumpPage(
        tester,
        now: now,
        locale: const Locale('ar'),
        offline: true,
        outings: [
          outing(
            'Later outing',
            DateTime(2026, 11, 27),
            OutingStatus.confirmed,
          ),
          outing('Next outing', DateTime(2026, 11, 22), OutingStatus.confirmed),
          outing(
            'Cancelled outing',
            DateTime(2026, 11, 21),
            OutingStatus.cancelled,
          ),
          outing(
            'Other group',
            DateTime(2026, 11, 21),
            OutingStatus.confirmed,
            group: 'other',
          ),
          outing('Past outing', DateTime(2026, 11, 19), OutingStatus.confirmed),
        ],
      );

      expect(find.text('Next outing'), findsOneWidget);
      expect(find.text('Later outing'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Next outing')).dy,
        lessThan(tester.getTopLeft(find.text('Later outing')).dy),
      );
      expect(find.text('Cancelled outing'), findsNothing);
      expect(find.text('Other group'), findsNothing);
      expect(find.text('Past outing'), findsNothing);
      final arabic = L10n(const Locale('ar'));
      final create = find.widgetWithText(FilledButton, arabic.createOuting);
      final meet = find.widgetWithText(
        FilledButton,
        arabic.groupSmartMeetAction,
      );
      expect(tester.getCenter(create).dy, tester.getCenter(meet).dy);
      expect(
        tester.getCenter(create).dx,
        greaterThan(tester.getCenter(meet).dx),
      );
      expect(find.text(arabic.offlineStatus), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keeps actions hidden for users outside the accepted roster', (
    tester,
  ) async {
    await _pumpPage(tester, accepted: false);
    expect(find.text('Create an outing'), findsNothing);
    expect(find.text('Smart meet'), findsNothing);
    expect(find.text('Active votes'), findsNothing);
  });

  testWidgets('updates the active vote preview when outing data changes', (
    tester,
  ) async {
    await _pumpPage(tester);
    final context = tester.element(find.byType(GroupDetailsPage));
    final provider = context.read<OutingsProvider>();
    final repository = provider.repository as _OutingsRepository;
    expect(find.text('No active votes yet'), findsOneWidget);

    repository.outings = [
      Outing(
        id: 'dinner',
        groupId: 'friends',
        title: 'Choose a dinner spot',
        date: '',
        meta: '',
        image: '',
        status: OutingStatus.voting,
        scheduledAt: provider.currentTime().add(const Duration(days: 1)),
      ),
    ];
    repository.votes = {
      'dinner': PlaceVote(
        outingId: 'dinner',
        options: const [
          VoteOption('first', 'First venue', 1, 100),
          VoteOption('second', 'Second venue', 0, 0),
        ],
        endsAt: provider.currentTime().add(const Duration(hours: 1)),
        votedCount: 1,
        eligibleVoterCount: 2,
        hasParticipationCounts: true,
      ),
    };
    await provider.load(forceRefresh: true);
    await tester.pumpAndSettle();

    final l10n = L10n(const Locale('en'));
    expect(find.text('No active votes yet'), findsNothing);
    expect(find.text('Choose a dinner spot'), findsOneWidget);
    expect(find.text(l10n.votedCount(1, 2)), findsOneWidget);
    expect(find.textContaining(l10n.groupOutingCount(1)), findsOneWidget);
  });
}

Future<_Sync> _pumpPage(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  bool offline = false,
  bool accepted = true,
  List<Outing> outings = const [],
  DateTime? now,
  _MeetupDiscovery? discovery,
  _MeetupRealtime? realtime,
}) async {
  await tester.binding.setSurfaceSize(
    locale.languageCode == 'ar' ? const Size(320, 780) : const Size(390, 844),
  );
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(Get.reset);
  final originalMapPlatform = ml.MapLibrePlatform.createInstance;
  ml.MapLibrePlatform.createInstance = _MapSurface.new;
  addTearDown(() => ml.MapLibrePlatform.createInstance = originalMapPlatform);

  final shell = ShellProvider();
  final groups = GroupsProvider(
    shell: shell,
    repository: _GroupsRepository(
      Group(
        id: 'friends',
        name: locale.languageCode == 'ar'
            ? 'مجموعة الأصدقاء وأصحاب الرحلات الطويلة في القاهرة'
            : 'Friends',
        outings: 0,
        image: '',
        cuserRole: GroupRole.owner,
        members: [
          GroupMember(
            id: accepted ? 'me' : 'different-user',
            name: 'Nour',
            avatar: '',
            role: GroupRole.owner,
          ),
        ],
      ),
    ),
  );
  final activity = OutingsProvider(
    repository: _OutingsRepository(outings),
    now: () => now ?? DateTime(2026, 11, 20),
  );
  final sync = _Sync(offline ? SyncStatus.offline : SyncStatus.idle);
  final auth = _Auth();
  for (final provider in [auth, groups, sync, shell]) {
    addTearDown(provider.dispose);
  }
  await activity.load();

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<GroupsProvider>.value(value: groups),
        ChangeNotifierProvider<OutingsProvider>(create: (_) => activity),
        ChangeNotifierProvider<AppSyncProvider>.value(value: sync),
        ChangeNotifierProvider<ShellProvider>.value(value: shell),
        Provider<SmartMeetupRepository>.value(value: _MeetupRepository()),
        Provider<MeetupDiscoveryRepository>.value(
          value: discovery ?? _MeetupDiscovery(),
        ),
        Provider<SmartMeetupRealtime>.value(
          value: realtime ?? _MeetupRealtime(),
        ),
        Provider<StartingLocationRepository>.value(value: _StartingLocation()),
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
        theme: locale.languageCode == 'ar'
            ? ThemeData.light()
            : ThemeData.dark(),
        builder: (context, child) {
          Responsive.init(context);
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                locale.languageCode == 'ar' ? 2 : 1,
              ),
            ),
            child: child!,
          );
        },
        home: const GroupDetailsPage(groupId: 'friends'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sync;
}

class _GroupsRepository implements GroupsRepository {
  _GroupsRepository(this.group);
  final Group group;

  @override
  Future<Either<Failure, Group>> getGroup(
    String groupId, {
    bool forceRefresh = false,
    bool allowStale = true,
  }) async => Right(group);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OutingsRepository implements OutingsRepository {
  _OutingsRepository(this.outings);
  List<Outing> outings;
  Map<String, PlaceVote> votes = const {};

  @override
  List<GroupMember> membersForOuting(Outing outing) => const [];

  @override
  Future<Either<Failure, OutingSnapshot>> load({
    bool forceRefresh = false,
  }) async => Right(
    OutingSnapshot(
      outings: outings,
      suggestions: const [],
      votesByOuting: votes,
      attendanceByOuting: const {},
      hasCompleteOutingsList: true,
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MeetupRepository implements SmartMeetupRepository {
  final _session = MeetupSession(
    id: 'meetup',
    status: MeetupSessionStatus.active,
    calculation: MeetupCalculationStatus.insufficientData,
    preferences: const MeetupPreferences(),
    inputVersion: 1,
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
    canManage: true,
    readiness: const MeetupReadinessSummary(
      intended: 4,
      usable: 3,
      requiringSetup: 1,
      status: MeetupReadinessStatus.partial,
      participants: [
        MeetupParticipantReadiness(
          name: 'Nour',
          isSelf: true,
          ready: true,
          district: null,
        ),
        MeetupParticipantReadiness(
          name: 'Visible peer',
          isSelf: false,
          ready: true,
          district: null,
          visibility: MeetupOriginVisibility.approximate,
          visibleOrigin: (
            latitude: 30.025,
            longitude: 31.225,
            accuracyMeters: 4000,
          ),
        ),
        MeetupParticipantReadiness(
          name: 'Hidden peer',
          isSelf: false,
          ready: true,
          district: null,
          visibility: MeetupOriginVisibility.hidden,
        ),
        MeetupParticipantReadiness(
          name: 'Needs setup',
          isSelf: false,
          ready: false,
          district: null,
          visibility: MeetupOriginVisibility.approximate,
          visibleOrigin: (
            latitude: 30.075,
            longitude: 31.275,
            accuracyMeters: 4000,
          ),
        ),
      ],
    ),
  );

  @override
  Future<Either<Failure, MeetupSession>> open(
    String account,
    String groupId,
  ) async => Right(_session);

  @override
  Future<Either<Failure, MeetupSession>> refresh(
    String account,
    String id,
  ) async => Right(_session);

  @override
  Future<Either<Failure, MeetupFilterOptions>> filterOptions(
    String account,
  ) async => const Right(MeetupFilterOptions(categories: []));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _visiblePoint = LatLng(30.025, 31.225);

MeetupRecommendation _recommendation(int rank, String batch) =>
    MeetupRecommendation(
      place: SuggestedPlace(
        id: 'venue-$rank',
        name: 'Venue $rank',
        area: 'Cairo',
        vibe: OutingVibe.food,
        coverImageUrl: '',
        latitude: 30.04 + rank * .002,
        longitude: 31.22,
      ),
      rank: rank,
      ratingCount: 8,
      averageRating: 4,
      budgetLevel: BudgetLevel.moderate,
      explanationCodes: const [],
      discoveryBatchId: batch,
    );

class _StartingLocation extends Fake implements StartingLocationRepository {
  @override
  Future<Either<Failure, EffectiveStartingLocation>> get(
    String account,
    StartingLocationScope scope,
  ) async => const Right(
    EffectiveStartingLocation(
      status: EffectiveLocationStatus.ready,
      consentPolicyVersion: 'fixture',
      inputVersion: 1,
      point: LatLng(30.05, 31.25),
    ),
  );
}

class _MeetupDiscovery extends Fake implements MeetupDiscoveryRepository {
  final commands = <MeetupSearchCommand>[];
  MeetupDiscovery? _current;

  void finish(
    List<MeetupRecommendation> recommendations, {
    bool exhausted = false,
  }) {
    final current = _current!;
    _current = MeetupDiscovery(
      id: current.id,
      batchId: current.batchId,
      latestBatchId: current.latestBatchId,
      inputVersion: current.inputVersion,
      status: exhausted
          ? MeetupSearchStatus.exhausted
          : MeetupSearchStatus.completed,
      resultCount: recommendations.length,
      maxResults: MeetupDiscovery.resultLimit,
      preferences: current.preferences,
      recommendations: recommendations,
      failureCode: exhausted ? 'CATALOG_EMPTY' : null,
    );
  }

  @override
  Future<Either<Failure, MeetupDiscovery>> currentSearch(
    String account,
    String sessionId,
  ) async {
    final current = _current;
    return current != null
        ? Right(current)
        : const Left(ServerFailure('No current search', 'not_found', 404));
  }

  @override
  Future<Either<Failure, MeetupDiscovery>> searchResults(
    String account,
    String sessionId,
    String searchId,
  ) => currentSearch(account, sessionId);

  @override
  Future<Either<Failure, MeetupDiscovery>> submitSearch(
    String account,
    String sessionId,
    MeetupSearchCommand command,
  ) async {
    commands.add(command);
    final previous = _current;
    final batch = command is MoreMeetupSearch
        ? (previous?.batchId == 'batch' ? 'next-batch' : 'last-batch')
        : 'batch';
    final search = MeetupDiscovery(
      id: 'search',
      batchId: batch,
      latestBatchId: batch,
      inputVersion: 1,
      status: command is CancelMeetupSearch
          ? MeetupSearchStatus.cancelled
          : MeetupSearchStatus.running,
      resultCount: previous?.resultCount ?? 0,
      maxResults: MeetupDiscovery.resultLimit,
      preferences: command is RestartMeetupSearch
          ? command.searchPreferences ?? const MeetupPreferences()
          : const MeetupPreferences(),
      stage: MeetupDiscoveryStage.started,
      recommendations: previous?.recommendations ?? const [],
    );
    _current = search;
    return Right(search);
  }
}

class _MeetupRealtime
    implements SmartMeetupRealtime, SmartMeetupRealtimeSubscription {
  void Function(SmartMeetupRealtimeEvent)? _onChange;

  void stage(MeetupDiscoveryStage stage) {
    _onChange?.call(
      SmartMeetupRealtimeEvent(
        sessionId: 'meetup',
        change: SmartMeetupChange.discovery,
        inputVersion: 1,
        searchId: 'search',
        batchId: 'batch',
        discoveryStage: stage.wireValue,
      ),
    );
  }

  void finished(String batch) {
    _onChange?.call(
      SmartMeetupRealtimeEvent(
        sessionId: 'meetup',
        change: SmartMeetupChange.discovery,
        inputVersion: 1,
        searchId: 'search',
        batchId: batch,
      ),
    );
  }

  @override
  SmartMeetupRealtimeSubscription subscribe(
    String account,
    String sessionId, {
    required void Function(SmartMeetupRealtimeEvent) onChange,
    required void Function(int? version, bool reconnect) onJoined,
  }) {
    _onChange = onChange;
    return this;
  }

  @override
  void dispose() => _onChange = null;
}

class _MapSurface extends ml.MapLibrePlatform {
  @override
  Widget buildView(
    Map<String, dynamic> params,
    ml.OnPlatformViewCreatedCallback onCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestures,
  ) => const SizedBox.expand();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends ChangeNotifier implements AuthProvider {
  @override
  User? get user => const User(id: 'me', name: 'Nour', phone: '');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Network implements NetworkInfoImpl {
  @override
  Future<bool> get isConnected async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements AppSyncProvider {
  _Sync(this.status);
  @override
  final SyncStatus status;
  @override
  final NetworkInfoImpl network = _Network();
  final realtimeGroups = <String?>[];

  @override
  void retainRealtime(
    Object owner, {
    String? groupId,
    String? outingId,
    bool revalidate = true,
  }) => realtimeGroups.add(groupId);

  @override
  void releaseRealtime(Object owner) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
