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
    this.manualStart = false,
    bool recoverResultsOnOpen = true,
  }) : _searchPreferences = searchPreferences,
       _startFresh = !manualStart && searchPreferences != null,
       _startOnOpen = !manualStart,
       _ignorePreviousResults = manualStart && !recoverResultsOnOpen,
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
  final bool manualStart;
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
  bool _startOnOpen;
  bool _startFresh;
  bool _ignorePreviousResults;
  MeetupPreferences? _searchPreferences;
  bool _working = false;
  int _generation = 0;
  int _verificationRevision = 0;
  int _minimumVersion;
  Timer? _poll, _expiry;
  SmartMeetupRealtimeSubscription? _subscription;
  MeetupSearchCommand? _retryCommand, _queuedCommand;
  MeetupSearchCommand? _submission;
  bool _cancelPendingSubmission = false;
  String? _loadedBatch;
  MeetupDiscoveryStage? _realtimeStage;
  int _realtimeRevision = 0;
  static const _pageSize = 10;
  int _visibleLimit = _pageSize;

  bool get running =>
      !staleSearch && search?.status == MeetupSearchStatus.running;
  bool get active => _active;
  MeetupDiscoveryStage? get stage =>
      manualStart && _awaitingBatch ? null : _realtimeStage ?? search?.stage;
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
  bool get atLimit =>
      !staleSearch &&
      ((search?.atLimit ?? false) ||
          (manualStart &&
              (search?.resultCount ?? 0) >= MeetupDiscovery.resultLimit));
  bool get hasRankedPage =>
      !manualStart &&
      (currentResults?.recommendations.length ?? 0) >
          _recommendations.value.length;
  bool get canStart =>
      manualStart &&
      _active &&
      inputsVerified &&
      !offline &&
      !_working &&
      !running &&
      (_session?.readiness?.usable ?? 0) > 0;
  bool get canContinue {
    if (!inputsVerified || busy || offline || running) return false;
    final current = search;
    if (manualStart) {
      return !_working &&
          current != null &&
          !staleSearch &&
          !current.status.ended &&
          !atLimit &&
          current.status != MeetupSearchStatus.exhausted;
    }
    return hasRankedPage ||
        staleSearch ||
        (!atLimit && current?.status != MeetupSearchStatus.exhausted);
  }

  bool get cancelling =>
      _cancelPendingSubmission || _submission is CancelMeetupSearch;
  bool get _awaitingBatch =>
      _submission != null && _submission is! CancelMeetupSearch;
  bool get canCancel =>
      authorized &&
      !offline &&
      !cancelling &&
      search?.canManage != false &&
      ((manualStart && _awaitingBatch) || (!busy && running));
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
    _requireVerification();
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
          _requireVerification();
          _results = null;
          notifyListeners();
          _queueRead();
        }
      },
    );
    _queueRead();
  }

  void setOffline(bool value) {
    if (_disposed || offline == value) return;
    offline = value;
    // Revocation can happen while the socket is disconnected.
    _requireVerification();
    if (offline) {
      _poll?.cancel();
    } else {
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
    if (_disposed || event.sessionId != id) return;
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
        if (event.discoveryStage == 'batch_results_ready' &&
            (search == null || event.searchId == search?.id)) {
          _queueRead();
        } else if (event.searchId == search?.id &&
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
    _needsSession = true;
    _sessionVerified = false;
    _retryCommand = _queuedCommand = null;
    _clearSearch();
    notifyListeners();
    _queueRead();
  }

  void _clearSearch() {
    search = null;
    _loadedBatch = null;
    _results = null;
    _realtimeStage = null;
    _needsResults = true;
    _visibleLimit = _pageSize;
    _recommendations.value = const [];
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

  void _requireVerification() {
    _verificationRevision++;
    _sessionVerified = false;
    _needsSession = _needsResults = true;
  }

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
    final verificationRevision = _verificationRevision;
    try {
      if (_needsSession) {
        final response = await sessions.refresh(account!, id);
        if (!_valid(generation) ||
            (manualStart && verificationRevision != _verificationRevision)) {
          return;
        }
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
      if (manualStart && verificationRevision != _verificationRevision) return;
      final realtimeRevision = _realtimeRevision;
      final viewed = search;
      final shared =
          viewed != null &&
          !viewed.canManage &&
          !viewed.status.ended &&
          !staleSearch;
      final response = shared
          ? await repository.searchResults(account!, id, viewed.id)
          : await repository.currentSearch(account!, id);
      if (!_valid(generation) ||
          (manualStart && verificationRevision != _verificationRevision)) {
        return;
      }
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
      if (_ignorePreviousResults) {
        if (current.canManage && current.status != MeetupSearchStatus.running) {
          failure = null;
          return;
        }
        _ignorePreviousResults = false;
      }
      if (!_apply(current, realtimeRevision)) return;
      _startOnOpen = false;
      notifyListeners();
      if (shared) {
        _acceptResults(current);
      } else if (_needsResults ||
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
        _acceptResults(result);
      },
    );
  }

  void _acceptResults(MeetupDiscovery result) {
    if (result.status.ended || staleSearch) return;
    _results = result;
    _showRankedPage(result);
    _loadedBatch = running ? null : result.latestBatchId;
    _needsResults = false;
  }

  void _showRankedPage(MeetupDiscovery result) {
    final rows = result.recommendations;
    final limit = manualStart ? MeetupDiscovery.resultLimit : _visibleLimit;
    _recommendations.value = rows.length <= limit
        ? rows
        : List.unmodifiable(rows.take(limit));
  }

  Future<void> _submit(MeetupSearchCommand command, int generation) async {
    busy = true;
    failure = null;
    _submission = command;
    if (manualStart && command is RestartMeetupSearch) _clearSearch();
    notifyListeners();
    final realtimeRevision = _realtimeRevision;
    var response = await repository.submitSearch(account!, id, command);
    if (_cancelPendingSubmission && !_blocked && generation == _generation) {
      final accepted = response.fold((_) => null, (value) => value);
      if (accepted != null &&
          accepted.canManage &&
          accepted.status == MeetupSearchStatus.running &&
          accepted.batchId == accepted.latestBatchId &&
          accepted.inputVersion == _minimumVersion &&
          accepted.batchInputVersion == _minimumVersion) {
        // The reservation identifies the exact batch, including after route
        // disposal. A replay from an older batch must never cancel its successor.
        if (!_disposed) _apply(accepted, realtimeRevision);
        command = MeetupSearchCommand.cancel(accepted.id, accepted.batchId);
        _submission = command;
        response = await repository.submitSearch(account!, id, command);
      }
    }
    final cancelledBeforeAcceptance =
        _cancelPendingSubmission && command is! CancelMeetupSearch;
    _cancelPendingSubmission = false;
    _submission = null;
    if (!_valid(generation)) return;
    await response.fold<Future<void>>(
      (error) async {
        _publishFailure(error);
        if (_blocked) return;
        if (error.statusCode == 409 || cancelledBeforeAcceptance) {
          // Reconcile uncertain reservations without replaying a cancelled start.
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
    if (_disposed || !authorized || offline || busy || account == null) return;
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
    if (!manualStart && current != null && !current.status.ended) {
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
    if (manualStart && _awaitingBatch) {
      _cancelPendingSubmission = true;
      notifyListeners();
      return;
    }
    if (search case final current?) {
      _run(MeetupSearchCommand.cancel(current.id, current.latestBatchId));
    }
  }

  void start(MeetupPreferences preferences) {
    if (!canStart) return;
    _searchPreferences = preferences.copyWith(
      categoryIds: Set.unmodifiable(preferences.categoryIds),
      budgetLevels: Set.unmodifiable(preferences.budgetLevels),
    );
    _ignorePreviousResults = false;
    _retryCommand = null;
    _run(_newSearch());
  }

  void restart() {
    if (manualStart) return;
    _run(
      _searchPreferences != null
          ? _newSearch()
          : MeetupSearchCommand.restart(
              _key(),
              null,
              areaIds: staleSearch ? const {} : (search?.areaIds ?? const {}),
            ),
    );
  }

  void changeSearchPreferences(MeetupPreferences preferences) {
    if (manualStart || !authorized || running || busy || offline) return;
    _searchPreferences = preferences;
    if (!inputsVerified || !_active) {
      _startFresh = _needsSession = true;
      _queueRead();
      return;
    }
    _run(_newSearch());
  }

  Future<void> recheckInputs() async {
    if (manualStart) {
      final wasVerified = _sessionVerified;
      _requireVerification();
      if (wasVerified) notifyListeners();
    } else {
      _needsSession = _needsResults = true;
    }
    _queueRead();
  }

  void changeFilters(MeetupPreferences? preferences, Set<String> areaIds) {
    if (manualStart || !inputsVerified || running) return;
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

  void _cancelOnExit() {
    if (!manualStart ||
        !authorized ||
        cancelling ||
        account == null ||
        search?.canManage == false) {
      return;
    }
    if (_awaitingBatch) {
      _cancelPendingSubmission = true;
    } else if (search case final current? when running) {
      unawaited(
        repository.submitSearch(
          account!,
          id,
          MeetupSearchCommand.cancel(current.id, current.latestBatchId),
        ),
      );
    }
  }

  @override
  void dispose() {
    _cancelOnExit();
    _disposed = true;
    _expiry?.cancel();
    _poll?.cancel();
    _subscription?.dispose();
    _recommendations.dispose();
    super.dispose();
  }
}
