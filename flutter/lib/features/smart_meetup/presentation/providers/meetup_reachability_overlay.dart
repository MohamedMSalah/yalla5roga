import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_reachability.dart';
import '../../domain/entities/meetup_session.dart';
import 'meetup_search_provider.dart';

class MeetupReachabilityOverlay extends ValueNotifier<ReachabilityMapFrame?> {
  MeetupReachabilityOverlay({this.animateSearch = false}) : super(null);

  final bool animateSearch;
  static const _frameInterval = Duration(milliseconds: 33);
  static const _outlineTime = 390;
  static const _revealTime = 630;
  static const _activityFadeTime = 200;

  Timer? _ticker;
  final _clock = Stopwatch()..start();
  int _pulseStart = 0;
  int? _revealStart;
  int? _fadeStart;
  double _radius = 34;
  bool _reduced = false;
  bool _searching = false;
  MeetupDiscoveryStage? _stage;
  (String, String, int)? _resultKey;
  List<PersonalMapMarker> _origins = const [];
  Map<String, String> _originColors = const {};
  List<ReachableMapRegion> _regions = const [];
  List<_OutlinePath> _paths = const [];
  List<List<List<double>>> _rings = const [];

  Duration get pinDelay {
    final started = _revealStart ?? _fadeStart;
    if (started == null || _reduced) return Duration.zero;
    final duration = _revealStart == null ? _activityFadeTime : _revealTime;
    return Duration(
      milliseconds: math.max(
        0,
        duration - (_clock.elapsedMilliseconds - started),
      ),
    );
  }

  static const _colors = [
    '#9460F2',
    '#168CC5',
    '#00A37A',
    '#DF7740',
    '#E45893',
    '#647BDE',
  ];

  static Map<String, String> colorsFor(
    MeetupSession? session,
    String? account, {
    bool stableGroupColors = false,
  }) {
    final guests =
        session?.standaloneParticipants.where((person) => !person.isOwner) ??
        const [];
    return {
      ?account: _colors.first,
      for (final (index, _) in visibleGroupAreas(
        session,
        stable: stableGroupColors,
      ))
        'group-member-$index': stableGroupColors
            ? _memberColor(index)
            : _colors[(index + 1) % _colors.length],
      for (final (index, guest) in guests.indexed)
        guest.id: _colors[(index + 1) % _colors.length],
    };
  }

  static String _memberColor(int index) {
    if (index < _colors.length - 1) return _colors[index + 1];
    final color = HSLColor.fromAHSL(1, (index * 137.508) % 360, .76, .45);
    return '#${(color.toColor().toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
  }

  static Iterable<(int, MeetupParticipantReadiness)> visibleGroupAreas(
    MeetupSession? session, {
    bool stable = false,
  }) {
    final members =
        (session?.readiness?.participants ??
                const <MeetupParticipantReadiness>[])
            .where((member) => !member.isSelf);
    bool isVisible(MeetupParticipantReadiness member) =>
        member.ready &&
        member.visibleOrigin != null &&
        (member.visibility == MeetupOriginVisibility.approximate ||
            member.visibility == MeetupOriginVisibility.exact);
    return stable
        ? members.indexed.where((entry) => isVisible(entry.$2))
        : members.where(isVisible).indexed;
  }

  void setReducedMotion(bool value) {
    if (_reduced == value) return;
    _reduced = value;
    if (value) _stopReveal();
    _publish();
  }

  void clear() {
    _searching = false;
    _stage = null;
    _origins = const [];
    _originColors = const {};
    _resultKey = null;
    _stopReveal();
    _setGeometry(null);
    _publish();
  }

  void synchronize(
    MeetupSearchProvider search, {
    List<PersonalMapMarker> origins = const [],
    Map<String, String> colors = const {},
  }) {
    final authorized = search.active && search.canUsePlaces;
    final result = authorized && (animateSearch || !search.running)
        ? search.currentResults
        : null;
    final resultKey = result == null
        ? null
        : (result.id, result.batchId, result.batchInputVersion);
    final interrupted =
        !authorized ||
        search.cancelling ||
        search.failure != null ||
        search.search?.status == MeetupSearchStatus.cancelled;
    final searching =
        animateSearch && !interrupted && (search.running || search.busy);
    final stage = searching ? search.stage : null;
    if (_resultKey == resultKey &&
        _searching == searching &&
        (!searching || _stage == stage) &&
        (!interrupted || (_revealStart == null && _fadeStart == null)) &&
        identical(_origins, origins) &&
        identical(_originColors, colors)) {
      return;
    }
    _origins = origins;
    _originColors = colors;
    if (searching) _stage = stage;
    if (searching && !_searching) {
      _pulseStart = _clock.elapsedMilliseconds;
      _radius = 34;
      _fadeStart = null;
    }
    if (_resultKey != resultKey) {
      _resultKey = resultKey;
      _setGeometry(result?.sharedGeometry);
      if (animateSearch && !_reduced && _searching && result != null) {
        _fadeStart = _clock.elapsedMilliseconds;
      }
    }
    _searching = searching;
    if (interrupted) _stopReveal();
    _publish();
  }

  void _stopReveal() {
    _revealStart = null;
    _fadeStart = null;
    _paths = const [];
  }

  void _setGeometry(ReachableGeometry? geometry) {
    _regions = geometry == null
        ? const []
        : [(coordinates: geometry, color: _colors.first, shared: true)];
    _rings = geometry == null ? const [] : geometry.expand((p) => p).toList();
    _revealStart = animateSearch && !_reduced && _rings.isNotEmpty
        ? _clock.elapsedMilliseconds
        : null;
    _paths = _revealStart == null
        ? const []
        : [for (final ring in _rings) _OutlinePath(ring)];
  }

  void _publish() {
    final now = _clock.elapsedMilliseconds;
    final started = _revealStart;
    final elapsed = started == null ? _revealTime : now - started;
    if (elapsed >= _revealTime) {
      _revealStart = null;
      _paths = const [];
    }
    final trace = (elapsed / _outlineTime).clamp(0.0, 1.0);
    final fill = ((elapsed - _outlineTime) / (_revealTime - _outlineTime))
        .clamp(0.0, 1.0);
    final activePulses = !_reduced && _searching && _origins.isNotEmpty;
    final fadingSince = _fadeStart;
    final fadeDuration = started == null ? _activityFadeTime : _revealTime;
    final fade = fadingSince == null
        ? 0.0
        : (1 - (now - fadingSince) / fadeDuration).clamp(0.0, 1.0);
    if (fade == 0) _fadeStart = null;
    final pulses = activePulses || fade > 0.0
        ? _pulses(now, activePulses ? 1 : fade)
        : const <ReachabilityPulse>[];
    value = _regions.isEmpty && pulses.isEmpty
        ? null
        : (
            regions: _regions,
            roads: const [],
            sharedOutline: trace >= 1
                ? _rings
                : [for (final path in _paths) ?path.trace(trace)],
            sharedFill: _regions.isEmpty ? 0.0 : fill,
            pulses: pulses,
          );
    if (activePulses || _revealStart != null || _fadeStart != null) {
      _ticker ??= Timer.periodic(_frameInterval, (_) => _publish());
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  List<ReachabilityPulse> _pulses(int now, double fade) {
    final targetRadius = switch (_stage) {
      MeetupDiscoveryStage.expandingReachability => 54.0,
      MeetupDiscoveryStage.calculatingSharedRegion ||
      MeetupDiscoveryStage.candidatesSelected ||
      MeetupDiscoveryStage.ranking => 45.0,
      _ => 34.0,
    };
    _radius += (targetRadius - _radius) * .18;
    final phase = (now - _pulseStart) % 1600 / 1600;
    return [
      for (final marker in _origins)
        for (final progress in [phase, (phase + .5) % 1])
          (
            latitude: marker.point.latitude,
            longitude: marker.point.longitude,
            color: _originColors[marker.key] ?? _colors.first,
            radius: 13 + _radius * progress,
            opacity: (1 - progress) * .46 * fade,
          ),
    ];
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _clock.stop();
    super.dispose();
  }
}

/// A reveal follows every segment of the authorized outline in server order.
class _OutlinePath {
  _OutlinePath(this.points) {
    for (var index = 1; index < points.length; index++) {
      final dx = points[index][0] - points[index - 1][0];
      final dy = points[index][1] - points[index - 1][1];
      _lengths.add(_lengths.last + math.sqrt(dx * dx + dy * dy));
    }
  }

  final List<List<double>> points;
  final _lengths = <double>[0];

  List<List<double>>? trace(double progress) {
    final end = progress * _lengths.last;
    if (end <= 0) return null;
    final next = _lengths.indexWhere((length) => length >= end, 1);
    if (next < 0) return points;
    final fraction =
        (end - _lengths[next - 1]) / (_lengths[next] - _lengths[next - 1]);
    return [
      ...points.take(next),
      [
        for (var axis = 0; axis < 2; axis++)
          points[next - 1][axis] +
              (points[next][axis] - points[next - 1][axis]) * fraction,
      ],
    ];
  }
}
