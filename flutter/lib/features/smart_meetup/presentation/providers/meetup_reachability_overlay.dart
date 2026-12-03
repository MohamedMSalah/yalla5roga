import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_reachability.dart';
import '../../domain/entities/meetup_session.dart';
import 'meetup_search_provider.dart';

class MeetupReachabilityOverlay extends ValueNotifier<ReachabilityMapFrame?> {
  MeetupReachabilityOverlay() : super(null);

  static const _colors = [
    '#9460F2',
    '#168CC5',
    '#00A37A',
    '#DF7740',
    '#E45893',
    '#647BDE',
  ];
  static const ReachabilityMapFrame _empty = (regions: [], roads: []);

  static Map<String, String> colorsFor(
    MeetupSession? session,
    String? account,
  ) {
    final guests =
        session?.standaloneParticipants.where((person) => !person.isOwner) ??
        const [];
    return {
      ?account: _colors.first,
      for (final (index, guest) in guests.indexed)
        guest.id: _colors[(index + 1) % _colors.length],
    };
  }

  (String, String, int)? _batch;
  MeetupDiscovery? _requestedSnapshot;
  MeetupDiscoveryStage? _requestedStage;
  Completer<void>? _request;
  Timer? _animation, _expiry;
  List<MeetupReachableContour> _contours = const [];
  List<MeetupRoadNetwork> _networks = const [];
  ReachableGeometry? _finalShared;
  Map<String, String> _participantColors = const {};
  int _shownStep = 0;
  int _roadStep = 1;
  int _maximumSlot = 0;
  bool _reduced = false;
  bool _expired = false;
  bool _requestedRoads = false;

  void setReducedMotion(bool reduced, MeetupSearchProvider search) {
    if (_reduced == reduced) return;
    _reduced = reduced;
    _render();
    synchronize(search);
  }

  void synchronize(MeetupSearchProvider search) {
    final current = search.search;
    final account = search.account;
    if (!search.active ||
        !search.inputsVerified ||
        search.offline ||
        search.staleSearch ||
        search.failure != null ||
        current == null ||
        account == null ||
        current.status.ended ||
        current.status == MeetupSearchStatus.cancelled ||
        current.status == MeetupSearchStatus.failed ||
        current.status == MeetupSearchStatus.temporaryRoutingFailure) {
      clear();
      return;
    }
    final batch = (
      current.id,
      current.latestBatchId,
      current.batchInputVersion,
    );
    if (_batch != batch) {
      clear();
      _batch = batch;
      _participantColors = colorsFor(search.session, account);
      _maximumSlot = _participantColors.length - 1;
    }
    if (_expired) return;
    final result = search.currentResults;
    if (!search.running &&
        result?.latestBatchId == current.latestBatchId &&
        result?.sharedGeometry != _finalShared) {
      _finalShared = result?.sharedGeometry;
      _render();
    }
    final stage = search.stage;
    final mightHaveGeometry =
        !search.running ||
        stage == MeetupDiscoveryStage.calculatingReachability ||
        stage == MeetupDiscoveryStage.geometryReady ||
        stage == MeetupDiscoveryStage.candidatesSelected ||
        stage == MeetupDiscoveryStage.routingStarted ||
        stage == MeetupDiscoveryStage.routingProgress ||
        stage == MeetupDiscoveryStage.ranking;
    if (!mightHaveGeometry ||
        _request != null ||
        (identical(current, _requestedSnapshot) && stage == _requestedStage)) {
      return;
    }
    _requestedSnapshot = current;
    _requestedStage = stage;
    final request = _request = Completer<void>();
    unawaited(_load(search, account, batch, request));
  }

  Future<void> _load(
    MeetupSearchProvider search,
    String account,
    (String, String, int) batch,
    Completer<void> request,
  ) async {
    final includeNetworks = !_requestedRoads;
    _requestedRoads = true;
    final response = await search.repository.searchExpansion(
      account,
      search.id,
      batch.$1,
      batch.$2,
      cancelled: request.future,
      includeNetworks: includeNetworks,
    );
    if (!identical(_request, request)) return;
    _request = null;
    request.complete();
    response.fold(
      (failure) {
        if (const {401, 403, 404}.contains(failure.statusCode)) {
          clear(keepBatch: true);
          _expired = true;
          unawaited(search.recheckInputs());
          return;
        }
        if (!search.running &&
            _networks.isEmpty &&
            _contours.isEmpty &&
            _finalShared == null) {
          value = _empty;
        }
      },
      (expansion) {
        _contours = expansion.contours;
        if (expansion.networks.isNotEmpty) {
          _networks = expansion.networks
              .where((network) => network.slot <= _maximumSlot)
              .toList();
        }
        _render();
      },
    );
    synchronize(search);
  }

  void _render() {
    _animation?.cancel();
    if (_expired) return;
    if (_networks.isNotEmpty) {
      final count = _networks.fold(
        0,
        (previous, network) => network.batches.length > previous
            ? network.batches.length
            : previous,
      );
      _show(
        regions: [
          if (_finalShared case final shared?)
            (coordinates: shared, color: _colors.first, shared: true),
        ],
        roads: _roads(_reduced ? count : _roadStep),
      );
      if (!_reduced && _roadStep < count) {
        _animation = Timer(AppMotion.press, () {
          _roadStep++;
          _render();
        });
      }
      return;
    }
    if (_finalShared case final shared?) {
      _show(
        regions: [(coordinates: shared, color: _colors.first, shared: true)],
      );
      return;
    }
    if (_contours.isEmpty) {
      if (_requestedSnapshot != null) value = _empty;
      return;
    }
    final contour = _reduced
        ? _contours.last
        : _contours.firstWhere(
            (region) => region.step >= _shownStep,
            orElse: () => _contours.last,
          );
    _shownStep = contour.step;
    _show(
      regions: [
        for (final region in contour.participantRegions)
          if (_participantColors[region.participantId] case final color?)
            (coordinates: region.geometry, color: color, shared: false),
        if (contour.sharedGeometry case final shared?)
          (coordinates: shared, color: _colors.first, shared: true),
      ],
    );
    if (!_reduced && _shownStep < _contours.last.step) {
      _animation = Timer(AppMotion.standard, () {
        _shownStep++;
        _render();
      });
    }
  }

  List<ReachableMapRoad> _roads(int steps) {
    final edges = <int, (int, ReachableMapRoad)>{};
    for (final network in _networks) {
      for (final (index, batch) in network.batches.take(steps).indexed) {
        for (final edge in batch) {
          final previous = edges[edge.id];
          if (previous == null) {
            edges[edge.id] = (
              network.slot,
              (
                coordinates: edge.coordinates,
                color: _colors[network.slot],
                shared: false,
                leading: !_reduced && index == steps - 1,
              ),
            );
          } else if (previous.$1 != network.slot) {
            edges[edge.id] = (
              previous.$1,
              (
                coordinates: previous.$2.coordinates,
                color: previous.$2.color,
                shared: true,
                leading: false,
              ),
            );
          }
        }
      }
    }
    return [for (final edge in edges.values) edge.$2];
  }

  void _show({
    required List<ReachableMapRegion> regions,
    List<ReachableMapRoad> roads = const [],
  }) {
    value = (
      regions: List.unmodifiable(regions),
      roads: List.unmodifiable(roads),
    );
    if (regions.isEmpty && roads.isEmpty) return;
    _expiry ??= Timer(const Duration(minutes: 5), () {
      clear(keepBatch: true);
      _expired = true;
    });
  }

  void clear({bool keepBatch = false}) {
    _request?.complete();
    _request = null;
    _animation?.cancel();
    _expiry?.cancel();
    _expiry = null;
    if (!keepBatch) _batch = null;
    _requestedSnapshot = null;
    _requestedStage = null;
    _contours = const [];
    _networks = const [];
    _finalShared = null;
    _shownStep = 0;
    _roadStep = 1;
    _requestedRoads = false;
    _expired = false;
    value = null;
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }
}
