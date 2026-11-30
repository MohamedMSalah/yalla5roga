import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/maps/personal_route_map_layer.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_repository.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';

import 'meetup_map_state.dart';

class MeetupMapRouteProvider extends ChangeNotifier {
  MeetupMapRouteProvider(this._repository, this._account, this._sessionId);

  final RoutePreviewRepository _repository;
  final String? _account;
  final String _sessionId;
  int _request = 0;
  Timer? _expiry;
  bool loading = false;
  Failure? failure;
  RoutePreviewStatus? unavailable;
  PersonalRouteOverlay? overlay;

  Future<PersonalRouteOverlay?> show(
    MeetupPlaceSelection place,
    int inputVersion,
  ) async {
    final account = _account;
    if (account == null || loading) return null;
    final request = ++_request;
    _expiry?.cancel();
    loading = true;
    overlay = null;
    unavailable = null;
    failure = null;
    notifyListeners();
    final response = await _repository.get(account, (
      scope: (context: StartingLocationContext.meetup, id: _sessionId),
      recommendation: (
        placeId: place.placeId,
        calculationId: place.calculationId,
        inputVersion: inputVersion,
      ),
    ));
    if (request != _request) return null;
    loading = false;
    response.fold((error) => failure = error, (preview) {
      final remaining = preview.expiresAt.difference(DateTime.now());
      if (preview.status != RoutePreviewStatus.available ||
          preview.inputVersion != inputVersion ||
          remaining <= Duration.zero ||
          preview.routes.isEmpty) {
        unavailable = preview.status == RoutePreviewStatus.available
            ? RoutePreviewStatus.unavailable
            : preview.status;
        return;
      }
      overlay = (
        origin: preview.origin?.point,
        destination: preview.destination.point,
        selected: preview.routes.first.points,
        alternatives: const [],
      );
      _expiry = Timer(remaining, clear);
    });
    notifyListeners();
    return overlay;
  }

  void clear() {
    _request++;
    _expiry?.cancel();
    if (overlay == null && !loading && failure == null && unavailable == null) {
      return;
    }
    overlay = null;
    loading = false;
    failure = null;
    unavailable = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _request++;
    _expiry?.cancel();
    super.dispose();
  }
}
