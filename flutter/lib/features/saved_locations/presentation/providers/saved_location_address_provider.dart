import 'dart:async';

import 'package:latlong2/latlong.dart';

import 'package:yalla_5roga/core/maps/location_repository.dart';

/// Route-local reverse lookups. Changing the point cancels the previous request.
class SavedLocationAddressProvider {
  SavedLocationAddressProvider(this._repository);

  final LocationRepository _repository;
  final _cache = <(LatLng, String), (LocationHit, DateTime)>{};
  Completer<void>? _request;
  Timer? _debounce;

  bool failed = false;
  bool get resolving => _request != null;

  void cancel() {
    _debounce?.cancel();
    _request?.complete();
    _request = null;
  }

  void resolve(
    LatLng point, {
    required String language,
    required bool Function() isActive,
    required void Function(LocationHit) onHit,
    required void Function() onChanged,
  }) {
    cancel();
    failed = false;
    final key = (point, language);
    if (_cache[key] case (final hit, final expires)
        when expires.isAfter(DateTime.now())) {
      onHit(hit);
      return;
    }

    final request = _request = Completer<void>();
    onChanged();
    _debounce = Timer(const Duration(milliseconds: 325), () async {
      try {
        final lookup = await _repository
            .reverseGeocode(
              latitude: point.latitude,
              longitude: point.longitude,
              language: language,
              cancelled: request.future,
            )
            .timeout(const Duration(seconds: 5));
        if (!isActive() || !identical(_request, request)) return;
        failed = !lookup.available;
        if (lookup.hits.firstOrNull case final hit?) {
          onHit(hit);
          if (lookup.cacheSeconds > 0) {
            if (_cache.length >= 24) _cache.remove(_cache.keys.first);
            _cache[key] = (
              hit,
              DateTime.now().add(Duration(seconds: lookup.cacheSeconds)),
            );
          }
        }
      } on Object {
        if (identical(_request, request)) failed = true;
      } finally {
        if (identical(_request, request)) {
          cancel();
          onChanged();
        }
      }
    });
  }
}
