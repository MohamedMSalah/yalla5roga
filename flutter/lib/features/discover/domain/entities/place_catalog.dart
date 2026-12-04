import 'dart:convert';
import 'dart:math' as math;

import 'package:yalla_5roga/features/outings/domain/entities/place.dart';

typedef CatalogGeographyScope = ({
  String? countryId,
  String? governorateId,
  String? areaId,
});

const allCatalogGeography = (
  countryId: null,
  governorateId: null,
  areaId: null,
);

class CatalogGeographyOption {
  const CatalogGeographyOption({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    this.parentId,
    this.aliases = const [],
  });

  final String id, nameEn, nameAr;
  final String? parentId;
  final List<String> aliases;

  String label(String language) => language == 'ar' ? nameAr : nameEn;
}

class CatalogGeography {
  const CatalogGeography({
    required this.countries,
    required this.governorates,
    required this.areas,
  });

  final List<CatalogGeographyOption> countries, governorates, areas;

  factory CatalogGeography.fromJson(Map<String, dynamic> json) {
    List<CatalogGeographyOption> options(String field, {String? parent}) => [
      for (final Map row in (json[field] as List))
        CatalogGeographyOption(
          id: row['id'] as String,
          nameEn: row['name_en'] as String,
          nameAr: row['name_ar'] as String,
          parentId: parent == null ? null : row[parent] as String,
          aliases: (row['aliases'] as List? ?? const [])
              .whereType<String>()
              .toList(),
        ),
    ];
    return CatalogGeography(
      countries: options('countries'),
      governorates: options('governorates', parent: 'country_id'),
      areas: options('areas', parent: 'governorate_id'),
    );
  }
}

class CatalogDefinition {
  const CatalogDefinition({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.icon,
    this.group = '',
    this.mapPinAssetKey = '',
  });
  final String id, nameEn, nameAr, icon, group, mapPinAssetKey;
  factory CatalogDefinition.fromJson(Map<String, dynamic> json) =>
      CatalogDefinition(
        id: json['id'] as String,
        nameEn: (json['name_en'] ?? json['name'] ?? json['id']) as String,
        nameAr:
            (json['name_ar'] ?? json['name'] ?? json['name_en'] ?? json['id'])
                as String,
        icon: json['icon'] as String? ?? 'place',
        group: json['group_id'] as String? ?? '',
        mapPinAssetKey: json['map_pin_asset_key'] as String? ?? '',
      );
  String label(String language) => language == 'ar' ? nameAr : nameEn;
}

/// One filter policy for Discover, outing suggestions and map selection.
class PlaceFilters {
  const PlaceFilters({
    this.categories = const {},
    this.categoryGroups = const {},
    this.vibes = const {},
    this.budgets = const {},
    this.search = '',
    this.brandId,
    this.latitude,
    this.longitude,
    this.rankingLatitude,
    this.rankingLongitude,
    this.radiusKm = 10,
    this.bounds,
    this.pageSize = 50,
    this.compact = false,
    this.topRated = false,
    this.minRating,
    this.geography = allCatalogGeography,
  });
  final Set<String> categories, categoryGroups, vibes, budgets;
  final String search;
  final String? brandId;
  final double? latitude, longitude;
  final double? rankingLatitude, rankingLongitude;
  final double radiusKm;
  final int pageSize;
  final bool compact;
  final bool topRated;
  final double? minRating;
  final CatalogGeographyScope geography;
  bool get hasGeography => geography != allCatalogGeography;
  bool get hasRatingCriteria => topRated || minRating != null;

  /// west,south,east,north as accepted by the existing catalog API.
  final String? bounds;
  Map<String, dynamic> query({int offset = 0, String? cursor}) => {
    'limit': pageSize.clamp(1, 100),
    if (cursor == null) 'offset': offset else 'cursor': cursor,
    'status': 'active',
    if (compact) 'compact': 'true',
    if (brandId != null) 'brand_id': brandId,
    if (geography.countryId != null) 'country_id': geography.countryId,
    if (geography.governorateId != null)
      'governorate_id': geography.governorateId,
    if (geography.areaId != null) 'area_id': geography.areaId,
    if (bounds != null) 'bbox': bounds,
    if (categories.isNotEmpty)
      'categories': (categories.toList()..sort()).join(','),
    if (vibes.isNotEmpty) 'vibes': (vibes.toList()..sort()).join(','),
    if (search.trim().isNotEmpty) 'search': search.trim(),
    if (latitude != null && longitude != null) ...{
      'lat': latitude,
      'lng': longitude,
      if (brandId == null) 'radiusKm': radiusKm,
      if (!topRated) 'sort': 'distance',
    },
    if (topRated) 'sort': 'top_rated',
    if (minRating != null) 'minRating': minRating,
  };
  String key(int offset) => jsonEncode({
    ...query(offset: offset),
    'local_category_groups': categoryGroups.toList()..sort(),
    'local_budgets': budgets.toList()..sort(),
    'ranking_latitude': rankingLatitude,
    'ranking_longitude': rankingLongitude,
  });
  PlaceFilters copyWith({
    String? brandId,
    bool clearBrand = false,
    Set<String>? categories,
    Set<String>? categoryGroups,
    Set<String>? vibes,
    Set<String>? budgets,
    String? search,
    double? latitude,
    double? longitude,
    double? rankingLatitude,
    double? rankingLongitude,
    bool clearRankingLocation = false,
    double? radiusKm,
    bool clearLocation = false,
    String? bounds,
    bool clearBounds = false,
    int? pageSize,
    bool? compact,
    bool? topRated,
    double? minRating,
    bool clearMinRating = false,
    CatalogGeographyScope? geography,
  }) => PlaceFilters(
    pageSize: pageSize ?? this.pageSize,
    compact: compact ?? this.compact,
    topRated: topRated ?? this.topRated,
    minRating: clearMinRating ? null : minRating ?? this.minRating,
    brandId: clearBrand ? null : brandId ?? this.brandId,
    categories: categories ?? this.categories,
    categoryGroups: categoryGroups ?? this.categoryGroups,
    vibes: vibes ?? this.vibes,
    budgets: budgets ?? this.budgets,
    search: search ?? this.search,
    latitude: clearLocation ? null : latitude ?? this.latitude,
    longitude: clearLocation ? null : longitude ?? this.longitude,
    rankingLatitude: clearRankingLocation
        ? null
        : rankingLatitude ?? this.rankingLatitude,
    rankingLongitude: clearRankingLocation
        ? null
        : rankingLongitude ?? this.rankingLongitude,
    radiusKm: radiusKm ?? this.radiusKm,
    bounds: clearBounds ? null : bounds ?? this.bounds,
    geography: geography ?? this.geography,
  );
  bool matches(Place place) {
    if ((brandId != null && brandId != place.brandId) ||
        (geography.countryId != null &&
            geography.countryId != place.countryId) ||
        (geography.governorateId != null &&
            geography.governorateId != place.governorateId) ||
        (geography.areaId != null && geography.areaId != place.areaId) ||
        place.status != 'active' ||
        (categories.isNotEmpty && !categories.contains(place.categoryId)) ||
        (vibes.isNotEmpty && !place.vibeIds.any(vibes.contains))) {
      return false;
    }
    if (!'${place.name} ${place.nameAr} ${place.nameEn} ${place.area} ${place.address}'
        .toLowerCase()
        .contains(search.trim().toLowerCase())) {
      return false;
    }
    if (bounds case final value?) {
      final box = value.split(',').map(double.parse).toList();
      if (!place.hasCoordinates ||
          place.latitude! < box[1] ||
          (box[0] <= box[2]
              ? place.longitude! < box[0] || place.longitude! > box[2]
              : place.longitude! < box[0] && place.longitude! > box[2]) ||
          place.latitude! > box[3]) {
        return false;
      }
    }
    if (brandId == null && latitude != null && longitude != null) {
      if (!place.hasCoordinates) return false;
      const rad = math.pi / 180;
      final a =
          math.pow(math.sin((place.latitude! - latitude!) * rad / 2), 2) +
          math.cos(latitude! * rad) *
              math.cos(place.latitude! * rad) *
              math.pow(math.sin((place.longitude! - longitude!) * rad / 2), 2);
      if (6371.0088 * 2 * math.asin(math.sqrt(a.clamp(0, 1))) > radiusKm) {
        return false;
      }
    }
    return true;
  }
}
