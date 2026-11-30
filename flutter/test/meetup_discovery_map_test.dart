import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_discovery.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_results.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_road_network.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/smart_meetup_realtime_event.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_map_route_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_map_state.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_preferences_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_road_exploration.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_search_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_map_controls.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_map_place_card.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';

void main() {
  late _DiscoveryFixture backend;
  late _RealtimeFixture realtime;
  late MeetupSearchProvider search;
  late MeetupMapSelection selection;
  late MeetupPinEntrance pins;

  setUp(() {
    backend = _DiscoveryFixture();
    realtime = _RealtimeFixture();
    search = MeetupSearchProvider(
      repository: backend,
      sessions: backend,
      realtime: realtime,
      account: 'account',
      initial: backend.session,
    );
    selection = MeetupMapSelection();
    pins = MeetupPinEntrance()..setReducedMotion(true);
    search.recommendations.addListener(() {
      final rows = search.recommendations.value;
      selection.reconcile(rows);
      pins.update(rows);
    });
  });

  tearDown(() {
    search.dispose();
    selection.dispose();
    pins.dispose();
  });

  test(
    'a pending batch preserves existing pins, selection, and exact handoff',
    () async {
      search.setActive(true);
      await _flush();
      expect(pins.visible.map((place) => place.id), ['venue-0']);
      selection.select(search.recommendations.value.single);
      final firstPick = selection.value;
      backend.pending = Completer();
      search.more();
      search.more();
      expect(backend.commands, hasLength(1));
      expect(selection.value, firstPick);
      expect(pins.visible.map((place) => place.id), ['venue-0']);
      expect(search.canUsePlaces, isTrue);

      backend.pending!.complete(
        Right(_snapshot(1, MeetupSearchStatus.running, 'second')),
      );
      await _flush();
      expect(search.running, isTrue);
      expect(search.canContinue, isFalse);
      expect(await search.validate('first', {'venue-0'}), isNotNull);
      expect(backend.checkedCalculation, 'first');
      expect(pins.visible.map((place) => place.id), ['venue-0']);

      backend.snapshot = _snapshot(2, MeetupSearchStatus.completed, 'second');
      realtime.complete('second');
      await _flush();
      expect(pins.visible.map((place) => place.id), ['venue-0', 'venue-1']);
      expect(selection.value, firstPick);
    },
  );

  test(
    'cancellation targets the active batch and retains committed places',
    () async {
      backend.snapshot = _snapshot(1, MeetupSearchStatus.running, 'second');
      search.setActive(true);
      await _flush();
      selection.select(search.recommendations.value.single);
      search.cancel();
      await _flush();
      final command = backend.commands.single as CancelMeetupSearch;
      expect((command.searchId, command.batchId), ('search', 'second'));
      expect(search.search?.status, MeetupSearchStatus.cancelled);
      expect(selection.value?.placeId, 'venue-0');
      expect(pins.visible.map((place) => place.id), ['venue-0']);
    },
  );

  test('50 committed venues prevents another batch', () async {
    backend.snapshot = _snapshot(50, MeetupSearchStatus.limitReached, 'second');
    search.setActive(true);
    await _flush();
    expect(search.atLimit, isTrue);
    expect(search.canContinue, isFalse);
    expect(pins.visible, hasLength(50));
    search.more();
    expect(backend.commands, isEmpty);
  });

  testWidgets(
    'replay advances two colors, highlights shared roads and fades while pins arrive',
    (tester) async {
      final replay = MeetupRoadExploration();
      backend.roadResponse = Completer();
      void sync() => replay.synchronize(search);
      search.addListener(sync);
      addTearDown(() {
        search.removeListener(sync);
        replay.dispose();
      });
      pins.setReducedMotion(false);
      replay.setReducedMotion(true, search);
      backend.snapshot = _snapshot(1, MeetupSearchStatus.running, 'second');
      search.setActive(true);
      await tester.pump(const Duration(milliseconds: 1));
      expect(backend.roadRequests, 0);
      replay.setReducedMotion(false, search);
      await tester.pump();
      expect(backend.roadRequests, 1);
      final first = (id: 0, points: const [LatLng(30, 31), LatLng(30, 31.001)]);
      final other = (id: 1, points: const [LatLng(30.001, 31), LatLng(30, 31)]);
      backend.roadResponse.complete(
        Right([
          (
            slot: 0,
            batches: [
              [first],
            ],
          ),
          (
            slot: 1,
            batches: [
              [other],
              [first],
            ],
          ),
        ]),
      );
      await tester.pump();
      expect(
        replay.value?.lines.map((line) => line.color).toSet(),
        hasLength(2),
      );
      final lead = replay.value?.tips.first.point;
      await tester.pump(const Duration(milliseconds: 110));
      expect(replay.value?.tips.first.point, isNot(lead));
      await tester.pump(const Duration(milliseconds: 110));
      expect(
        replay.value?.lines.where((line) => line.kind == 'shared'),
        hasLength(1),
      );
      selection.select(search.recommendations.value.single);
      backend.snapshot = _snapshot(5, MeetupSearchStatus.completed, 'second');
      realtime.complete('second');
      await tester.pump(const Duration(milliseconds: 1));
      expect(pins.visible.map((place) => place.id), contains('venue-0'));
      expect(pins.visible.length, inInclusiveRange(2, 4));
      expect(selection.value?.placeId, 'venue-0');
      await tester.pump(const Duration(milliseconds: 500));
      expect(pins.visible, hasLength(5));
      expect(replay.value, isNull);
      await tester.pump(const Duration(seconds: 4));
      search.accountChanged(null);
    },
  );

  test(
    'cancelling a search aborts its road request and ignores late geometry',
    () async {
      final replay = MeetupRoadExploration();
      void sync() => replay.synchronize(search);
      search.addListener(sync);
      addTearDown(() {
        search.removeListener(sync);
        replay.dispose();
      });
      backend.snapshot = _snapshot(1, MeetupSearchStatus.running, 'second');
      search.setActive(true);
      await _flush();
      expect(backend.roadRequests, 1);
      search.cancel();
      await _flush();
      expect(backend.roadCancelled, isTrue);
      backend.roadResponse.complete(
        const Right([
          (
            slot: 0,
            batches: [
              [
                (id: 0, points: [LatLng(30, 31), LatLng(30, 31.001)]),
              ],
            ],
          ),
        ]),
      );
      await _flush();
      expect(replay.value, isNull);
      expect(pins.visible, hasLength(1));
    },
  );

  test(
    'account changes clear selected and visible places during a request',
    () async {
      search.setActive(true);
      await _flush();
      selection.select(search.recommendations.value.single);
      backend.pending = Completer();
      search.more();
      search.accountChanged('different-account');
      backend.pending!.complete(
        Right(_snapshot(2, MeetupSearchStatus.completed, 'second')),
      );
      await _flush();
      expect(selection.value, isNull);
      expect(search.recommendations.value, isEmpty);
      expect(pins.visible, isEmpty);
      expect(search.canUsePlaces, isFalse);
    },
  );

  for (final (language, dark) in [('en', false), ('ar', true)]) {
    testWidgets('map city and travel details render in $language', (
      tester,
    ) async {
      final runtimeFonts = GoogleFonts.config.allowRuntimeFetching;
      GoogleFonts.config.allowRuntimeFetching = false;
      addTearDown(() => GoogleFonts.config.allowRuntimeFetching = runtimeFonts);
      await tester.binding.setSurfaceSize(const Size(340, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final options = MeetupPreferencesProvider(backend, 'account')
        ..options = const MeetupFilterOptions(
          categories: [
            MeetupCategoryOption('restaurant', 'Restaurant', 'مطعم'),
          ],
          cities: [
            MeetupCityOption('cairo', 'Cairo', 'القاهرة'),
            MeetupCityOption('giza', 'Giza', 'الجيزة'),
          ],
        );
      final route = MeetupMapRouteProvider(
        _RouteFixture(),
        'account',
        'meetup',
      );
      final auth = _AuthFixture();
      addTearDown(options.dispose);
      addTearDown(route.dispose);
      addTearDown(auth.dispose);
      final locale = Locale(language);
      final l10n = L10n(locale);
      final row = backend.snapshot.recommendations.single;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MeetupSearchProvider>.value(value: search),
            ChangeNotifierProvider<MeetupPreferencesProvider>.value(
              value: options,
            ),
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<MeetupMapRouteProvider>.value(value: route),
          ],
          child: MaterialApp(
            theme: dark ? AppTheme.dark(locale) : AppTheme.light(locale),
            locale: locale,
            supportedLocales: L10n.supportedLocales,
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    SmartMeetupMapHeader(
                      groupId: null,
                      onFilters: () {},
                      onList: () {},
                    ),
                    SmartMeetupMapPlaceCard(
                      row: row,
                      account: 'account',
                      onDismiss: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(Chip, row.city!.label(language)),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(Chip, options.cities.last.label(language)),
        findsNothing,
      );
      expect(
        find.text(l10n.meetupEstimatedTime(l10n.routePreviewMinutes(13))),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.meetupEstimatedRoadDistance(l10n.routePreviewMeters(6200)),
        ),
        findsOneWidget,
      );
      expect(find.text(l10n.meetupTravelVisibility), findsNothing);
      await tester.tap(find.text(l10n.meetupParticipantTravel));
      await tester.pumpAndSettle();
      expect(find.text(l10n.meetupTravelVisibility), findsOneWidget);
      expect(find.text(l10n.transportationCar), findsOneWidget);
      expect(
        find.text(l10n.meetupEstimatedTime(l10n.routePreviewMinutes(99))),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

class _AuthFixture extends ChangeNotifier implements AuthProvider {
  @override
  User? get user => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RouteFixture implements RoutePreviewRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _flush() async {
  // The route provider coalesces a REST read onto the next event-loop turn.
  for (var turn = 0; turn < 3; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const _preferences = MeetupPreferences(cityIds: {'cairo'});

MeetupDiscovery _snapshot(int count, MeetupSearchStatus status, String batch) =>
    MeetupDiscovery(
      id: 'search',
      batchId: batch,
      latestBatchId: batch,
      inputVersion: 1,
      status: status,
      resultCount: count,
      maxResults: 50,
      preferences: _preferences,
      recommendations: List.generate(
        count,
        (index) => MeetupRecommendation(
          place: SuggestedPlace(
            id: 'venue-$index',
            name: 'Venue $index',
            area: '',
            vibe: OutingVibe.food,
            coverImageUrl: '',
            categoryId: 'restaurant',
            latitude: 30,
            longitude: 31 + index / 1000,
          ),
          rank: index % 10 + 1,
          ratingCount: 0,
          budgetLevel: BudgetLevel.moderate,
          explanationCodes: const [],
          city: const MeetupCityOption('cairo', 'Cairo', 'القاهرة'),
          discoveryBatchId: index == 0 ? 'first' : batch,
          travelEstimates: const [
            (
              participantId: 'account',
              mode: TransportationMode.car,
              seconds: 780,
              meters: 6200,
            ),
            (
              participantId: 'other',
              mode: TransportationMode.walking,
              seconds: 5940,
              meters: 99999,
            ),
          ],
        ),
      ),
    );

class _DiscoveryFixture
    implements MeetupDiscoveryRepository, SmartMeetupRepository {
  final session = MeetupSession(
    id: 'meetup',
    status: MeetupSessionStatus.active,
    calculation: MeetupCalculationStatus.ready,
    preferences: _preferences,
    inputVersion: 1,
    expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    canManage: true,
    readiness: null,
  );
  final commands = <MeetupSearchCommand>[];
  MeetupDiscovery snapshot = _snapshot(
    1,
    MeetupSearchStatus.completed,
    'first',
  );
  Completer<Either<Failure, MeetupDiscovery>>? pending;
  String? checkedCalculation;
  var roadResponse = Completer<Either<Failure, List<MeetupRoadNetwork>>>();
  int roadRequests = 0;
  bool roadCancelled = false;

  @override
  Future<Either<Failure, List<MeetupRoadNetwork>>> roadExpansion(
    String account,
    String sessionId,
    String searchId,
    String batchId, {
    required Future<void> cancelled,
  }) {
    roadRequests++;
    cancelled.then((_) => roadCancelled = true);
    return roadResponse.future;
  }

  @override
  Future<Either<Failure, MeetupSession>> refresh(
    String account,
    String id,
  ) async => Right(session);

  @override
  Future<Either<Failure, MeetupDiscovery>> currentSearch(
    String account,
    String sessionId,
  ) async => Right(snapshot);

  @override
  Future<Either<Failure, MeetupDiscovery>> searchResults(
    String account,
    String sessionId,
    String searchId,
  ) async => Right(snapshot);

  @override
  Future<Either<Failure, MeetupDiscovery>> submitSearch(
    String account,
    String sessionId,
    MeetupSearchCommand command,
  ) async {
    commands.add(command);
    if (command is CancelMeetupSearch) {
      snapshot = _snapshot(1, MeetupSearchStatus.cancelled, command.batchId);
      return Right(snapshot);
    }
    return pending!.future;
  }

  @override
  Future<Either<Failure, MeetupResults>> results(
    String account,
    String id, {
    String? calculationId,
  }) async {
    checkedCalculation = calculationId;
    return Right(
      MeetupResults(
        status: MeetupCalculationStatus.ready,
        inputVersion: 1,
        intendedParticipantCount: 1,
        includedParticipantCount: 1,
        unavailableParticipantCount: 0,
        isPartial: false,
        preferences: _preferences,
        calculation: MeetupCalculation(
          id: calculationId!,
          inputVersion: 1,
          optimizationPolicyVersion: '3',
          calculatedAt: DateTime.now(),
          expiresAt: session.expiresAt,
        ),
        recommendations: [snapshot.recommendations.first],
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RealtimeFixture
    implements SmartMeetupRealtime, SmartMeetupRealtimeSubscription {
  void Function(SmartMeetupRealtimeEvent)? _onChange;

  @override
  SmartMeetupRealtimeSubscription subscribe(
    String account,
    String sessionId, {
    required void Function(SmartMeetupRealtimeEvent) onChange,
    required void Function(int?, bool) onJoined,
  }) {
    _onChange = onChange;
    return this;
  }

  void complete(String batchId) => _onChange?.call(
    SmartMeetupRealtimeEvent(
      sessionId: 'meetup',
      change: SmartMeetupChange.discovery,
      inputVersion: 1,
      searchId: 'search',
      batchId: batchId,
    ),
  );

  @override
  void dispose() => _onChange = null;
}
