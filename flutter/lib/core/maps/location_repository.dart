import 'package:latlong2/latlong.dart';

class LocationHit {
  const LocationHit({
    required this.id,
    required this.name,
    required this.area,
    required this.latitude,
    required this.longitude,
    this.address,
    this.governorate,
    this.catalogPlaceId,
    this.regionBounds,
    this.landmark = false,
  });

  final String id;
  final List<LatLng>? regionBounds;
  final bool landmark;
  final String name;
  final String area;
  final double latitude;
  final double longitude;
  final String? address;
  final String? governorate;
  final String? catalogPlaceId;
}

class LocationLookup {
  const LocationLookup({
    this.available = true,
    this.hits = const [],
    this.attribution,
    this.cacheSeconds = 0,
  });

  final bool available;
  final List<LocationHit> hits;
  final String? attribution;
  final int cacheSeconds;
}

abstract class LocationRepository {
  Future<LocationLookup> reverseGeocode({
    required double latitude,
    required double longitude,
    required String language,
    required Future<void> cancelled,
  });

  Future<LocationLookup> search(
    String query, {
    required String language,
    required Future<void> cancelled,
  });
}
