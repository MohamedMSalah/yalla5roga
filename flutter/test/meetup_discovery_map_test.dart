import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/data/models/meetup_reachability_model.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_discovery.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_results.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_reachability.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/smart_meetup_realtime_event.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_map_state.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_preferences_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_reachability_overlay.dart';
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
    'Find More reveals already-ranked places without another search',
    () async {
      backend.snapshot = _snapshot(25, MeetupSearchStatus.exhausted, 'first');
      search.setActive(true);
      await _flush();
      expect(search.recommendations.value, hasLength(10));
      expect(search.canContinue, isTrue);
      search.more();
      expect(search.recommendations.value, hasLength(20));
      search.more();
      expect(search.recommendations.value, hasLength(25));
      expect(search.canContinue, isFalse);
      expect(backend.commands, isEmpty);
    },
  );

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

  test('50 committed venues page locally and prevent another batch', () async {
    backend.snapshot = _snapshot(50, MeetupSearchStatus.limitReached, 'second');
    search.setActive(true);
    await _flush();
    expect(search.atLimit, isTrue);
    expect(pins.visible, hasLength(10));
    for (var page = 2; page <= 5; page++) {
      expect(search.canContinue, isTrue);
      search.more();
      expect(pins.visible, hasLength(page * 10));
    }
    expect(search.canContinue, isFalse);
    expect(pins.visible, hasLength(50));
    search.more();
    expect(backend.commands, isEmpty);
  });

  test('a status read cannot overwrite a newer matching socket hint', () async {
    backend.snapshot = _snapshot(1, MeetupSearchStatus.running, 'second');
    search.setActive(true);
    await _flush();
    final pending = backend.pendingStatus = Completer();
    await search.recheckInputs();
    await _flush();
    realtime.progress('second', MeetupDiscoveryStage.ranking);
    final observed = <MeetupDiscoveryStage?>[];
    search.addListener(() => observed.add(search.stage));
    backend.snapshot = _snapshot(
      1,
      MeetupSearchStatus.running,
      'second',
      stage: MeetupDiscoveryStage.ranking,
    );
    pending.complete(
      Right(
        _snapshot(
          1,
          MeetupSearchStatus.running,
          'second',
          stage: MeetupDiscoveryStage.candidatesSelected,
        ),
      ),
    );
    await _flush();
    expect(observed, isNotEmpty);
    expect(observed, everyElement(MeetupDiscoveryStage.ranking));
  });

  test(
    'an old batch is cleared when the outer response has current inputs',
    () async {
      search.setActive(true);
      await _flush();
      expect(pins.visible, hasLength(1));
      final previous = backend.session;
      backend.session = MeetupSession(
        id: previous.id,
        status: previous.status,
        calculation: MeetupCalculationStatus.stale,
        preferences: previous.preferences,
        inputVersion: 2,
        expiresAt: previous.expiresAt,
        canManage: previous.canManage,
        readiness: null,
      );
      backend.snapshot = _snapshot(
        1,
        MeetupSearchStatus.superseded,
        'first',
        inputVersion: 2,
        batchInputVersion: 1,
      );
      await search.recheckInputs();
      await _flush();
      expect(search.staleSearch, isTrue);
      expect(search.canUsePlaces, isFalse);
      expect(search.canContinue, isTrue);
      expect(pins.visible, isEmpty);
    },
  );

  test('an empty governorate selection can start the first search', () async {
    backend.searchMissing = true;
    backend.snapshot = _snapshot(10, MeetupSearchStatus.completed, 'first');
    backend.pending = Completer()..complete(Right(backend.snapshot));
    search.setActive(true);
    await _flush();
    expect(backend.commands.single, isA<StartMeetupSearch>());
    expect(pins.visible, hasLength(10));
  });

  test(
    'area filters restart a search without modifying shared preferences',
    () async {
      search.setActive(true);
      await _flush();
      backend.pending = Completer()
        ..complete(Right(_snapshot(10, MeetupSearchStatus.running, 'new')));
      search.changeFilters(null, {'area-1'});
      await _flush();
      final command = backend.commands.single as RestartMeetupSearch;
      expect(command.areaIds, {'area-1'});
      expect(command.preferences, isNull);
    },
  );

  test(
    'GeoJSON keeps WGS84 order, polygon holes and disconnected components',
    () {
      const hole = [
        [31.1, 30.1],
        [31.2, 30.1],
        [31.2, 30.2],
        [31.1, 30.1],
      ];
      final decoded = MeetupReachabilityModel.readGeometry({
        'type': 'MultiPolygon',
        'coordinates': [
          [_polygon.single.single, hole],
          _secondPolygon.single,
        ],
      });
      expect(decoded, hasLength(2));
      expect(decoded!.first, hasLength(2));
      expect(decoded.first.last, hole);
      expect(decoded.last.single.first, [32.0, 31.0]);
      expect(
        MeetupReachabilityModel.readGeometry({
          'type': 'Polygon',
          'coordinates': [
            [
              [181.0, 30.0],
              [31.0, 30.0],
              [31.0, 31.0],
              [181.0, 30.0],
            ],
          ],
        }),
        isNull,
      );
    },
  );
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

const _preferences = MeetupPreferences();

const ReachableGeometry _polygon = [
  [
    [
      [31, 30],
      [31.3, 30],
      [31.3, 30.3],
      [31, 30],
    ],
  ],
];
const ReachableGeometry _secondPolygon = [
  [
    [
      [32, 31],
      [32.3, 31],
      [32.3, 31.3],
      [32, 31],
    ],
  ],
];
MeetupDiscovery _snapshot(
  int count,
  MeetupSearchStatus status,
  String batch, {
  int inputVersion = 1,
  int? batchInputVersion,
  MeetupDiscoveryStage? stage,
}) => MeetupDiscovery(
  id: 'search',
  batchId: batch,
  latestBatchId: batch,
  inputVersion: inputVersion,
  batchInputVersion: batchInputVersion,
  status: status,
  resultCount: count,
  maxResults: 50,
  preferences: _preferences,
  stage:
      stage ??
      (status == MeetupSearchStatus.running
          ? MeetupDiscoveryStage.calculatingSharedRegion
          : null),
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
    ),
  ),
);

class _MapSourceFixture implements ml.MapLibreMapController {
  final sources = <String, Map<String, dynamic>>{};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #setGeoJsonSource) {
      sources[invocation.positionalArguments[0] as String] =
          invocation.positionalArguments[1] as Map<String, dynamic>;
    }
    return Future<void>.value();
  }
}

class _DiscoveryFixture
    implements MeetupDiscoveryRepository, SmartMeetupRepository {
  var session = MeetupSession(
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
  Completer<Either<Failure, MeetupDiscovery>>? pendingStatus;
  String? checkedCalculation;
  int contourRequests = 0;
  bool contourCancelled = false;
  bool requestedNetworks = false;
  bool searchMissing = false;

  @override
  Future<Either<Failure, MeetupSession>> refresh(
    String account,
    String id,
  ) async => Right(session);

  @override
  Future<Either<Failure, MeetupDiscovery>> currentSearch(
    String account,
    String sessionId,
  ) async {
    if (pendingStatus case final pending?) return pending.future;
    return searchMissing
        ? const Left(ServerFailure('Not found', null, 404))
        : Right(snapshot);
  }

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

  void progress(String batchId, MeetupDiscoveryStage stage) => _onChange?.call(
    SmartMeetupRealtimeEvent(
      sessionId: 'meetup',
      change: SmartMeetupChange.discovery,
      inputVersion: 1,
      searchId: 'search',
      batchId: batchId,
      discoveryStage: stage.wireValue,
    ),
  );

  @override
  void dispose() => _onChange = null;
}
