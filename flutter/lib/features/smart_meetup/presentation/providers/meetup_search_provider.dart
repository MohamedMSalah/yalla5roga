import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_results.dart';
import '../../domain/entities/meetup_session.dart';
import '../../domain/entities/smart_meetup_realtime_event.dart';
import '../../domain/repositories/meetup_discovery_repository.dart';
import '../../domain/repositories/smart_meetup_repository.dart';
import '../../domain/smart_meetup_realtime.dart';

class MeetupSearchProvider extends ChangeNotifier {
  MeetupSearchProvider({
    required this.repository,
    required this.sessions,
    required this.realtime,
    required this.account,
    required MeetupSession initial,
    MeetupPreferences? searchPreferences,
  }) : _searchPreferences = searchPreferences,
       _startFresh = searchPreferences != null,
       _session = initial,
       id = initial.id,
       _minimumVersion = initial.inputVersion {
    _scheduleExpiry();
  }

  final MeetupDiscoveryRepository repository;
  final SmartMeetupRepository sessions;
  final SmartMeetupRealtime realtime;
  final String? account;
  final String id;
  final _recommendations = ValueNotifier<List<MeetupRecommendation>>(const []);
  final _random = Random.secure();
  ValueListenable<List<MeetupRecommendation>> get recommendations =>
      _recommendations;

  MeetupSession? _session;
  MeetupSession? get session => _session;
  MeetupDiscovery? search;
  MeetupDiscovery? _results;
  Failure? failure;
  Failure? validationFailure;
  bool busy = false;
  bool offline = false;
  bool _active = false;
  bool _disposed = false;
  bool _blocked = false;
  bool _needsSession = true;
  bool _sessionVerified = false;
  bool _needsResults = true;
  bool _reconcileAfterWork = false;
  bool _startOnOpen = true;
  bool _startFresh;
  MeetupPreferences? _searchPreferences;
  bool _working = false;
  int _generation = 0;
  int _minimumVersion;
  Timer? _poll, _expiry;
  SmartMeetupRealtimeSubscription? _subscription;
  MeetupSearchCommand? _retryCommand, _queuedCommand;
  String? _loadedBatch;
  MeetupDiscoveryStage? _realtimeStage;
  int _realtimeRevision = 0;
  static const _pageSize = 10;
  int _visibleLimit = _pageSize;

  bool get running =>
      !staleSearch && search?.status == MeetupSearchStatus.running;
  bool get active => _active;
  MeetupDiscoveryStage? get stage => _realtimeStage ?? search?.stage;
  bool get authorized =>
      !_blocked && _session?.status == MeetupSessionStatus.active;
  bool get staleSearch =>
      search != null &&
      (search!.inputVersion < _minimumVersion ||
          search!.batchInputVersion < _minimumVersion ||
          search!.status == MeetupSearchStatus.superseded);
  MeetupDiscovery? get currentResults =>
      !staleSearch &&
          search != null &&
          search!.id == _results?.id &&
          search!.inputVersion == _results?.inputVersion
      ? _results
      : null;
  bool get atLimit => !staleSearch && (search?.atLimit ?? false);
  bool get hasRankedPage =>
      (currentResults?.recommendations.length ?? 0) >
      _recommendations.value.length;
  bool get canContinue =>
      inputsVerified &&
      !busy &&
      !offline &&
      !running &&
      (hasRankedPage ||
          staleSearch ||
          (!atLimit && search?.status != MeetupSearchStatus.exhausted));
  bool get canCancel => authorized && !busy && !offline && running;
  bool get inputsVerified => authorized && _sessionVerified;
  bool get canUsePlaces => !offline && inputsVerified && !staleSearch;
  bool get needsNewSearch =>
      inputsVerified &&
      !offline &&
      !_working &&
      !_startFresh &&
      !_startOnOpen &&
      search == null &&
      failure == null;

  void setActive(bool active) {
    if (_disposed || active == _active) return;
    _active = active;
    if (!active) {
      _poll?.cancel();
      _subscription?.dispose();
      _subscription = null;
      return;
    }
    if (account == null || !authorized) return;
    _sessionVerified = false;
    _results = null;
    _subscription = realtime.subscribe(
      account!,
      id,
      onChange: _onChange,
      onJoined: (version, reconnect) {
        if (version != null && version > _minimumVersion) {
          _invalidate(version);
        }
        if (reconnect) {
          _sessionVerified = false;
          _results = null;
          _needsSession = _needsResults = true;
          notifyListeners();
          _queueRead();
        }
      },
    );
    _needsSession = _needsResults = true;
    _queueRead();
  }

  void setOffline(bool value) {
    if (_disposed || offline == value) return;
    offline = value;
    if (offline) {
      _poll?.cancel();
      // Revocation can happen while the socket is disconnected.
      _sessionVerified = false;
    } else {
      _needsSession = _needsResults = true;
      _queueRead();
    }
    notifyListeners();
  }

  void accountChanged(String? value) {
    if (value != account) {
      _close(const AuthFailure('Account changed', 'session_changed', 401));
    }
  }

  void _onChange(SmartMeetupRealtimeEvent event) {
    if (event.sessionId != id) return;
    final version = event.inputVersion;
    if (version != null && version < _minimumVersion) return;
    switch (event.change) {
      case SmartMeetupChange.subscriptionRevoked:
        _close(const AuthFailure('Meetup access revoked', 'forbidden', 403));
      case SmartMeetupChange.sessionUpdated:
        _closeSession(MeetupSessionStatus.cancelled);
      case SmartMeetupChange.sessionExpired:
        _closeSession(MeetupSessionStatus.expired);
      case SmartMeetupChange.discovery:
        if (event.searchId == search?.id &&
            event.batchId == search?.latestBatchId &&
            version == search?.batchInputVersion) {
          final update = MeetupDiscoveryStage.fromWire(event.discoveryStage);
          if (update == null) {
            _queueRead();
          } else if (running && update != stage) {
            _realtimeStage = update;
            _realtimeRevision++;
            notifyListeners();
          }
        }
      case SmartMeetupChange.readinessChanged:
      case SmartMeetupChange.preferencesChanged:
      case SmartMeetupChange.resultsInvalidated:
      case SmartMeetupChange.calculationCompleted:
        if (version != null && version > _minimumVersion) {
          _invalidate(version);
        } else if (event.change == SmartMeetupChange.resultsInvalidated) {
          _needsResults = true;
          _queueRead();
        }
    }
  }

  void _invalidate(int version) {
    _minimumVersion = version;
    _generation++;
    _needsSession = _needsResults = true;
    _sessionVerified = false;
    _retryCommand = _queuedCommand = null;
    _loadedBatch = null;
    _results = null;
    _realtimeStage = null;
    search = null;
    _visibleLimit = _pageSize;
    _recommendations.value = const [];
    notifyListeners();
    _queueRead();
  }

  void _queueRead([Duration delay = Duration.zero]) {
    if (!_active || _disposed || _blocked || offline) return;
    if (_working) {
      if (delay == Duration.zero) _reconcileAfterWork = true;
      return;
    }
    _poll?.cancel();
    _poll = Timer(delay, () => unawaited(_reconcile()));
  }

  bool _valid(int generation) =>
      !_disposed && !_blocked && generation == _generation;

  void _publishFailure(Failure value) {
    if (value is AuthFailure ||
        value.statusCode == 401 ||
        value.statusCode == 403) {
      _close(value);
    } else {
      failure = value;
    }
  }

  Future<void> _reconcile() async {
    if (_working || !_active || !authorized || offline || account == null) {
      return;
    }
    _working = true;
    final generation = _generation;
    try {
      if (_needsSession) {
        final response = await sessions.refresh(account!, id);
        if (!_valid(generation)) return;
        final verified = response.fold((error) {
          if (error.statusCode == 404) {
            _close(error);
          } else {
            _publishFailure(error);
          }
          return null;
        }, (value) => value);
        if (verified == null || verified.inputVersion < _minimumVersion) return;
        if (verified.inputVersion != _session?.inputVersion) {
          search = null;
          _loadedBatch = null;
          _results = null;
          _retryCommand = null;
          _recommendations.value = const [];
        }
        _session = verified;
        _minimumVersion = verified.inputVersion;
        _needsSession = false;
        _sessionVerified = true;
        _scheduleExpiry();
        if (!authorized) {
          _closeSession(verified.status);
          return;
        }
        notifyListeners();
      }
      if (_startFresh && _active && inputsVerified && !offline) {
        _startFresh = _startOnOpen = false;
        await _submit(_newSearch(), generation);
        return;
      }
      final realtimeRevision = _realtimeRevision;
      final response = await repository.currentSearch(account!, id);
      if (!_valid(generation)) return;
      final current = response.fold((error) {
        if (error.statusCode == 404) {
          search = null;
          _loadedBatch = null;
          _results = null;
          _recommendations.value = const [];
          failure = null;
        } else {
          _publishFailure(error);
        }
        return null;
      }, (value) => value);
      if (current == null) {
        if (_startOnOpen && _active && failure == null && inputsVerified) {
          _startOnOpen = false;
          await _submit(
            _searchPreferences == null
                ? MeetupSearchCommand.start(_key())
                : _newSearch(),
            generation,
          );
        }
        return;
      }
      if (!_apply(current, realtimeRevision)) return;
      _startOnOpen = false;
      notifyListeners();
      if (_needsResults ||
          (!running && _loadedBatch != current.latestBatchId)) {
        await _loadResults(current, generation);
      }
    } finally {
      _finishWork();
    }
  }

  bool _apply(MeetupDiscovery current, int realtimeRevision) {
    if (search?.latestBatchId != current.latestBatchId ||
        !running ||
        current.status != MeetupSearchStatus.running ||
        (realtimeRevision == _realtimeRevision &&
            current.stage != search?.stage)) {
      _realtimeStage = null;
    }
    if (current.inputVersion > _minimumVersion) {
      _invalidate(current.inputVersion);
      return false;
    }
    if (current.inputVersion < _minimumVersion ||
        current.batchInputVersion < _minimumVersion) {
      search = current;
      failure = null;
      _results = null;
      _recommendations.value = const [];
      _needsResults = false;
      notifyListeners();
      return false;
    }
    if (search?.id != current.id || current.status.ended) {
      _visibleLimit = _pageSize;
      _recommendations.value = const [];
      _results = null;
      _loadedBatch = null;
      _needsResults = true;
    }
    search = current;
    failure = null;
    return true;
  }

  Future<void> _loadResults(MeetupDiscovery current, int generation) async {
    if (current.status.ended) return;
    final realtimeRevision = _realtimeRevision;
    final response = await repository.searchResults(account!, id, current.id);
    if (!_valid(generation)) return;
    response.fold(
      (error) {
        if (error.statusCode == 404) {
          _results = null;
          _loadedBatch = null;
          _recommendations.value = const [];
          _needsResults = true;
        }
        _publishFailure(error);
      },
      (result) {
        if (!_apply(result, realtimeRevision)) return;
        if (result.status.ended || staleSearch) return;
        _results = result;
        _showRankedPage(result);
        _loadedBatch = running ? null : result.latestBatchId;
        _needsResults = false;
      },
    );
  }

  void _showRankedPage(MeetupDiscovery result) {
    final rows = result.recommendations;
    _recommendations.value = rows.length <= _visibleLimit
        ? rows
        : List.unmodifiable(rows.take(_visibleLimit));
  }

  Future<void> _submit(MeetupSearchCommand command, int generation) async {
    busy = true;
    failure = null;
    notifyListeners();
    final realtimeRevision = _realtimeRevision;
    final response = await repository.submitSearch(account!, id, command);
    if (!_valid(generation)) return;
    await response.fold<Future<void>>(
      (error) async {
        _publishFailure(error);
        if (_blocked) return;
        if (error.statusCode == 409) {
          _retryCommand = null;
          _reconcileAfterWork = true;
        } else {
          _retryCommand = command;
        }
      },
      (current) async {
        _retryCommand = null;
        if (command is RestartMeetupSearch && command.preferences != null) {
          _needsSession = true;
          _reconcileAfterWork = true;
        }
        // Idempotent responses can describe a past batch. Recover its successor.
        if (current.batchId != current.latestBatchId) {
          _reconcileAfterWork = true;
          return;
        }
        if (!_apply(current, realtimeRevision)) return;
        // Publish the committed status before fetching results so actions remain
        // available for pins already on the map.
        busy = false;
        notifyListeners();
        if (!running) await _loadResults(current, generation);
      },
    );
  }

  void _finishWork() {
    _working = busy = false;
    if (_disposed || _blocked) return;
    if (_queuedCommand case final command?) {
      _queuedCommand = null;
      _run(command);
      return;
    }
    notifyListeners();
    if (_reconcileAfterWork) {
      _reconcileAfterWork = false;
      _queueRead();
    } else if (running && failure == null) {
      _queueRead(const Duration(seconds: 3));
    }
  }

  String _key() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  MeetupSearchCommand _newSearch() => MeetupSearchCommand.restart(
    _key(),
    null,
    searchPreferences: _searchPreferences,
  );

  void _run(MeetupSearchCommand command) {
    if (!authorized || offline || busy || account == null) return;
    if (_working) {
      _queuedCommand = command;
      busy = true;
      notifyListeners();
      return;
    }
    _poll?.cancel();
    _working = true;
    final generation = _generation;
    unawaited(
      _submit(command, generation).whenComplete(() {
        _finishWork();
      }),
    );
  }

  void more() {
    if (!canContinue) return;
    if (hasRankedPage) {
      _visibleLimit += _pageSize;
      _showRankedPage(currentResults!);
      notifyListeners();
      return;
    }
    final current = search;
    _startOnOpen = false;
    if (staleSearch) {
      restart();
      return;
    }
    if (current != null && !current.status.ended) {
      _visibleLimit = _recommendations.value.length + _pageSize;
    }
    _run(switch (current) {
      null =>
        _searchPreferences == null
            ? MeetupSearchCommand.start(_key())
            : _newSearch(),
      MeetupDiscovery(status: final status) when status.ended =>
        MeetupSearchCommand.restart(_key(), null, areaIds: current.areaIds),
      _ => MeetupSearchCommand.more(_key(), current.id, current.latestBatchId),
    });
  }

  void retry() {
    if (busy || offline || !authorized) return;
    if (_retryCommand case final command?) {
      _run(command);
    } else if (failure != null || _needsSession || _needsResults) {
      _queueRead();
    } else {
      more();
    }
  }

  void cancel() {
    if (!canCancel) return;
    if (search case final current?) {
      _run(MeetupSearchCommand.cancel(current.id, current.latestBatchId));
    }
  }

  void restart() => _run(
    _searchPreferences != null
        ? _newSearch()
        : MeetupSearchCommand.restart(
            _key(),
            null,
            areaIds: staleSearch ? const {} : (search?.areaIds ?? const {}),
          ),
  );

  void changeSearchPreferences(MeetupPreferences preferences) {
    if (!authorized || running || busy || offline) return;
    _searchPreferences = preferences;
    if (!inputsVerified || !_active) {
      _startFresh = _needsSession = true;
      _queueRead();
      return;
    }
    _run(_newSearch());
  }

  Future<void> recheckInputs() async {
    _needsSession = _needsResults = true;
    _queueRead();
  }

  void changeFilters(MeetupPreferences? preferences, Set<String> areaIds) {
    if (!inputsVerified || running) return;
    if (preferences != null && _session?.canManage != true) return;
    _run(MeetupSearchCommand.restart(_key(), preferences, areaIds: areaIds));
  }

  Future<MeetupResults?> validate(String calculationId, Set<String> ids) async {
    validationFailure = null;
    final current = search;
    if (!canUsePlaces || account == null || current == null) return null;
    final generation = _generation;
    final response = await sessions.results(
      account!,
      id,
      calculationId: calculationId,
    );
    if (!_valid(generation) || search?.id != current.id || !canUsePlaces) {
      return null;
    }
    return response.fold(
      (error) {
        validationFailure = error;
        if (error is AuthFailure ||
            error.statusCode == 401 ||
            error.statusCode == 403) {
          _close(error);
        }
        return null;
      },
      (value) {
        if (value.canConsume &&
            value.inputVersion == current.inputVersion &&
            value.calculation?.id == calculationId &&
            value.recommendations
                .map((row) => row.place.id)
                .toSet()
                .containsAll(ids)) {
          return value;
        }
        _needsResults = true;
        _queueRead();
        return null;
      },
    );
  }

  void _scheduleExpiry() {
    _expiry?.cancel();
    if (_session case MeetupSession(
      :final expiresAt,
      status: MeetupSessionStatus.active,
    )) {
      _expiry = Timer(expiresAt.difference(DateTime.now()), () {
        _closeSession(MeetupSessionStatus.expired);
      });
    }
  }

  void _closeSession(MeetupSessionStatus status) {
    _session = _session?.closed(status, _minimumVersion);
    _close(null, true);
  }

  void _close([Failure? reason, bool keepStatus = false]) {
    if (_disposed || _blocked) return;
    _blocked = true;
    _generation++;
    _expiry?.cancel();
    _poll?.cancel();
    _subscription?.dispose();
    _subscription = null;
    busy = false;
    search = null;
    _results = null;
    if (!keepStatus) _session = null;
    failure = reason;
    _recommendations.value = const [];
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    _poll?.cancel();
    _subscription?.dispose();
    _recommendations.dispose();
    super.dispose();
  }
}
