import 'dart:async';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/location_repository.dart';

class GeocodingHttpRepository implements LocationRepository {
  const GeocodingHttpRepository(this._client, {this.catalog});

  final ApiClient _client;
  final DiscoverLocalCatalog? catalog;

  @override
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  }) => _lookup({
    'kind': 'reverse',
    'latitude': latitude,
    'longitude': longitude,
    'language': language,
  }, cancelled);

  @override
  Future<LocationLookup> search(
    String query, {
    required String language,
    required Future<void> cancelled,
  }) async {
    final token = CancelToken();
    unawaited(cancelled.then((_) => token.cancel()));
    final local = await _searchCatalog(query, language, cancelled);
    if (token.isCancelled ||
        local.any((hit) => hit.name.toLowerCase() == query.toLowerCase())) {
      return LocationLookup(hits: local);
    }
    try {
      final remote = await _fetch({
        'kind': 'search',
        'query': query,
        'language': language,
      }, token);
      if (!remote.available && local.isEmpty && !token.isCancelled) {
        final hits = await _onlineCatalog(query, language, cancelled);
        if (hits.isNotEmpty) return LocationLookup(hits: hits);
      }
      final byPoint = <(String, double, double), LocationHit>{
        for (final hit in [...remote.hits, ...local])
          (hit.name.toLowerCase(), hit.latitude, hit.longitude): hit,
      };
      return LocationLookup(
        available: remote.available || local.isNotEmpty,
        hits: byPoint.values.take(10).toList(),
        attribution: remote.attribution,
        cacheSeconds: remote.cacheSeconds,
      );
    } on Exception {
      if (token.isCancelled) rethrow;
      if (local.isEmpty) {
        final hits = await _onlineCatalog(query, language, cancelled);
        if (hits.isEmpty) rethrow;
        return LocationLookup(hits: hits);
      }
      return LocationLookup(hits: local);
    }
  }

  Future<List<LocationHit>> _searchCatalog(
    String query,
    String language,
    Future<void> cancelled,
  ) async {
    final search = catalog;
    if (search == null) return const [];
    final l10n = L10n(Locale(language));
    try {
      final local = await search.localPlaces(
        PlaceFilters(search: query, pageSize: 5),
        limit: 5,
        cancelled: cancelled,
      );
      return _hits(local.places, l10n);
    } on Exception {
      return const [];
    }
  }

  Future<List<LocationHit>> _onlineCatalog(
    String query,
    String language,
    Future<void> cancelled,
  ) async {
    final source = catalog;
    if (source is! DiscoverRepository) return const [];
    try {
      final result = await (source as DiscoverRepository).queryPlaces(
        PlaceFilters(search: query, pageSize: 5),
        cancelled: cancelled,
      );
      return result.fold<List<LocationHit>>(
        (_) => const <LocationHit>[],
        (places) => _hits(places, L10n(Locale(language))),
      );
    } on Exception {
      return const [];
    }
  }

  List<LocationHit> _hits(List<SuggestedPlace> places, L10n l10n) {
    return [
      for (final place in places)
        if ((place.latitude, place.longitude) case (
          final latitude?,
          final longitude?,
        ))
          LocationHit(
            id: place.id,
            catalogPlaceId: place.id,
            name: place.localizedName(l10n),
            area: place.localizedArea(l10n),
            address: place.address.trim().isEmpty ? null : place.address.trim(),
            governorate: place.localizedGovernorate(l10n),
            latitude: latitude,
            longitude: longitude,
          ),
    ];
  }

  Future<LocationLookup> _lookup(
    Map<String, Object> request,
    Future<void> cancelled,
  ) async {
    final token = CancelToken();
    unawaited(cancelled.then((_) => token.cancel()));
    return _fetch(request, token);
  }

  Future<LocationLookup> _fetch(
    Map<String, Object> request,
    CancelToken token,
  ) async {
    final response = await _client.post<Map<String, dynamic>>(
      ApiConstants.placeGeocoding,
      data: request,
      cancelToken: token,
    );
    final data = apiPayload(response.data);
    return LocationLookup(
      available: data['available'] == true,
      attribution: data['attribution'] as String?,
      cacheSeconds: (data['cache_seconds'] as int? ?? 0).clamp(0, 300),
      hits: [
        if (data['results'] case final List<dynamic> results)
          for (final result in results) ?_hit(result),
      ],
    );
  }

  LocationHit? _hit(Object? result) {
    if (result is! Map<String, dynamic>) return null;
    final latitude = (result['latitude'] as num?)?.toDouble();
    final longitude = (result['longitude'] as num?)?.toDouble();
    final name = (result['name'] as String?)?.trim();
    if (latitude == null ||
        longitude == null ||
        name == null ||
        name.isEmpty ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return null;
    }
    return LocationHit(
      id: result['id'] as String? ?? '',
      name: name,
      area: result['area'] as String? ?? '',
      latitude: latitude,
      longitude: longitude,
    );
  }
}
