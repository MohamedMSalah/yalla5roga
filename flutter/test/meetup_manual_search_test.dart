import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_discovery.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_reachability.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_results.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/smart_meetup_realtime_event.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/meetup_discovery_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/smart_meetup_realtime.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_search_provider.dart';

void main() {
  late _Backend backend;
  late _Realtime realtime;
  MeetupSearchProvider? provider;

  Future<MeetupSearchProvider> open({bool recoverResultsOnOpen = false}) async {
    final search = provider = MeetupSearchProvider(
      repository: backend,
      sessions: backend,
      realtime: realtime,
      account: 'account',
      initial: backend.session,
      manualStart: true,
      recoverResultsOnOpen: recoverResultsOnOpen,
    );
    search.setActive(true);
    await _flush();
    return search;
  }

  setUp(() {
    backend = _Backend();
    realtime = _Realtime();
  });
  tearDown(() => provider?.dispose());

  test(
    'prepares authorized participants and freezes only an explicit draft',
    () async {
      final search = await open();
      expect(search.inputsVerified, isTrue);
      expect(search.session?.readiness?.usable, 1);
      expect(search.canStart, isTrue);
      expect(backend.commands, isEmpty);

      final categories = {'restaurant'};
      final draft = MeetupPreferences(
        categoryIds: categories,
        minimumRating: 4,
      );
      search.start(draft);
      categories.clear();
      search.start(const MeetupPreferences());

      final command = backend.commands.single as RestartMeetupSearch;
      expect(command.preferences, isNull);
      expect(command.searchPreferences?.categoryIds, {'restaurant'});
      expect(command.searchPreferences?.minimumRating, 4);
    },
  );

  test('requires verified readiness and keeps preparation read only', () async {
    backend.session = _session(usable: 0);
    final search = await open();
    expect(search.canStart, isFalse);
    search.start(const MeetupPreferences());
    expect(backend.commands, isEmpty);

    backend.session = _session(usable: 1);
    await search.recheckInputs();
    expect(search.inputsVerified, isFalse);
    await _flush();
    expect(search.canStart, isTrue);
    expect(backend.commands, isEmpty);
  });

  test(
    'an obsolete readiness response cannot re-verify group inputs',
    () async {
      final search = await open();
      final obsolete = backend.pendingRefresh = Completer();
      await search.recheckInputs();
      await _flush();

      final current = backend.pendingRefresh = Completer();
      await search.recheckInputs();
      obsolete.complete(Right(_session()));
      await _flush();
      expect(search.inputsVerified, isFalse);

      current.complete(Right(_session(usable: 0)));
      await _flush();
      expect(search.inputsVerified, isTrue);
      expect(search.canStart, isFalse);
      expect(backend.commands, isEmpty);
    },
  );

  test(
    'ordinary entry leaves a previous terminal search in the background',
    () async {
      backend.current = _snapshot(MeetupSearchStatus.completed);
      final search = await open();
      expect(search.search, isNull);
      expect(search.canStart, isTrue);
      expect(search.canContinue, isFalse);
      expect(backend.commands, isEmpty);
    },
  );

  test('restoration can recover terminal results without submitting', () async {
    backend.current = _snapshot(MeetupSearchStatus.completed);
    final search = await open(recoverResultsOnOpen: true);
    expect(search.currentResults?.status, MeetupSearchStatus.completed);
    expect(backend.commands, isEmpty);
  });

  test('ordinary entry still recovers an unfinished requester batch', () async {
    backend.current = _snapshot(MeetupSearchStatus.running);
    final search = await open();
    expect(search.running, isTrue);
    expect(search.canStart, isFalse);
    expect(backend.commands, isEmpty);
  });

  test('a member cannot cancel another member’s running batch', () async {
    backend.current = _snapshot(MeetupSearchStatus.running, canManage: false);
    final search = await open();
    expect(search.running, isTrue);
    expect(search.canCancel, isFalse);
    search.cancel();
    search.dispose();
    provider = null;
    expect(backend.commands, isEmpty);
  });

  test(
    'shared results recover and follow committed batches of the same search',
    () async {
      backend.current = _snapshot(
        MeetupSearchStatus.completed,
        canManage: false,
        count: 1,
      );
      final search = await open();
      expect(search.search?.preferences, isNull);
      expect(search.recommendations.value.map((row) => row.place.id), [
        'place-0',
      ]);
      expect(search.canContinue, isTrue);

      backend.exactResults = _snapshot(
        MeetupSearchStatus.completed,
        canManage: false,
        batch: 'next',
        count: 2,
      );
      backend.current = null;
      realtime.onChange(
        const SmartMeetupRealtimeEvent(
          sessionId: 'session',
          change: SmartMeetupChange.discovery,
          inputVersion: 1,
          searchId: 'search',
          batchId: 'next',
          discoveryStage: 'batch_results_ready',
        ),
      );
      await _flush();

      expect(search.search?.latestBatchId, 'next');
      expect(search.recommendations.value.map((row) => row.place.id), [
        'place-0',
        'place-1',
      ]);
      search.more();
      final more = backend.commands.single as MoreMeetupSearch;
      expect((more.searchId, more.after), ('search', 'next'));
      backend.accepted.complete(Right(backend.exactResults!));
      await _flush();
    },
  );

  test(
    'fresh Start clears the old map immediately and reconciles a conflict',
    () async {
      backend.current = _snapshot(
        MeetupSearchStatus.completed,
        count: 1,
        stage: MeetupDiscoveryStage.ranking,
        sharedGeometry: _geometry,
      );
      final search = await open(recoverResultsOnOpen: true);
      expect(search.stage, MeetupDiscoveryStage.ranking);
      expect(search.recommendations.value, hasLength(1));
      expect(search.currentResults?.sharedGeometry, _geometry);

      search.start(const MeetupPreferences());

      expect(search.busy, isTrue);
      expect(search.recommendations.value, isEmpty);
      expect(search.currentResults, isNull);
      expect(search.stage, isNull);
      backend.accepted.complete(
        const Left(ServerFailure('Conflict', null, 409)),
      );
      await _flush();
      expect(search.currentResults?.sharedGeometry, _geometry);
      expect(search.recommendations.value, hasLength(1));
      expect(backend.commands, hasLength(1));
    },
  );

  test(
    'More keeps committed results and waits for the next batch stage',
    () async {
      backend.current = _snapshot(
        MeetupSearchStatus.completed,
        count: 1,
        stage: MeetupDiscoveryStage.ranking,
        sharedGeometry: _geometry,
      );
      final search = await open(recoverResultsOnOpen: true);
      final committed = search.recommendations.value;

      search.more();

      expect(backend.commands.single, isA<MoreMeetupSearch>());
      expect(search.recommendations.value, same(committed));
      expect(search.currentResults?.sharedGeometry, _geometry);
      expect(search.stage, isNull);
      backend.accepted.complete(
        Right(
          _snapshot(
            MeetupSearchStatus.running,
            batch: 'next',
            stage: MeetupDiscoveryStage.started,
          ),
        ),
      );
      await _flush();
      expect(search.recommendations.value, same(committed));
      expect(search.stage, MeetupDiscoveryStage.started);
    },
  );

  for (final (status, count) in [
    (MeetupSearchStatus.exhausted, 25),
    (MeetupSearchStatus.limitReached, 50),
    (MeetupSearchStatus.completed, 50),
  ]) {
    test(
      'recovery exposes all $count ranked places when ${status.name}',
      () async {
        backend.current = _snapshot(status, count: count);
        final search = await open(recoverResultsOnOpen: true);
        expect(search.recommendations.value, hasLength(count));
        expect(search.canContinue, isFalse);
        search.more();
        expect(backend.commands, isEmpty);
      },
    );
  }

  for (final leavePage in [false, true]) {
    test(
      'cancels the accepted batch after ${leavePage ? 'exit' : 'Cancel'} during submission',
      () async {
        final search = await open();
        search.start(const MeetupPreferences());
        expect(search.canCancel, isTrue);
        if (leavePage) {
          search.dispose();
          provider = null;
        } else {
          search.cancel();
          search.cancel();
          expect(search.canCancel, isFalse);
        }
        expect(backend.commands, hasLength(1));

        backend.accepted.complete(Right(_snapshot(MeetupSearchStatus.running)));
        await _flush();
        expect(backend.commands, hasLength(2));
        final cancel = backend.commands.last as CancelMeetupSearch;
        expect((cancel.searchId, cancel.batchId), ('search', 'batch'));
        if (!leavePage) {
          expect(search.search?.status, MeetupSearchStatus.cancelled);
          expect(search.canStart, isTrue);
        }
      },
    );
  }

  test('pending cancellation cannot affect a superseding batch', () async {
    final search = await open();
    search.start(const MeetupPreferences());
    search.cancel();
    backend.accepted.complete(
      Right(_snapshot(MeetupSearchStatus.running, latest: 'other')),
    );
    await _flush();
    expect(backend.commands, hasLength(1));
    expect(search.cancelling, isFalse);
  });

  test(
    'pending cancellation is discarded after the active account changes',
    () async {
      final search = await open();
      search.start(const MeetupPreferences());
      search.cancel();
      search.accountChanged('another-account');
      backend.accepted.complete(Right(_snapshot(MeetupSearchStatus.running)));
      await _flush();

      expect(search.authorized, isFalse);
      expect(search.search, isNull);
      expect(backend.commands, hasLength(1));
    },
  );
}

Future<void> _flush() async {
  for (var turn = 0; turn < 3; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

MeetupSession _session({int usable = 1}) => MeetupSession(
  id: 'session',
  status: MeetupSessionStatus.active,
  calculation: MeetupCalculationStatus.queued,
  preferences: const MeetupPreferences(),
  inputVersion: 1,
  expiresAt: DateTime.now().add(const Duration(minutes: 10)),
  canManage: false,
  readiness: MeetupReadinessSummary(
    intended: 2,
    usable: usable,
    requiringSetup: 2 - usable,
    status: usable == 0
        ? MeetupReadinessStatus.insufficientData
        : MeetupReadinessStatus.partial,
    participants: const [],
  ),
);

MeetupDiscovery _snapshot(
  MeetupSearchStatus status, {
  String batch = 'batch',
  String? latest,
  int count = 0,
  MeetupDiscoveryStage? stage,
  ReachableGeometry? sharedGeometry,
  bool canManage = true,
}) => MeetupDiscovery(
  id: 'search',
  batchId: batch,
  latestBatchId: latest ?? batch,
  inputVersion: 1,
  status: status,
  resultCount: count,
  maxResults: 50,
  stage: stage,
  sharedGeometry: sharedGeometry,
  preferences: canManage ? const MeetupPreferences() : null,
  canManage: canManage,
  recommendations: List.generate(
    count,
    (index) => MeetupRecommendation(
      place: SuggestedPlace(
        id: 'place-$index',
        name: 'Place $index',
        area: '',
        vibe: OutingVibe.food,
        coverImageUrl: '',
        categoryId: 'restaurant',
        latitude: 30,
        longitude: 31 + index / 1000,
      ),
      rank: index + 1,
      ratingCount: 0,
      budgetLevel: BudgetLevel.moderate,
      explanationCodes: const [],
      city: const MeetupCityOption('cairo', 'Cairo', 'القاهرة'),
      discoveryBatchId: batch,
    ),
  ),
);

const ReachableGeometry _geometry = [
  [
    [
      [31, 30],
      [32, 30],
      [31, 31],
      [31, 30],
    ],
  ],
];

class _Backend implements SmartMeetupRepository, MeetupDiscoveryRepository {
  MeetupSession session = _session();
  MeetupDiscovery? current;
  MeetupDiscovery? exactResults;
  final commands = <MeetupSearchCommand>[];
  final accepted = Completer<Either<Failure, MeetupDiscovery>>();
  Completer<Either<Failure, MeetupSession>>? pendingRefresh;

  @override
  Future<Either<Failure, MeetupSession>> refresh(
    String account,
    String id,
  ) async {
    if (pendingRefresh case final pending?) return pending.future;
    return Right(session);
  }

  @override
  Future<Either<Failure, MeetupDiscovery>> currentSearch(
    String account,
    String sessionId,
  ) async => switch (current) {
    final snapshot? => Right(snapshot),
    null => const Left(ServerFailure('Not found', null, 404)),
  };

  @override
  Future<Either<Failure, MeetupDiscovery>> searchResults(
    String account,
    String sessionId,
    String searchId,
  ) async => exactResults == null
      ? currentSearch(account, sessionId)
      : Right(exactResults!);

  @override
  Future<Either<Failure, MeetupDiscovery>> submitSearch(
    String account,
    String sessionId,
    MeetupSearchCommand command,
  ) async {
    commands.add(command);
    if (command is CancelMeetupSearch) {
      current = _snapshot(MeetupSearchStatus.cancelled);
      return Right(current!);
    }
    return accepted.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Realtime
    implements SmartMeetupRealtime, SmartMeetupRealtimeSubscription {
  late void Function(SmartMeetupRealtimeEvent) onChange;

  @override
  SmartMeetupRealtimeSubscription subscribe(
    String account,
    String sessionId, {
    required void Function(SmartMeetupRealtimeEvent) onChange,
    required void Function(int?, bool) onJoined,
  }) {
    this.onChange = onChange;
    return this;
  }

  @override
  void dispose() {}
}
