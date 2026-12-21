import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/place_reviews/data/models/place_rating_statistics_model.dart';

abstract final class SuggestedPlaceModel {
  static SuggestedPlace fromJson(Map<String, dynamic> json) {
    final priceLevel = PriceLevel.values.asNameMap()[json['price_level']];
    return SuggestedPlace(
      id: apiString(json['id']) ?? '',
      name: apiString(json['name']) ?? '',
      brandId: apiString(json['brand_id']) ?? '',
      brandName: apiString(json['brand_name']) ?? '',
      branchName: apiString(json['branch_name']) ?? '',
      branchCount: (json['branch_count'] as num?)?.toInt() ?? 0,
      brandLogoUrl: apiString(json['brand_logo_url']) ?? '',
      brandVerified: apiBool(json['brand_verified']),
      categoryNameEn: json['category'] is Map
          ? apiString((json['category'] as Map)['name_en']) ?? ''
          : '',
      categoryNameAr: json['category'] is Map
          ? apiString((json['category'] as Map)['name_ar']) ?? ''
          : '',
      governorateNameEn: apiString(json['governorate_name_en']) ?? '',
      governorateNameAr: apiString(json['governorate_name_ar']) ?? '',
      ratingStatistics: PlaceRatingStatisticsModel.tryFromJson(
        json['rating_statistics'],
      ),
      categoryId: apiString(json['category_id']) ?? '',
      areaId: apiString(json['area_id']) ?? '',
      governorateId: apiString(json['governorate_id']) ?? '',
      countryId: apiString(json['country_id']) ?? '',
      mapPinAssetKey: apiString(json['map_pin_asset_key']) ?? '',
      status: apiString(json['status']) ?? 'active',
      nameAr: apiString(json['name_ar']) ?? '',
      nameEn: apiString(json['name_en']) ?? '',
      source: apiString(json['source']) ?? 'manual',
      vibeIds:
          (json['vibes'] as List? ??
                  (json['place_vibes'] as List?)
                      ?.map((v) => v['vibe_id'])
                      .toList() ??
                  const [])
              .whereType<String>()
              .toList(),
      openingHours: apiString(json['opening_hours']) ?? '',
      website: apiString(json['website']) ?? '',
      phone: apiString(json['phone']) ?? '',
      address: apiString(json['address']) ?? '',
      area: apiString(json['area']) ?? '',
      vibe: OutingVibe.values.firstWhere(
        (item) => item.name == json['vibe'],
        orElse: () => OutingVibe.food,
      ),
      coverImageUrl:
          apiString(json['cover_image_url']) ??
          apiString(json['image_url']) ??
          apiString(json['coverImageUrl']) ??
          apiString(json['imageUrl']) ??
          '',
      descriptionAr: apiString(json['description_ar']) ?? '',
      descriptionEn: apiString(json['description_en']) ?? '',
      description:
          apiString(json['description']) ??
          apiString(json['descriptionKey']) ??
          '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      featured: apiBool(json['featured']),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      priceLevel: priceLevel,
      priceMin: num.tryParse('${json['price_min']}')?.toDouble(),
      priceMax: num.tryParse('${json['price_max']}')?.toDouble(),
      currency: apiString(json['currency']) ?? 'EGP',
      images: (json['place_images'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (v) => DiscoverPlaceImage(
              imageUrl: apiString(v['image_url']) ?? '',
              caption: apiString(v['caption']),
              credit: _parseCredit(v['credit']),
            ),
          )
          .toList(),
      hours: (json['place_hours'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (v) => DiscoverPlaceHours(
              day: Weekday.values.firstWhere(
                (d) => d.name == v['day'],
                orElse: () => Weekday.monday,
              ),
              opensAt: apiString(v['opens_at']),
              closesAt: apiString(v['closes_at']),
              isClosed: apiBool(v['is_closed']),
            ),
          )
          .toList(),
      prices: [
        for (final price
            in (json['place_prices'] as List? ?? const []).whereType<Map>())
          ?_parsePrice(price),
      ],
    );
  }

  static DiscoverPlacePrice? _parsePrice(Map row) {
    final amount = double.tryParse('${row['amount']}');
    if (amount == null || !amount.isFinite || amount < 0) return null;
    return DiscoverPlacePrice(
      labelKey: apiString(row['label']) ?? '',
      amount: amount,
      currency: apiString(row['currency']) ?? 'EGP',
    );
  }

  static DiscoverPhotoCredit? _parseCredit(Object? data) {
    if (data is! Map) return null;
    final attribution = apiString(data['attribution']);
    if (attribution == null || attribution.isEmpty) return null;
    return DiscoverPhotoCredit(
      attribution: attribution,
      sourceUrl: _webUrl(data['source_url']),
      license: apiString(data['license']),
      licenseUrl: _webUrl(data['license_url']),
    );
  }

  static String? _webUrl(Object? value) {
    final uri = Uri.tryParse(apiString(value) ?? '');
    if (uri == null ||
        !(uri.isScheme('https') || uri.isScheme('http')) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }
}
