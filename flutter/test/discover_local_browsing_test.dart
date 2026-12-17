import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/diagnostics/request_diagnostics.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';

const _giza = '30.98,29.90,31.27,30.19';
const _cairo = '31.29,29.94,31.54,30.21';
const _alexandria = '29.79,31.11,30.15,31.36';

SuggestedPlace _place(String id) => SuggestedPlace(
  id: id,
  name: id,
  area: '',
  vibe: OutingVibe.food,
  coverImageUrl: '',
);

class _Catalog extends Fake
    implements DiscoverRepository, DiscoverLocalCatalog {
  @override
  Stream<CatalogInstallationProgress?> get catalogInstallation =>
      const Stream.empty();

  final changes = StreamController<void>.broadcast();
  final calls = <PlaceFilters>[];
  int remotePlaces = 0;
  int versionChecks = 0;
  Completer<RatingPlacePage>? slow;
  Future<void>? obsolete;

  @override
  Stream<void> get catalogChanges => changes.stream;

  @override
  Future<CatalogCoverage> catalogCoverage() async =>
      (complete: true, hasCatalog: true, generation: 'v2', revision: '42');

  @override
  Future<void> checkCatalogVersion({bool force = false}) async =>
      versionChecks++;

  @override
  Future<Either<Failure, List<CatalogDefinition>>> getDefinitions(
    String kind, {
    bool forceRefresh = false,
  }) async => const Right([]);

  @override
  Future<RatingPlacePage> localPlaces(
    PlaceFilters filters, {
    String? owner,
    int offset = 0,
    int limit = 100,
    Future<void>? cancelled,
  }) async {
    calls.add(filters);
    if (filters.search == 'slow') {
      obsolete = cancelled;
      return slow!.future;
    }
    return (
      places: [
        _place(
          filters.search.isNotEmpty ? 'Alexandria museum' : 'Viewport venue',
        ),
      ],
      nextCursor: null,
      rankingAvailable: true,
    );
  }

  @override
  Future<Either<Failure, List<SuggestedPlace>>> queryPlaces(
    PlaceFilters filters, {
    int offset = 0,
    bool forceRefresh = false,
    Future<void>? cancelled,
  }) async {
    remotePlaces++;
    return const Right([]);
  }

  @override
  Future<Either<Failure, RatingPlacePage>> queryRatingPage(
    PlaceFilters filters, {
    String? cursor,
    Future<void>? cancelled,
  }) async {
    remotePlaces++;
    return const Right((places: [], nextCursor: null, rankingAvailable: true));
  }
}

class _PrivateCatalog extends _Catalog implements ViewportCatalog {
  int privateReads = 0;
  String? requestedOwner;
  bool requestedPrivateOnly = false;

  @override
  Stream<List<SuggestedPlace>> viewport(
    PlaceFilters filters, {
    required Future<void> cancelled,
    String? owner,
    bool privateOnly = false,
  }) {
    privateReads++;
    requestedOwner = owner;
    requestedPrivateOnly = privateOnly;
    return Stream.value([_place('private:pin')]);
  }
}

class _PagingCatalog extends _Catalog implements DiscoverViewportCatalog {
  _PagingCatalog()
    : venues = [
        for (var index = 0; index < 1051; index++)
          SuggestedPlace(
            id: 'venue-${index.toString().padLeft(4, '0')}',
            name: 'Museum $index',
            latitude: 30.0,
            longitude: index < 1000 ? 31.06 : (index < 1050 ? 31.30 : 33.0),
            area: 'Giza',
            vibe: OutingVibe.food,
            coverImageUrl: '',
          ),
      ];

  final List<SuggestedPlace> venues;
  final cardCalls = <(String, String?, String?)>[];
  var markerCalls = 0;
  var markerLookups = 0;
  var revision = '42';
  Completer<void>? cardGate;
  bool Function()? cardCancellation;
  bool failNext = false;

  @override
  Future<CatalogCoverage> catalogCoverage() async =>
      (complete: true, hasCatalog: true, generation: 'v2', revision: revision);

  @override
  Future<DiscoverCardPage> browseCards(
    PlaceFilters filters, {
    required bool Function() cancelled,
    DiscoverViewport? viewport,
    DiscoverViewport? excluding,
    DiscoverCardCursor? after,
    int limit = 20,
    bool preferRating = false,
  }) async {
    cardCalls.add((filters.search, viewport?.key, after?.id));
    if (failNext) {
      failNext = false;
      throw StateError('Local read failed');
    }
    final gate = cardGate;
    if (gate != null) {
      cardGate = null;
      cardCancellation = cancelled;
      await gate.future;
    }
    final rows = venues
        .where(
          (place) =>
              (after == null || place.id.compareTo(after.id) > 0) &&
              (viewport?.containsPoint(place.latitude, place.longitude) ??
                  true) &&
              !(excluding?.containsPoint(place.latitude, place.longitude) ??
                  false) &&
              ('${place.name} ${place.id}'.toLowerCase().contains(
                filters.search.toLowerCase(),
              )),
        )
        .take(limit + 1)
        .toList();
    final page = rows.take(limit).toList();
    return (
      places: page,
      rankingAvailable: null,
      next: rows.length <= limit
          ? null
          : (
              relevance: 0,
              rank: 0,
              tie: 0,
              id: page.last.id,
              catalogVersion: revision,
            ),
    );
  }

  @override
  Future<List<SuggestedPlace>> browseMarkers(
    PlaceFilters filters, {
    required bool Function() cancelled,
    required DiscoverViewport viewport,
    required int grid,
    required int limit,
    String? owner,
  }) async {
    markerCalls++;
    final place = venues[850];
    return [
      if (viewport.containsPoint(place.latitude, place.longitude) &&
          '${place.name} ${place.id}'.toLowerCase().contains(
            filters.search.toLowerCase(),
          ))
        place,
    ];
  }

  @override
  Future<SuggestedPlace?> browseCard(String id) async {
    markerLookups++;
    return venues.where((place) => place.id == id).firstOrNull;
  }
}

void main() {
  test('buffering handles wrapped and full-world bounds', () {
    final region = DiscoverViewport.parse('179,10,-179,12')!;
    final buffer = region.buffered(.3);
    expect(
      buffer.contains(DiscoverViewport.parse('179.1,10.1,-178.8,12.1')!),
      isTrue,
    );
    expect(buffer.contains(DiscoverViewport.parse('10,10,11,11')!), isFalse);
    expect(region.centerLongitude.abs(), 180);
    expect(DiscoverViewport.parse('-180,-85,180,85')!.buffered(.3).width, 360);
    expect(DiscoverViewport.parse('0,10,0,20'), isNull);
  });

  testWidgets(
    'complete catalog serves pans, global search and combined filters locally',
    (tester) async {
      final repo = _Catalog();
      final provider = DiscoverMapProvider(repo, location: const MapLocation());
      addTearDown(repo.changes.close);
      addTearDown(provider.dispose);
      RequestDiagnostics.instance.clear();
      await provider.activate();

      for (final viewport in [_giza, _cairo, _alexandria, _giza]) {
        provider.setBounds(viewport, zoom: 12);
        await tester.pump(const Duration(milliseconds: 410));
        expect(provider.markerPlaces, isNotEmpty);
      }
      expect(repo.calls.length, 4);
      provider.setBounds('30.99,29.92,31.26,30.18', zoom: 12);
      await tester.pump(const Duration(milliseconds: 410));
      expect(repo.calls.length, 4);

      provider.search('museum');
      await tester.pump(const Duration(milliseconds: 350));
      expect(repo.calls.last.bounds, isNull);
      expect(provider.places.single.name, 'Alexandria museum');
      provider.setBounds(_alexandria, zoom: 10);
      await tester.pump(const Duration(milliseconds: 410));
      expect(repo.calls.last.search, 'museum');

      await provider.update(
        provider.filters.copyWith(minRating: 4, budgets: {'low'}),
      );
      expect(repo.calls.last.search, 'museum');
      expect(repo.calls.last.minRating, 4);
      expect(repo.calls.last.budgets, {'low'});
      provider.search('');
      await tester.pump(const Duration(milliseconds: 350));
      expect(repo.calls.last.bounds, isNotNull);
      expect(repo.calls.last.minRating, 4);
      expect(repo.calls.last.budgets, {'low'});
      expect(repo.remotePlaces, 0);
      expect(repo.versionChecks, 1);
      expect(
        RequestDiagnostics.instance.discoverMeasurements.where(
          (row) => row.usedLocalCatalog == true,
        ),
        isNotEmpty,
      );
    },
  );

  testWidgets(
    'pages past 1,000, restores old slots and keeps the map source stable',
    (tester) async {
      final repo = _PagingCatalog();
      final provider = DiscoverMapProvider(repo, location: const MapLocation());
      addTearDown(repo.changes.close);
      addTearDown(provider.dispose);
      provider.setBounds(_giza, zoom: 12);
      await tester.pump(const Duration(milliseconds: 410));

      expect(provider.cardCount, 20);
      expect(provider.cardAt(0)?.id, 'venue-0000');
      final pins = provider.markerPlaces;
      expect(pins.single.id, 'venue-0850');
      await provider.toggleMarker(pins.single);
      expect(provider.cardAt(0)?.id, 'venue-0850');
      expect(repo.markerLookups, 1);
      provider.clearSelection();

      while (provider.hasMoreCards) {
        final index = provider.cardCount - 5;
        provider.ensureCards(index);
        provider.ensureCards(index);
        await tester.pump();
      }
      expect(provider.cardCount, 1050);
      expect(provider.cardAt(1049)?.id, 'venue-1049');
      expect(provider.isOutsideViewport(provider.cardAt(1049)!), isTrue);
      expect(provider.cardAt(0), isNull);
      expect(provider.cachedCardCount, lessThanOrEqualTo(100));
      expect(identical(pins, provider.markerPlaces), isTrue);
      expect(repo.markerCalls, 1);
      expect(repo.remotePlaces, 0);
      expect(repo.cardCalls.every((call) => call.$2 != null), isTrue);
      expect(repo.cardCalls.toSet(), hasLength(repo.cardCalls.length));

      provider.ensureCards(0);
      await tester.pump();
      expect(provider.cardAt(0)?.id, 'venue-0000');
      expect(provider.cardAt(19)?.id, 'venue-0019');
      expect(provider.cardCount, 1050);
      provider.selectFromScroll(0);
      expect(provider.selectedPlaceId, 'venue-0000');
      expect(provider.mapController.camera.position, isNull);
    },
  );

  testWidgets('backward scrolling restores its page when prefetch is busy', (
    tester,
  ) async {
    final repo = _PagingCatalog();
    final provider = DiscoverMapProvider(repo, location: const MapLocation());
    addTearDown(repo.changes.close);
    addTearDown(provider.dispose);
    provider.setBounds(_giza, zoom: 12);
    await tester.pump(const Duration(milliseconds: 410));

    while (provider.cardCount < 120) {
      provider.ensureCards(provider.cardCount - 5);
      await tester.pump();
    }
    expect(provider.cardAt(0), isNull);
    final pending = repo.cardGate = Completer<void>();
    provider.ensureCards(115);
    await tester.pump();
    provider.ensureCards(0);
    pending.complete();
    await tester.pump();
    expect(provider.cardCount, 140);
    expect(provider.cardAt(0)?.id, 'venue-0000');
  });

  testWidgets('rapid moves, filter cancellation, retry and revision changes', (
    tester,
  ) async {
    final repo = _PagingCatalog();
    final provider = DiscoverMapProvider(repo, location: const MapLocation());
    addTearDown(repo.changes.close);
    addTearDown(provider.dispose);
    provider.setBounds(_cairo, zoom: 8);
    await tester.pump(const Duration(milliseconds: 200));
    provider.setBounds(_alexandria, zoom: 15);
    await tester.pump(const Duration(milliseconds: 200));
    provider.setBounds(_giza, zoom: 13);
    await tester.pump(const Duration(milliseconds: 410));
    expect(repo.markerCalls, 1);
    expect(provider.cardCount, 20);

    final page = Completer<void>();
    repo.cardGate = page;
    provider.ensureCards(15);
    await tester.pump();
    final update = provider.update(
      provider.filters.copyWith(search: 'venue-0008', categories: {'food'}),
    );
    final cancelled = repo.cardCancellation!;
    await tester.pump();
    expect(cancelled(), isTrue);
    expect(provider.cardCount, 0);
    page.complete();
    await update;
    expect(provider.cardCount, 1);
    expect(provider.cardAt(0)?.id, 'venue-0008');

    await provider.update(const PlaceFilters());
    repo.failNext = true;
    provider.ensureCards(15);
    await tester.pump();
    expect(provider.cardPageFailed, isTrue);
    expect(provider.cardCount, 20);
    provider.ensureCards(15, retry: true);
    await tester.pump();
    expect(provider.cardCount, 40);

    final generation = provider.cardGeneration;
    repo.revision = '43';
    repo.changes.add(null);
    await tester.pump();
    expect(provider.cardGeneration, greaterThan(generation));
    expect(provider.cardCount, 20);
    await provider.update(const PlaceFilters(search: 'missing fixture venue'));
    expect(provider.cardCount, 0);
    expect(provider.markerPlaces, isEmpty);
    expect(provider.hasMoreCards, isFalse);
    expect(provider.error, isNull);
    expect(repo.remotePlaces, 0);
  });

  testWidgets(
    'search waits for typing to settle and cancels obsolete results',
    (tester) async {
      final repo = _Catalog()..slow = Completer<RatingPlacePage>();
      final provider = DiscoverMapProvider(repo, location: const MapLocation());
      addTearDown(repo.changes.close);
      addTearDown(provider.dispose);
      provider.search('s');
      await tester.pump(const Duration(milliseconds: 200));
      provider.search('sl');
      provider.setBounds(_giza);
      await provider.load(force: true);
      repo.changes.add(null);
      await tester.pump(const Duration(milliseconds: 200));
      expect(repo.calls, isEmpty);
      provider.search('slow');
      await tester.pump(const Duration(milliseconds: 349));
      expect(repo.calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(repo.calls.single.search, 'slow');
      expect(repo.obsolete, isNotNull);
      var cancelled = false;
      unawaited(repo.obsolete!.then((_) => cancelled = true));
      provider.search('museum');
      await tester.pump();
      expect(cancelled, isTrue);
      expect(repo.calls, hasLength(1));
      await tester.pump(const Duration(milliseconds: 350));
      repo.slow!.complete((
        places: [_place('Stale venue')],
        nextCursor: null,
        rankingAvailable: true,
      ));
      await tester.pump();
      expect(provider.places.single.id, 'Alexandria museum');
      expect(repo.remotePlaces, 0);
    },
  );

  testWidgets(
    'private-only uses owner-scoped pins with a complete public catalog',
    (tester) async {
      final repo = _PrivateCatalog();
      final provider = DiscoverMapProvider(repo, location: const MapLocation())
        ..privateOwner = 'person'
        ..privateOnly = true;
      addTearDown(repo.changes.close);
      addTearDown(provider.dispose);
      provider.setBounds(_giza, zoom: 12);
      await tester.pump(const Duration(milliseconds: 410));
      await tester.pump();
      expect(provider.error, isNull);
      expect(provider.places.single.id, 'private:pin');
      expect(repo.privateReads, 1);
      expect(repo.requestedOwner, 'person');
      expect(repo.requestedPrivateOnly, isTrue);
      expect(repo.calls, isEmpty);
      expect(repo.remotePlaces, 0);
      await provider.update(provider.filters.copyWith(minRating: 4));
      expect(provider.places, isEmpty);
      expect(repo.privateReads, 1);
      expect(repo.remotePlaces, 0);
    },
  );
}
