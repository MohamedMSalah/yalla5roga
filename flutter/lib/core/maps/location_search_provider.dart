import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';

/// Debounced, cancellable search over the existing geocoding repository.
class LocationSearchProvider extends ChangeNotifier {
  LocationSearchProvider(this.repository, {required this.language});
  final LocationRepository repository;
  final String language;
  Timer? _timer;
  Completer<void>? _request;
  bool busy = false, failed = false;
  String? attribution;
  String _query = '';
  int _revision = 0;
  List<LocationHit> hits = const [];

  void search(String input) {
    final query = input.trim();
    if (query == _query && !failed) return;
    _query = query;
    final revision = ++_revision;
    _timer?.cancel();
    _request?.complete();
    _request = null;
    hits = const [];
    failed = false;
    attribution = null;
    busy = query.length >= 2 && query.length <= 120;
    if (busy) {
      final request = _request = Completer<void>();
      _timer = Timer(const Duration(milliseconds: 350), () async {
        // The geocoder and offline index can finish in either order.
        unawaited(_local(query, revision));
        try {
          final result = await repository
              .search(query, language: language, cancelled: request.future)
              .timeout(const Duration(seconds: 10));
          if (_request != request) return;
          final known = hits.map((h) => h.id).toSet();
          hits = [
            ...hits,
            ...result.hits.where(
              (h) => !known.contains(h.id) && !known.contains(h.catalogPlaceId),
            ),
          ];
          attribution = result.attribution;
          failed = hits.isEmpty && !result.available;
        } catch (_) {
          if (_request == request) failed = hits.isEmpty;
        } finally {
          if (_request == request) {
            request.complete();
            _request = null;
            busy = false;
            notifyListeners();
          }
        }
      });
    }
    notifyListeners();
  }

  Future<void> _local(String query, int revision) async {
    try {
      final atlas = await DiscoveryAtlas.shared;
      if (revision != _revision) return;
      final local = [
        for (final entry in atlas.search(query, limit: 5))
          LocationHit(
            id: entry.id,
            name: entry.label(language),
            area: atlas.contextFor(entry, language),
            latitude: entry.point.latitude,
            longitude: entry.point.longitude,
            landmark: entry is Landmark,
            regionBounds: entry is AtlasRegion ? entry.corners : null,
            catalogPlaceId: entry is Landmark ? entry.placeId : null,
          ),
      ];
      if (local.isEmpty) return;
      final known = local.map((h) => h.id).toSet();
      hits = [
        ...local,
        ...hits.where(
          (h) => !known.contains(h.id) && !known.contains(h.catalogPlaceId),
        ),
      ];
      busy = false;
      failed = false;
      notifyListeners();
    } catch (_) {
      // Keep geocoder results if the optional map data is unavailable.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _request?.complete();
    _request = null;
    _revision++;
    super.dispose();
  }
}
