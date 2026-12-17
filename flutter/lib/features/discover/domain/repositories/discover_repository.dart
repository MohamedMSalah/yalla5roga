import 'package:dartz/dartz.dart';

import 'dart:async';

import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/discover_viewport.dart';

typedef NearbyPage = ({
  List<SuggestedPlace> places,
  bool limited,
  bool offline,
});

abstract interface class NearbyDiscovery {
  bool get nearbyEnabled;
  bool get offlineCoverageLimited;
  Future<void> actualPosition(double? lat, double? lng);
  Stream<NearbyPage> nearbyPages(
    PlaceFilters filters,
    Future<void> cancelled,
    String? privateOwner,
  );
}

typedef DiscoverCardCursor = ({
  num relevance,
  num rank,
  num tie,
  String id,
  String? catalogVersion,
});
typedef DiscoverCardPage = ({
  List<SuggestedPlace> places,
  DiscoverCardCursor? next,
  bool? rankingAvailable,
});

/// Installed-catalog reads for Discover. These operations have no API fallback.
abstract interface class DiscoverViewportCatalog {
  Future<DiscoverCardPage> browseCards(
    PlaceFilters filters, {
    required bool Function() cancelled,
    DiscoverViewport? viewport,
    DiscoverViewport? excluding,
    DiscoverCardCursor? after,
    int limit = 20,
    bool preferRating = false,
  });

  Future<List<SuggestedPlace>> browseMarkers(
    PlaceFilters filters, {
    required bool Function() cancelled,
    required DiscoverViewport viewport,
    required int grid,
    required int limit,
    String? owner,
  });

  Future<SuggestedPlace?> browseCard(String id);
}

typedef RatingPlacePage = ({
  List<SuggestedPlace> places,
  String? nextCursor,
  bool? rankingAvailable,
});

typedef OfflineRegion = ({
  String id,
  String nameEn,
  String nameAr,
  int downloadBytes,
  int places,
});

typedef OfflineCatalog = ({
  List<OfflineRegion> available,
  List<OfflineRegion> installed,
  bool nationwide,
  int storageBytes,
});

abstract interface class RegionalCatalog {
  Future<OfflineCatalog> offlineCatalog({bool refresh = false});
  Future<void> downloadRegion(String id);
  Future<void> removeRegion(String? id);
  Future<bool> coversQuery(PlaceFilters filters);
}

typedef CatalogCoverage = ({
  bool complete,
  bool hasCatalog,
  String? generation,
  String? revision,
});

enum CatalogInstallationPhase {
  checking,
  downloading,
  resumed,
  downloaded,
  verifying,
  decompressing,
  preparing,
  installing,
  indexing,
  validating,
  activating,
  applyingDelta,
  waiting,
  paused,
  failed,
  insufficientStorage,
  ready;

  bool get transferring => this == downloading || this == resumed;

  bool get canRetry => this == failed || this == insufficientStorage;

  bool get active =>
      this != waiting && this != paused && !canRetry && this != ready;
}

class CatalogInstallationProgress {
  const CatalogInstallationProgress({
    required this.phase,
    this.fraction,
    this.downloadedBytes,
    this.totalBytes,
    this.eta,
    this.initial = true,
    this.replacement = false,
  });

  final CatalogInstallationPhase phase;
  final double? fraction;
  final int? downloadedBytes;
  final int? totalBytes;
  final Duration? eta;
  final bool initial;
  final bool replacement;
  bool get showSystemProgress => initial || replacement;
}

/// Controls the same public catalog job used by app startup and Discover.
abstract interface class CatalogInstallationControl {
  CatalogInstallationProgress? get currentCatalogInstallation;
  Stream<CatalogInstallationProgress?> get catalogInstallation;
  Future<void> pauseCatalog();
  Future<void> retryCatalog();
  void suspendCatalogTransfer();
}

abstract interface class DiscoverLocalCatalog {
  Stream<CatalogInstallationProgress?> get catalogInstallation;
  Future<CatalogCoverage> catalogCoverage();
  Future<RatingPlacePage> localPlaces(
    PlaceFilters filters, {
    String? owner,
    int offset = 0,
    int limit = 100,
    Future<void>? cancelled,
  });
}

abstract interface class ViewportCatalog {
  Future<({double lat, double lng, double? accuracy})?> previousFix(
    String owner,
  );
  Future<void> rememberFix(
    String owner,
    double lat,
    double lng,
    double? accuracy,
    DateTime measured,
  );
  Stream<List<SuggestedPlace>> viewport(
    PlaceFilters filters, {
    required Future<void> cancelled,
    String? owner,
    bool privateOnly = false,
  });
  Future<void> savePrivate(String owner, SuggestedPlace place);
  Future<void> deletePrivate(String owner, String id);
}

abstract interface class PlaceGeographyCatalog {
  Future<Either<Failure, CatalogGeography>> getGeography({
    bool forceRefresh = false,
  });
}

abstract class DiscoverRepository {
  List<SuggestedPlace>? cachedRecommendations();
  Future<List<SuggestedPlace>?> restoreRecommendations();
  Future<Either<Failure, List<SuggestedPlace>>> getRecommendations({
    bool forceRefresh = false,
  });
  Future<Either<Failure, List<SuggestedPlace>>> getNearbyRecommendations({
    required double latitude,
    required double longitude,
  });
  Future<Either<Failure, List<SuggestedPlace>>> getSavedPlaces({
    bool forceRefresh = false,
  });
  Future<Either<Failure, void>> setPlaceSaved(String id, bool saved);
  Stream<void> get catalogChanges;
  Future<void> checkCatalogVersion({bool force = false});
  Future<Either<Failure, List<CatalogDefinition>>> getDefinitions(
    String kind, {
    bool forceRefresh = false,
  });
  Future<Either<Failure, List<SuggestedPlace>>> queryPlaces(
    PlaceFilters filters, {
    int offset = 0,
    bool forceRefresh = false,
    Future<void>? cancelled,
  });
  Future<Either<Failure, RatingPlacePage>> queryRatingPage(
    PlaceFilters filters, {
    String? cursor,
    Future<void>? cancelled,
  });
  Future<Either<Failure, List<SuggestedPlace>>> getNearbyPlaces({
    required double latitude,
    required double longitude,
    OutingVibe? vibe,
  });

  Future<Either<Failure, List<SuggestedPlace>>> getPlaces({
    OutingVibe? vibe,
    bool forceRefresh = false,
  });

  Future<Either<Failure, List<SuggestedPlace>>> getFeaturedPlaces({
    bool forceRefresh = false,
  });

  Future<Either<Failure, SuggestedPlace>> getPlace(
    String placeId, {
    bool forceRefresh = false,
  });

  List<Place> catalogPlaces();

  void clearCache();
}
