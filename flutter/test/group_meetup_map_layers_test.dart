import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_discovery.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_results.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_map_state.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_reachability_overlay.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_search_provider.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';

void main() {
  test(
    'only verified visible group points and the current account are mapped',
    () async {
      final map = MeetupMapInteraction(groupMap: true);
      addTearDown(map.dispose);
      final locations = _OwnLocationRepository();
      final request = map.updateOrigins(
        _session(),
        'self',
        locations,
        compact: true,
      );
      expect(locations.calledAccount, 'self');
      expect(map.origins.map((marker) => marker.point), [
        const LatLng(30.025, 31.025),
        const LatLng(30.325, 31.325),
      ]);
      expect(map.originColors.values.toSet(), hasLength(3));

      map.resetSession();
      locations.result.complete(
        const Right(
          EffectiveStartingLocation(
            status: EffectiveLocationStatus.ready,
            consentPolicyVersion: 'test',
            inputVersion: 10,
            point: LatLng(30.3217, 31.3751),
          ),
        ),
      );
      await request;
      expect(map.origins, isEmpty);
    },
  );

  testWidgets('pins stagger in ranked order and retain prior results', (
    tester,
  ) async {
    final pins = MeetupPinEntrance(stagger: true, highlightBest: true);
    addTearDown(pins.dispose);
    final rows = [_recommendation(1), _recommendation(2), _recommendation(3)];

    pins.update(
      rows.take(2).toList(),
      initialDelay: const Duration(milliseconds: 400),
    );
    expect(pins.visible, isEmpty);
    await tester.pump(const Duration(milliseconds: 400));
    expect(pins.visible.map((place) => place.id), ['venue-1']);
    await tester.pump(const Duration(milliseconds: 156));
    expect(pins.visible.map((place) => place.id), ['venue-1', 'venue-2']);
    expect(pins.highlighted.map((place) => place.id), ['venue-1']);

    pins.update(rows);
    expect(pins.visible.map((place) => place.id), [
      'venue-1',
      'venue-2',
      'venue-3',
    ]);
    expect(pins.highlighted.map((place) => place.id), ['venue-1']);
    pins.update(const []);
    expect(pins.visible, isEmpty);
    expect(pins.entranceFrames.value, isEmpty);
    pins.setReducedMotion(true);
    pins.update(rows, initialDelay: const Duration(seconds: 1));
    expect(pins.visible.map((place) => place.id), [
      'venue-1',
      'venue-2',
      'venue-3',
    ]);
    expect(pins.entranceFrames.value, isEmpty);
  });

  test(
    'authorized outline follows activity and reduced motion completes it',
    () async {
      final overlay = MeetupReachabilityOverlay(animateSearch: true);
      addTearDown(overlay.dispose);
      final search = _SearchFixture();
      const origins = <PersonalMapMarker>[
        (
          key: 'visible',
          point: LatLng(30, 31),
          icon: Icons.person,
          isDefault: true,
          catalogPlaceId: null,
        ),
      ];
      void refresh() => overlay.synchronize(
        search,
        origins: origins,
        colors: const {'visible': '#800080'},
      );
      refresh();
      expect(overlay.value?.pulses, hasLength(2));
      expect(
        overlay.value?.pulses.every((pulse) => pulse.color == '#800080'),
        isTrue,
      );
      expect(overlay.value?.roads, isEmpty);
      expect(overlay.value?.regions, isEmpty);

      search.running = false;
      search.currentResults = _result;
      refresh();
      expect(overlay.pinDelay, greaterThan(Duration.zero));
      expect(overlay.value?.sharedFill, 0);
      expect(overlay.value?.pulses, isNotEmpty);
      expect(overlay.value?.regions.single.coordinates, _result.sharedGeometry);

      await Future<void>.delayed(const Duration(milliseconds: 90));
      final partial = overlay.value!.sharedOutline.single;
      expect(partial.first, _ring.first);
      expect(partial, isNot(_ring));
      expect(overlay.value?.sharedFill, 0);

      overlay.setReducedMotion(true);
      expect(overlay.pinDelay, Duration.zero);
      expect(overlay.value?.sharedOutline.single, _ring);
      expect(overlay.value?.sharedFill, 1);
      expect(overlay.value?.pulses, isEmpty);

      search.canUsePlaces = false;
      refresh();
      expect(overlay.value, isNull);
    },
  );

  test(
    'native activity paints only points and clears authorized geometry',
    () async {
      final native = _MapSourceFixture();
      final layers = ReachabilityMapLayer();
      ReachabilityMapFrame? frame = (
        regions: const [],
        roads: const [],
        sharedOutline: const [],
        sharedFill: 0,
        pulses: const [
          (
            latitude: 30.2,
            longitude: 31.1,
            color: '#8040dd',
            radius: 22,
            opacity: .3,
          ),
        ],
      );
      Future<void> render() => layers.render(
        native,
        () => frame,
        below: 'pins',
        dark: false,
        current: () => true,
      );
      await render();
      expect(native.features('yalla-reachability-roads'), isEmpty);
      expect(native.features('yalla-reachability-regions'), isEmpty);
      expect(native.features('yalla-reachability-pulses').single['geometry'], {
        'type': 'Point',
        'coordinates': [31.1, 30.2],
      });

      frame = (
        regions: const [
          (
            coordinates: [
              [_ring],
            ],
            color: '#8040dd',
            shared: true,
          ),
        ],
        roads: const [],
        sharedOutline: const [_ring],
        sharedFill: 1,
        pulses: const [],
      );
      await render();
      expect(native.features('yalla-reachability-regions').single['geometry'], {
        'type': 'MultiPolygon',
        'coordinates': [
          [_ring],
        ],
      });
      expect(native.features('yalla-reachability-pulses'), isEmpty);

      frame = null;
      await render();
      expect(native.features('yalla-reachability-regions'), isEmpty);
      expect(native.features('yalla-reachability-outline'), isEmpty);
    },
  );
}

const _ring = [
  [31.0, 30.0],
  [31.2, 30.0],
  [31.2, 30.2],
  [31.0, 30.0],
];

const _result = MeetupDiscovery(
  id: 'requester-search',
  batchId: 'first',
  latestBatchId: 'first',
  inputVersion: 10,
  status: MeetupSearchStatus.completed,
  resultCount: 0,
  maxResults: 50,
  preferences: MeetupPreferences(),
  sharedGeometry: [
    [_ring],
  ],
);

class _SearchFixture implements MeetupSearchProvider {
  @override
  bool running = true;
  @override
  bool canUsePlaces = true;
  @override
  bool busy = false;
  @override
  Failure? failure;
  @override
  MeetupDiscovery? search;
  @override
  MeetupDiscovery? currentResults;
  @override
  bool get active => true;
  @override
  bool get cancelling => false;
  @override
  MeetupDiscoveryStage get stage => MeetupDiscoveryStage.expandingReachability;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MeetupSession _session() => MeetupSession(
  id: 'group-session',
  status: MeetupSessionStatus.active,
  calculation: MeetupCalculationStatus.insufficientData,
  preferences: const MeetupPreferences(),
  inputVersion: 10,
  expiresAt: DateTime(2099),
  canManage: false,
  readiness: const MeetupReadinessSummary(
    intended: 5,
    usable: 4,
    requiringSetup: 1,
    status: MeetupReadinessStatus.partial,
    participants: [
      MeetupParticipantReadiness(
        name: 'Self',
        isSelf: true,
        ready: true,
        district: null,
      ),
      MeetupParticipantReadiness(
        name: 'Approximate',
        isSelf: false,
        ready: true,
        district: null,
        visibility: MeetupOriginVisibility.approximate,
        visibleOrigin: (
          latitude: 30.011,
          longitude: 31.012,
          accuracyMeters: null,
        ),
      ),
      MeetupParticipantReadiness(
        name: 'Hidden',
        isSelf: false,
        ready: true,
        district: null,
        visibility: MeetupOriginVisibility.hidden,
        visibleOrigin: (
          latitude: 31.333,
          longitude: 30.333,
          accuracyMeters: null,
        ),
      ),
      MeetupParticipantReadiness(
        name: 'Exact',
        isSelf: false,
        ready: true,
        district: null,
        visibility: MeetupOriginVisibility.exact,
        visibleOrigin: (
          latitude: 30.312,
          longitude: 31.312,
          accuracyMeters: null,
        ),
      ),
      MeetupParticipantReadiness(
        name: 'Requires setup',
        isSelf: false,
        ready: false,
        district: null,
        visibility: MeetupOriginVisibility.approximate,
        visibleOrigin: (latitude: 30.8, longitude: 31.2, accuracyMeters: null),
      ),
    ],
  ),
);

MeetupRecommendation _recommendation(int rank) => MeetupRecommendation(
  place: SuggestedPlace(
    id: 'venue-$rank',
    name: 'Venue $rank',
    area: 'Cairo',
    vibe: OutingVibe.food,
    coverImageUrl: '',
    categoryId: 'restaurant',
    latitude: 30,
    longitude: 31 + rank / 1000,
  ),
  rank: rank,
  ratingCount: 0,
  budgetLevel: BudgetLevel.moderate,
  explanationCodes: const [],
  city: const MeetupCityOption('cairo', 'Cairo', 'القاهرة'),
  discoveryBatchId: rank < 3 ? 'first' : 'continuation',
);

class _OwnLocationRepository implements StartingLocationRepository {
  final result = Completer<Either<Failure, EffectiveStartingLocation>>();
  String? calledAccount;

  @override
  Future<Either<Failure, EffectiveStartingLocation>> get(
    String account,
    StartingLocationScope scope,
  ) {
    calledAccount = account;
    return result.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MapSourceFixture implements ml.MapLibreMapController {
  final _sources = <String, List<Map<String, dynamic>>>{};

  List<Map<String, dynamic>> features(String source) =>
      _sources[source] ?? const [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #setGeoJsonSource) {
      final [id, data] = invocation.positionalArguments;
      _sources[id as String] = ((data as Map)['features'] as List)
          .cast<Map<String, dynamic>>();
    }
    return Future<void>.value();
  }
}
