import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/domain/repositories/starting_location_repository.dart';

import '../../domain/entities/meetup_reachability.dart';
import '../../domain/entities/meetup_results.dart';
import '../../domain/entities/meetup_session.dart';
import 'meetup_reachability_overlay.dart';

class MeetupMapInteraction extends ChangeNotifier {
  MeetupMapInteraction({this.groupMap = false});

  final bool groupMap;
  final controller = YallaMapController();
  Size viewport = Size.zero;
  List<PersonalMapMarker> origins = const [];
  Map<String, String> originColors = const {};
  bool _cameraSet = false;
  bool _framedOrigins = false;
  bool _framedResults = false;
  bool _touching = false;
  bool _disposed = false;
  int _originRequest = 0;

  void gestureStarted() => _cameraSet = true;

  void mapTouchChanged(bool touching) {
    _touching = touching;
    if (!touching) _frameInitialOrigins();
  }

  void frameFirstResults(
    List<Place> places, {
    ReachableGeometry? sharedGeometry,
  }) {
    if (groupMap) {
      if (places.isEmpty && sharedGeometry == null) {
        _framedResults = false;
        return;
      }
      if (_cameraSet || _framedResults || _touching) return;
      _framedResults = true;
      _frame([
        for (final marker in origins) marker.point,
        for (final polygon
            in sharedGeometry ?? const <List<List<List<double>>>>[])
          for (final point in polygon.first)
            if (validPoint(point[1], point[0])) LatLng(point[1], point[0]),
        for (final place in places)
          if (YallaMapMarkers.validPoint(place))
            LatLng(place.latitude!, place.longitude!),
      ]);
      return;
    }
    if (_cameraSet || places.isEmpty) return;
    _cameraSet = true;
    frame([
      for (final marker in origins) marker.point,
      for (final place in places) LatLng(place.latitude!, place.longitude!),
    ]);
  }

  void frameOrigins() => frame([for (final origin in origins) origin.point]);

  void resetSession() {
    _originRequest++;
    _cameraSet = false;
    _framedOrigins = false;
    _framedResults = false;
    _touching = false;
    controller.clearPendingCamera();
    _setOrigins(const [], const {});
  }

  void frame(List<LatLng> points) {
    if (points.isEmpty) return;
    _cameraSet = true;
    _frame(points);
  }

  void _frame(List<LatLng> points) {
    if (points.isEmpty) return;
    if (points.every((point) => point == points.first)) {
      controller.focus(points.first, zoom: 13);
    } else {
      controller.fit(
        points,
        padding: groupMap
            ? EdgeInsets.fromLTRB(
                (viewport.width * .1).clamp(0, 36).toDouble(),
                (viewport.height * .24).clamp(0, 106).toDouble(),
                (viewport.width * .1).clamp(0, 36).toDouble(),
                (viewport.height * .20).clamp(0, 92).toDouble(),
              )
            : const EdgeInsets.all(40),
      );
    }
  }

  void focusPlace(Place place) {
    if (!YallaMapMarkers.validPoint(place)) return;
    _cameraSet = true;
    controller.focusSelection(
      LatLng(place.latitude!, place.longitude!),
      zoom: 14,
    );
  }

  Future<void> updateOrigins(
    MeetupSession? session,
    String? account,
    StartingLocationRepository locations, {
    bool compact = false,
  }) async {
    final request = ++_originRequest;
    final participants =
        session?.standaloneParticipants
            .where((person) => !person.isOwner)
            .toList() ??
        const [];
    final colors = MeetupReachabilityOverlay.colorsFor(
      session,
      account,
      stableGroupColors: groupMap,
    );
    final guests = <PersonalMapMarker>[
      if (session?.status == MeetupSessionStatus.active)
        for (final (index, participant)
            in MeetupReachabilityOverlay.visibleGroupAreas(
              session,
              stable: groupMap,
            ))
          if (participant.visibleOrigin case final origin?)
            if (validPoint(origin.latitude, origin.longitude))
              (
                key: 'group-member-$index',
                point:
                    compact &&
                        (origin.accuracyMeters == null ||
                            groupMap &&
                                participant.visibility ==
                                    MeetupOriginVisibility.approximate)
                    ? LatLng(
                        _areaCenter(origin.latitude),
                        _areaCenter(origin.longitude),
                      )
                    : LatLng(origin.latitude, origin.longitude),
                icon: groupMap
                    ? (participant.visibility ==
                              MeetupOriginVisibility.approximate
                          ? Icons.person_outline
                          : Icons.person)
                    : (origin.accuracyMeters == null
                          ? Icons.person_outline
                          : Icons.location_searching),
                isDefault: false,
                catalogPlaceId: null,
              ),
      if (session?.status == MeetupSessionStatus.active)
        for (final participant in participants)
          if (validPoint(participant.latitude, participant.longitude))
            (
              key: participant.id,
              point: _coarse(participant.latitude!, participant.longitude!),
              icon: Icons.person_outline,
              isDefault: false,
              catalogPlaceId: null,
            ),
    ];
    _setOrigins(guests, colors);
    if (groupMap && session == null) controller.clearPendingCamera();
    if (session?.status != MeetupSessionStatus.active || account == null) {
      return;
    }
    if (groupMap &&
        session!.readiness?.participants.any(
              (member) => member.isSelf && member.ready,
            ) !=
            true) {
      _frameInitialOrigins();
      return;
    }
    final response = await locations.get(account, (
      context: StartingLocationContext.meetup,
      id: session!.id,
    ));
    if (_disposed || request != _originRequest) return;
    response.fold((_) {}, (own) {
      final point = own.point;
      if (own.status != EffectiveLocationStatus.ready ||
          point == null ||
          own.inputVersion != session.inputVersion ||
          !validPoint(point.latitude, point.longitude)) {
        return;
      }
      _setOrigins([
        (
          key: account,
          point: compact
              ? _coarse(point.latitude, point.longitude)
              : LatLng(point.latitude, point.longitude),
          icon: groupMap ? Icons.person : Icons.my_location,
          isDefault: true,
          catalogPlaceId: null,
        ),
        ...guests,
      ], colors);
    });
    _frameInitialOrigins();
  }

  void _frameInitialOrigins() {
    if (!_touching &&
        !_cameraSet &&
        !_framedResults &&
        !_framedOrigins &&
        origins.isNotEmpty) {
      _framedOrigins = true;
      _frame(origins.map((marker) => marker.point).toList());
    }
  }

  static LatLng _coarse(double latitude, double longitude) => LatLng(
    (latitude * 1000 + .5).floor() / 1000,
    (longitude * 1000 + .5).floor() / 1000,
  );

  // The same stable area cell used by the existing visibility projection.
  static double _areaCenter(double value) => ((value * 20).floor() + .5) / 20;

  void _setOrigins(List<PersonalMapMarker> value, Map<String, String> colors) {
    if (listEquals(origins, value) && mapEquals(originColors, colors)) return;
    origins = List.unmodifiable(value);
    originColors = Map.unmodifiable(colors);
    if (!groupMap && !_cameraSet && origins.isNotEmpty) {
      _frame(origins.map((marker) => marker.point).toList());
    }
    notifyListeners();
  }

  static bool validPoint(double? latitude, double? longitude) =>
      latitude != null &&
      longitude != null &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 85.051129 &&
      longitude.abs() <= 180;

  @override
  void dispose() {
    _disposed = true;
    controller.dispose();
    super.dispose();
  }
}

/// Selection is keyed by venue and calculation, independently of search status.
typedef MeetupPlaceSelection = ({String placeId, String calculationId});

class MeetupMapSelection extends ValueNotifier<MeetupPlaceSelection?> {
  MeetupMapSelection() : super(null);

  void select(MeetupRecommendation row) {
    if (row.discoveryBatchId case final batch?) {
      value = (placeId: row.place.id, calculationId: batch);
    }
  }

  void reconcile(List<MeetupRecommendation> rows) {
    final selected = value;
    if (selected != null &&
        !rows.any(
          (row) =>
              row.place.id == selected.placeId &&
              row.discoveryBatchId == selected.calculationId,
        )) {
      value = null;
    }
  }
}

/// Staggers only incoming markers. Existing points stay in the native source.
class MeetupPinEntrance extends ChangeNotifier {
  MeetupPinEntrance({this.highlightBest = false, this.stagger = false});

  final bool highlightBest;
  final bool stagger;
  final _shown = <String>{};
  final _recent = <String>{};
  final _entranceFrames = ValueNotifier<Map<String, double>>(const {});
  ValueListenable<Map<String, double>> get entranceFrames => _entranceFrames;
  final _clock = Stopwatch()..start();
  final _birthdays = <String, int>{};
  Map<String, Place> _places = const {};
  List<Place> visible = const [];
  List<Place> highlighted = const [];
  Timer? _entrance, _highlight, _frames;
  bool _reduceMotion = false;

  void setReducedMotion(bool value) {
    if (_reduceMotion == value) return;
    _reduceMotion = value;
    if (value) {
      _entrance?.cancel();
      _entrance = null;
      _birthdays.clear();
      _paintFrame();
      _reveal(_places.keys.where((id) => !_shown.contains(id)));
    }
  }

  void update(
    List<MeetupRecommendation> rows, {
    Duration initialDelay = Duration.zero,
  }) {
    final places = {
      for (final row in rows)
        if (YallaMapMarkers.validPoint(row.place.toOutingPlace()))
          row.place.id: row.place.toOutingPlace(),
    };
    if (setEquals(places.keys.toSet(), _places.keys.toSet()) &&
        places.entries.every((entry) => entry.value == _places[entry.key])) {
      return;
    }
    _places = places;
    _shown.removeWhere((id) => !places.containsKey(id));
    _recent.removeWhere((id) => !places.containsKey(id));
    _birthdays.removeWhere((id, _) => !places.containsKey(id));
    if (stagger) _paintFrame();
    _entrance?.cancel();
    _entrance = null;
    if (stagger && !_reduceMotion && initialDelay > Duration.zero) {
      _reveal(const []);
      _entrance = Timer(initialDelay, _step);
    } else {
      _step();
    }
  }

  void _step() {
    _entrance = null;
    final next = _places.keys.where((id) => !_shown.contains(id)).toList();
    final count = _reduceMotion || next.length < 2
        ? next.length
        : (stagger ? 1 : (next.length - 1).clamp(1, 4));
    _reveal(next.take(count));
    if (count < next.length) {
      _entrance = Timer(
        stagger ? const Duration(milliseconds: 156) : AppMotion.press,
        _step,
      );
    }
  }

  void _reveal(Iterable<String> ids) {
    if (ids.isNotEmpty) {
      _shown.addAll(ids);
      if (stagger && !_reduceMotion) {
        final now = _clock.elapsedMilliseconds;
        for (final id in ids) {
          _birthdays[id] = now;
        }
        _paintFrame();
      }
      if (!stagger || !highlightBest) {
        _recent.addAll(ids);
        _highlight?.cancel();
        _highlight = Timer(const Duration(seconds: 4), () {
          _recent.clear();
          highlighted = const [];
          notifyListeners();
        });
      }
    }
    visible = List.unmodifiable(
      _places.values.where((place) => _shown.contains(place.id)),
    );
    highlighted = List.unmodifiable(
      highlightBest
          ? visible.take(1)
          : visible.where((place) => _recent.contains(place.id)),
    );
    notifyListeners();
  }

  void _paintFrame() {
    final now = _clock.elapsedMilliseconds;
    const animationTime = 390;
    _birthdays.removeWhere((id, started) => now - started >= animationTime);
    if (_birthdays.isEmpty) {
      _frames?.cancel();
      _frames = null;
      _entranceFrames.value = const {};
      return;
    }
    _entranceFrames.value = {
      for (final entry in _birthdays.entries)
        entry.key: (now - entry.value) / animationTime,
    };
    _frames ??= Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => _paintFrame(),
    );
  }

  @override
  void dispose() {
    _entrance?.cancel();
    _highlight?.cancel();
    _frames?.cancel();
    _clock.stop();
    _entranceFrames.dispose();
    super.dispose();
  }
}
