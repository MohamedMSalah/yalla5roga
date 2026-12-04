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
        await tester.pump(const Duration(milliseconds: 150));
        expect(provider.markerPlaces, isNotEmpty);
      }
      expect(repo.calls.length, 4);
      provider.setBounds('30.99,29.92,31.26,30.18', zoom: 12);
      await tester.pump(const Duration(milliseconds: 150));
      expect(repo.calls.length, 4);

      provider.search('museum');
      await tester.pump(const Duration(milliseconds: 240));
      expect(repo.calls.last.bounds, isNull);
      expect(provider.places.single.name, 'Alexandria museum');
      provider.setBounds(_alexandria, zoom: 10);
      await tester.pump(const Duration(milliseconds: 150));
      expect(repo.calls.length, 5);

      await provider.update(
        provider.filters.copyWith(minRating: 4, budgets: {'low'}),
      );
      expect(repo.calls.last.search, 'museum');
      expect(repo.calls.last.minRating, 4);
      expect(repo.calls.last.budgets, {'low'});
      provider.search('');
      await tester.pump(const Duration(milliseconds: 240));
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
    'obsolete searches are cancelled and cannot publish stale cards',
    (tester) async {
      final repo = _Catalog()..slow = Completer<RatingPlacePage>();
      final provider = DiscoverMapProvider(repo, location: const MapLocation());
      addTearDown(repo.changes.close);
      addTearDown(provider.dispose);
      provider.search('slow');
      await tester.pump(const Duration(milliseconds: 230));
      expect(repo.calls.single.search, 'slow');
      expect(repo.obsolete, isNotNull);
      var cancelled = false;
      unawaited(repo.obsolete!.then((_) => cancelled = true));
      provider.search('museum');
      await tester.pump(const Duration(milliseconds: 230));
      expect(cancelled, isTrue);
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
      await tester.pump(const Duration(milliseconds: 150));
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
