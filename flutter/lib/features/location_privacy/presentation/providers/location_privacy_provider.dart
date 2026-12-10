import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';

import '../../domain/entities/group_location_privacy.dart';
import '../../domain/entities/location_privacy_settings.dart';
import '../../domain/repositories/location_privacy_repository.dart';

class LocationPrivacyProvider extends ChangeNotifier {
  LocationPrivacyProvider(
    this._repository,
    this._groupsRepository,
    this._account,
  );

  final LocationPrivacyRepository _repository;
  final GroupsRepository _groupsRepository;
  String? _account;
  int _session = 0;
  int get session => _session;
  bool matchesSession(int session) => _account != null && _session == session;

  LocationPrivacySettings? settings;
  List<GroupLocationPrivacy>? groups;
  Failure? settingsReadFailure;
  Failure? settingsWriteFailure;
  Failure? groupsReadFailure;
  Failure? groupsWriteFailure;
  bool isLoadingSettings = false;
  bool isSavingSettings = false;
  bool isLoadingGroups = false;
  String? savingGroupId;
  bool _settingsRequested = false;
  bool _groupsRequested = false;
  bool _replaying = false;
  bool _refreshRequested = false;
  int _groupRevision = 0;
  final _revalidatingGroupIds = <String>{};
  Future<void>? _pendingLoad;
  Map<String?, PendingLocationPrivacyChange> _pending = {};

  List<Group>? exclusionGroups;
  Set<String> _excludedGroupIds = const {};
  Failure? exclusionsReadFailure;
  Failure? exclusionsWriteFailure;
  bool isLoadingExclusions = false;
  bool isSavingExclusion = false;

  bool get mutating => isSavingSettings || savingGroupId != null || _replaying;
  bool get hasPendingPrivacy => _pending.isNotEmpty;
  bool groupPending(String groupId) => _pending.containsKey(groupId);

  LocationVisibility? get displayVisibility =>
      _restrict(settings?.visibility, _pending[null]?.visibility);

  GroupLocationPrivacy? groupById(String id) {
    for (final group in groups ?? const <GroupLocationPrivacy>[]) {
      if (group.groupId == id) return group;
    }
    return null;
  }

  LocationVisibility? displayGroupOverride(GroupLocationPrivacy group) {
    final pending = _pending[group.groupId]?.visibility;
    if (pending == null) return group.override;
    final effective = _restrict(group.override ?? displayVisibility, pending);
    return effective == pending ? pending : group.override;
  }

  LocationVisibility? groupVisibility(GroupLocationPrivacy group) =>
      displayGroupOverride(group) ?? displayVisibility;

  LocationVisibility? _restrict(
    LocationVisibility? current,
    LocationVisibility? pending,
  ) {
    if (pending == null) return current;
    return current == null || pending.isMoreRestrictiveThan(current)
        ? pending
        : current;
  }

  void bindAccount(String? account) {
    if (_account == account) return;
    _account = account;
    _session++;
    settings = null;
    groups = null;
    exclusionGroups = null;
    _excludedGroupIds = const {};
    settingsReadFailure = null;
    settingsWriteFailure = null;
    groupsReadFailure = null;
    groupsWriteFailure = null;
    exclusionsReadFailure = null;
    exclusionsWriteFailure = null;
    isLoadingSettings = false;
    isSavingSettings = false;
    isLoadingGroups = false;
    isLoadingExclusions = false;
    isSavingExclusion = false;
    savingGroupId = null;
    _settingsRequested = false;
    _groupsRequested = false;
    _replaying = false;
    _refreshRequested = false;
    _revalidatingGroupIds.clear();
    _pendingLoad = null;
    _pending = {};
    notifyListeners();
  }

  @override
  void dispose() {
    _session++;
    super.dispose();
  }

  Future<void> ensureSettings() =>
      settings == null ? refreshSettings() : Future.value();

  Future<bool?> readLocationSetupRequired() =>
      _repository.readLocationSetupRequired();

  Future<void> cacheLocationSetupRequired(bool value) =>
      _repository.cacheLocationSetupRequired(value);

  Future<void> ensureGroups() =>
      groups == null ? refreshGroups() : Future.value();

  Future<void> _hydratePending(int session) =>
      _pendingLoad ??= _repository.readPendingPrivacy().then((changes) {
        if (!matchesSession(session)) return;
        _pending = {
          for (final change in changes)
            if (change.visibility.isMoreRestrictiveThan(change.expected))
              change.groupId: change,
        };
        if (hasPendingPrivacy) notifyListeners();
      });

  Future<void> refreshSettings() async {
    final session = _session;
    if (!matchesSession(session) || isLoadingSettings || mutating) return;
    _settingsRequested = true;
    isLoadingSettings = true;
    settingsReadFailure = null;
    notifyListeners();
    await _hydratePending(session);
    if (!matchesSession(session)) return;
    if (settings == null) {
      final cached = await _repository.readCachedSettings();
      if (!matchesSession(session)) return;
      settings = cached;
      if (cached != null) notifyListeners();
    }
    final response = await _repository.getSettings();
    if (!matchesSession(session)) return;
    response.fold((failure) {
      settingsReadFailure = failure;
      if (_denied(failure)) _applySettings(null);
    }, _applySettings);
    isLoadingSettings = false;
    notifyListeners();
    _retryAfterLoad();
  }

  Future<void> refreshGroups() async {
    final session = _session;
    if (!matchesSession(session) || isLoadingGroups || mutating) return;
    _groupsRequested = true;
    final revision = _groupRevision;
    isLoadingGroups = true;
    groupsReadFailure = null;
    notifyListeners();
    await _hydratePending(session);
    if (!matchesSession(session)) return;
    if (groups == null) {
      final cached = await _repository.readCachedGroups();
      if (!matchesSession(session)) return;
      if (revision == _groupRevision && cached != null) {
        groups = List.unmodifiable(
          cached.where(
            (group) => !_revalidatingGroupIds.contains(group.groupId),
          ),
        );
        notifyListeners();
      }
    }
    final response = await _repository.getGroupPrivacy();
    if (!matchesSession(session)) return;
    if (revision == _groupRevision) {
      response.fold(
        (failure) {
          groupsReadFailure = failure;
          if (_denied(failure)) {
            groups = null;
            unawaited(_repository.cacheGroups(const []));
          }
        },
        (value) {
          _revalidatingGroupIds.clear();
          groups = value;
          unawaited(_repository.cacheGroups(value));
        },
      );
    }
    isLoadingGroups = false;
    notifyListeners();
    _retryAfterLoad();
  }

  bool _denied(Failure failure) =>
      failure is AuthFailure || [403, 404, 410].contains(failure.statusCode);

  Future<void> refreshLoaded() async {
    final session = _session;
    if (!matchesSession(session) ||
        (!_settingsRequested && !_groupsRequested)) {
      return;
    }
    if (mutating || isLoadingSettings || isLoadingGroups) {
      _refreshRequested = true;
      return;
    }
    await Future.wait([
      if (_settingsRequested) refreshSettings(),
      if (_groupsRequested) refreshGroups(),
    ]);
  }

  void _retryAfterLoad() {
    if (isLoadingSettings || isLoadingGroups) return;
    if (_refreshRequested) {
      _refreshRequested = false;
      unawaited(refreshLoaded());
    } else if (settingsReadFailure == null &&
        !_groupsRequested &&
        _pending.keys.any((groupId) => groupId != null)) {
      unawaited(refreshGroups());
    } else if (hasPendingPrivacy &&
        settingsReadFailure is! NetworkFailure &&
        groupsReadFailure is! NetworkFailure) {
      unawaited(_replayPending());
    }
  }

  void invalidateGroup(String groupId) {
    _groupRevision++;
    _revalidatingGroupIds.add(groupId);
    if (groups case final loaded?) {
      groups = List.unmodifiable(
        loaded.where((group) => group.groupId != groupId),
      );
      unawaited(_repository.cacheGroups(groups!));
    }
    if (isLoadingGroups) _refreshRequested = true;
    notifyListeners();
  }

  void forgetGroup(String groupId) {
    invalidateGroup(groupId);
    if (_pending.remove(groupId) != null) {
      unawaited(_repository.savePendingPrivacy(_pending.values.toList()));
      notifyListeners();
    }
  }

  Future<bool> updateVisibility(LocationVisibility visibility) async {
    final current = settings?.visibility;
    if (current == null || visibility == displayVisibility) return false;
    return _saveSettings(
      () => _repository.updateVisibility(visibility, expected: current),
      change: PendingLocationPrivacyChange(
        expected: current,
        visibility: visibility,
      ),
    );
  }

  Future<void> grantConsent(String version) async {
    final current = settings;
    if (current == null ||
        current.automaticUsageEnabled ||
        !current.canPresentConsent ||
        current.requiredPolicyVersion != version) {
      return;
    }
    await _saveSettings(() => _repository.grantConsent(version));
  }

  Future<void> withdrawConsent() => _saveSettings(_repository.withdrawConsent);

  Future<bool> _saveSettings(
    Future<Either<Failure, LocationPrivacySettings>> Function() save, {
    PendingLocationPrivacyChange? change,
  }) async {
    final session = _session;
    if (!matchesSession(session) ||
        isLoadingSettings ||
        mutating ||
        settings == null) {
      return false;
    }
    isSavingSettings = true;
    settingsWriteFailure = null;
    notifyListeners();
    final response = await save();
    if (!matchesSession(session)) return false;
    var accepted = false;
    await response.fold<Future<void>>(
      (failure) async {
        accepted =
            change != null &&
            failure is NetworkFailure &&
            change.visibility.isMoreRestrictiveThan(
              displayVisibility ?? change.expected,
            ) &&
            await _storeChange(session, change);
        if (matchesSession(session) && !accepted) {
          settingsWriteFailure = failure;
        }
      },
      (value) async {
        _applySettings(value);
        accepted = true;
        if (change != null) await _removePending(session, null);
      },
    );
    if (!matchesSession(session)) return false;
    isSavingSettings = false;
    notifyListeners();
    if (settingsWriteFailure?.statusCode == 409) {
      unawaited(refreshSettings());
    }
    _runDeferredRefresh();
    return accepted;
  }

  Future<bool> updateGroupPrivacy(
    String groupId,
    LocationVisibility? visibility,
  ) async {
    final session = _session;
    final group = groupById(groupId);
    final global = settings?.visibility;
    if (!matchesSession(session) ||
        group == null ||
        global == null ||
        isLoadingGroups ||
        isLoadingSettings ||
        mutating) {
      return false;
    }
    if (visibility == displayGroupOverride(group)) return true;
    final revision = _groupRevision;
    final expected = group.effective(global);
    savingGroupId = groupId;
    groupsWriteFailure = null;
    notifyListeners();
    final response = await _repository.updateGroupPrivacy(
      groupId,
      visibility,
      expected: expected,
    );
    if (!matchesSession(session)) return false;
    var accepted = false;
    if (revision == _groupRevision) {
      await response.fold<Future<void>>(
        (failure) async {
          accepted =
              visibility != null &&
              failure is NetworkFailure &&
              visibility.isMoreRestrictiveThan(
                groupVisibility(group) ?? expected,
              ) &&
              await _storeChange(
                session,
                PendingLocationPrivacyChange(
                  groupId: groupId,
                  expected: expected,
                  visibility: visibility,
                ),
              );
          if (!matchesSession(session)) return;
          if (!accepted) groupsWriteFailure = failure;
          if (_denied(failure)) forgetGroup(groupId);
        },
        (value) async {
          await _applyGroupOverride(groupId, value);
          if (!matchesSession(session)) return;
          await _removePending(session, groupId);
          accepted = true;
        },
      );
    }
    if (!matchesSession(session)) return false;
    savingGroupId = null;
    notifyListeners();
    if (groupsWriteFailure?.statusCode == 409) {
      unawaited(refreshGroups());
    }
    _runDeferredRefresh();
    return accepted;
  }

  Future<void> _applyGroupOverride(
    String groupId,
    LocationVisibility? override,
  ) async {
    final loaded = groups;
    if (loaded == null) return;
    groups = List.unmodifiable([
      for (final group in loaded)
        group.groupId == groupId ? group.withOverride(override) : group,
    ]);
    await _repository.cacheGroups(groups!);
  }

  void _applySettings(LocationPrivacySettings? value) {
    settings = value;
    unawaited(_repository.cacheSettings(value));
  }

  Future<bool> _storeChange(int session, PendingLocationPrivacyChange change) =>
      _savePending(session, {..._pending, change.groupId: change});

  Future<void> _removePending(int session, String? groupId) async {
    if (!_pending.containsKey(groupId)) return;
    await _savePending(session, {..._pending}..remove(groupId));
  }

  Future<bool> _savePending(
    int session,
    Map<String?, PendingLocationPrivacyChange> next,
  ) async {
    if (!matchesSession(session)) return false;
    final saved = await _repository.savePendingPrivacy(next.values.toList());
    if (!matchesSession(session) || !saved) return false;
    _pending = next;
    return true;
  }

  void _runDeferredRefresh() {
    if (!_refreshRequested || mutating) return;
    _refreshRequested = false;
    unawaited(refreshLoaded());
  }

  Future<void> _replayPending() async {
    final session = _session;
    if (mutating || !matchesSession(session) || !hasPendingPrivacy) return;
    final global = settings?.visibility;
    if (global == null) return;
    _replaying = true;
    notifyListeners();
    for (final pending in _pending.values.toList()) {
      if (!matchesSession(session)) return;
      final groupId = pending.groupId;
      Failure? failure;
      if (groupId == null) {
        final actual = settings!.visibility;
        if (pending.visibility.isMoreRestrictiveThan(actual)) {
          final result = await _repository.updateVisibility(
            pending.visibility,
            expected: actual,
          );
          if (!matchesSession(session)) return;
          result.fold((error) => failure = error, _applySettings);
        }
        if (failure == null) {
          settingsWriteFailure = null;
          await _removePending(session, null);
        }
      } else {
        final group = groupById(groupId);
        if (group == null) {
          if (groups != null &&
              groupsReadFailure == null &&
              !_revalidatingGroupIds.contains(groupId)) {
            await _removePending(session, groupId);
          }
          continue;
        }
        final actual = group.effective(settings!.visibility);
        if (pending.visibility.isMoreRestrictiveThan(actual)) {
          final result = await _repository.updateGroupPrivacy(
            groupId,
            pending.visibility,
            expected: actual,
          );
          if (!matchesSession(session)) return;
          await result.fold<Future<void>>(
            (error) async => failure = error,
            (value) => _applyGroupOverride(groupId, value),
          );
        }
        if (!matchesSession(session)) return;
        if (failure == null) {
          groupsWriteFailure = null;
          await _removePending(session, groupId);
        } else if (_denied(failure!)) {
          forgetGroup(groupId);
        }
      }
      if (!matchesSession(session)) return;
      if (failure is NetworkFailure) break;
      if (failure != null) {
        if (groupId == null) {
          settingsWriteFailure = failure;
        } else {
          groupsWriteFailure = failure;
        }
      }
    }
    if (!matchesSession(session)) return;
    _replaying = false;
    notifyListeners();
    _runDeferredRefresh();
  }

  bool isGroupExcluded(String groupId) => _excludedGroupIds.contains(groupId);

  Future<void> refreshExclusions() async {
    final session = _session;
    if (!matchesSession(session) || isLoadingExclusions || isSavingExclusion) {
      return;
    }
    isLoadingExclusions = true;
    exclusionsReadFailure = null;
    notifyListeners();
    final groupsRequest = _groupsRepository.getGroups();
    final exclusions = await _repository.getExcludedGroups();
    final memberships = await groupsRequest;
    if (!matchesSession(session)) return;
    memberships.fold(
      (failure) => exclusionsReadFailure = failure,
      (items) => exclusionGroups = List.unmodifiable(items),
    );
    exclusions.fold(
      (failure) => exclusionsReadFailure = failure,
      (ids) => _excludedGroupIds = ids,
    );
    if (exclusionsReadFailure != null) {
      exclusionGroups = null;
      _excludedGroupIds = const {};
    }
    isLoadingExclusions = false;
    notifyListeners();
  }

  Future<void> setGroupExcluded(String groupId, bool excluded) async {
    final session = _session;
    if (!matchesSession(session) ||
        isLoadingExclusions ||
        isSavingExclusion ||
        exclusionGroups?.any((group) => group.id == groupId) != true ||
        isGroupExcluded(groupId) == excluded) {
      return;
    }
    isSavingExclusion = true;
    exclusionsWriteFailure = null;
    notifyListeners();
    final response = await _repository.setGroupExcluded(groupId, excluded);
    if (!matchesSession(session)) return;
    response.fold((failure) => exclusionsWriteFailure = failure, (value) {
      final updated = {..._excludedGroupIds};
      if (value) {
        updated.add(groupId);
      } else {
        updated.remove(groupId);
      }
      _excludedGroupIds = updated;
    });
    isSavingExclusion = false;
    notifyListeners();
  }
}
