import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';

mixin GroupActivityState on ChangeNotifier {
  OfflineSnapshots? get activitySnapshots;
  GroupActivityRepository? get activityRepository;

  VoidCallback? onActivityPending;
  final _activity = <String, GroupActivity>{};
  final _activityRevisions = <String, int>{};
  final _effective = <String, List<GroupActivityItem>>{};
  final _counts = <String, GroupActivityCounts>{};
  final _pending = <String, GroupActivityView>{};
  final _acknowledged = <GroupActivityView>{};
  Timer? _deadline;
  DateTime? _nextDeadline;
  int _activityEpoch = 0;
  int _activityRevision = 0;

  int get activityRevision => _activityRevision;
  bool get hasPendingActivity => _pending.isNotEmpty;

  GroupActivityCounts activityFor(String id) =>
      _counts[id] ?? (chat: 0, outings: 0, voting: 0);

  List<GroupActivityItem> activityItems(String id) =>
      _effective[id] ?? const [];

  void restoreActivityViews() {
    for (final item in activitySnapshots?.readActivityViews() ?? const []) {
      try {
        final view = GroupActivityView.fromJson(item as Map<String, dynamic>);
        _pending[view.key] = view;
      } catch (_) {
        // A malformed local record cannot become a write.
      }
    }
    _project(_activity.keys);
  }

  void applyActivityList(List<Group> groups, int startedAt) {
    final ids = groups.map((group) => group.id).toSet();
    final removed = _activity.keys.where((id) => !ids.contains(id)).toList();
    for (final id in removed) {
      _activity.remove(id);
      _activityRevisions.remove(id);
    }
    final changed = [...removed];
    for (final group in groups) {
      final activity = group.activity;
      if (activity != null &&
          (_activityRevisions[group.id] ?? 0) <= startedAt) {
        _activity[group.id] = activity;
        changed.add(group.id);
      }
    }
    _project(changed);
  }

  void discardActivity(String id) {
    _activity.remove(id);
    _activityRevisions[id] = ++_activityRevision;
    _project([id]);
  }

  Future<void> recordActivityView(GroupActivityView view) async {
    if (activityRepository == null || activitySnapshots?.userId() == null) {
      return;
    }
    final older = _pending[view.key];
    if (older != null && !view.supersedes(older)) return;
    _acknowledged.remove(older);
    _pending[view.key] = view;
    if (view.groupId case final id?) _project([id]);
    notifyListeners();
    try {
      await _persistActivityViews();
    } finally {
      onActivityPending?.call();
    }
  }

  Future<void> _persistActivityViews() async {
    try {
      await activitySnapshots?.writeActivityViews([
        for (final view in _pending.values) view.toJson(),
      ]);
    } catch (_) {
      // Keep the current action available for a live retry.
    }
  }

  /// One foreground sync pass. Successful receipts stay projected until
  /// the authoritative subset has been fetched and cached.
  Future<void> synchronizeActivity(
    Set<String> invalidated,
    String uid, {
    Set<String> Function()? takeInvalidations,
  }) async {
    final repo = activityRepository;
    if (repo == null) return;
    final epoch = _activityEpoch;
    final refresh = {...invalidated};
    var retryNeeded = false;
    for (final view in _pending.values.toList()) {
      if (!_acknowledged.contains(view)) {
        final result = await repo.recordActivity(view, uid);
        if (epoch != _activityEpoch) return;
        if (!identical(_pending[view.key], view)) continue;
        final done = result.fold(
          (failure) =>
              const {400, 403, 404, 410, 422}.contains(failure.statusCode),
          (_) => true,
        );
        if (!done) {
          retryNeeded = true;
          continue;
        }
        _acknowledged.add(view);
      }
      if (view.groupId case final id?) refresh.add(id);
    }

    refresh.addAll(takeInvalidations?.call() ?? const {});
    final applied = <String>{};
    final changes = <String, GroupActivity>{};
    final ids = refresh.toList();
    for (var offset = 0; offset < ids.length; offset += 50) {
      final batch = ids.skip(offset).take(50).toSet();
      final result = await repo.getActivity(batch);
      if (epoch != _activityEpoch) return;
      result.fold((_) => retryNeeded = true, (values) {
        applied.addAll(batch);
        changes.addAll(values);
      });
    }

    for (final id in applied) {
      _activityRevisions[id] = ++_activityRevision;
      final activity = changes[id];
      if (activity == null) {
        _activity.remove(id);
      } else {
        _activity[id] = activity;
      }
    }
    var removed = false;
    for (final view in _acknowledged.toList()) {
      if (view.groupId == null || applied.contains(view.groupId)) {
        if (identical(_pending[view.key], view)) {
          _pending.remove(view.key);
          removed = true;
        }
        _acknowledged.remove(view);
      }
    }
    if (applied.isNotEmpty) {
      _project(applied);
      notifyListeners();
    }
    if (removed) await _persistActivityViews();
    if (epoch == _activityEpoch && retryNeeded) {
      throw StateError('Activity synchronization incomplete');
    }
  }

  void _project(Iterable<String> groups) {
    final now = DateTime.now();
    for (final id in groups.toList()) {
      var chat = 0, outings = 0, voting = 0;
      final visible = <GroupActivityItem>[];
      for (final item in _activity[id]?.items ?? const <GroupActivityItem>[]) {
        final outingId = item.outingId;
        final pendingChat = _pending['chat:$outingId:0'];
        final messages =
            pendingChat?.messageId != null &&
                pendingChat?.messageId == item.latestMessageId
            ? 0
            : item.messages;
        final outing =
            item.unseenOuting &&
            (item.outingExpiresAt?.isAfter(now) ?? true) &&
            !_pending.containsKey('outing:$outingId:0');
        final round = item.votingRound;
        final vote =
            round != null &&
            (item.votingExpiresAt?.isAfter(now) ?? true) &&
            !_pending.containsKey('voting:$outingId:$round');
        chat += messages;
        if (outing) outings++;
        if (vote) voting++;
        if (messages > 0 || outing || vote) {
          visible.add(
            GroupActivityItem(
              outingId: outingId,
              title: item.title,
              messages: messages,
              unseenOuting: outing,
              votingRound: vote ? round : null,
            ),
          );
        }
      }
      if (visible.isEmpty) {
        _effective.remove(id);
        _counts.remove(id);
      } else {
        _effective[id] = visible;
        _counts[id] = (chat: chat, outings: outings, voting: voting);
      }
    }
    _scheduleExpiry(now);
  }

  void _scheduleExpiry(DateTime now) {
    DateTime? next;
    for (final activity in _activity.values) {
      for (final item in activity.items) {
        for (final expiry in [
          if (item.unseenOuting) item.outingExpiresAt,
          if (item.votingRound != null) item.votingExpiresAt,
        ]) {
          if (expiry != null &&
              expiry.isAfter(now) &&
              (next == null || expiry.isBefore(next))) {
            next = expiry;
          }
        }
      }
    }
    if (next == _nextDeadline) return;
    _deadline?.cancel();
    _nextDeadline = next;
    if (next == null) return;
    _deadline = Timer(next.difference(now), () {
      _nextDeadline = null;
      _project(_activity.keys);
      notifyListeners();
    });
  }

  void clearActivity() {
    _activityEpoch++;
    _deadline?.cancel();
    _nextDeadline = null;
    _activity.clear();
    _activityRevisions.clear();
    _effective.clear();
    _counts.clear();
    _pending.clear();
    _acknowledged.clear();
  }

  @override
  void dispose() {
    onActivityPending = null;
    clearActivity();
    super.dispose();
  }
}
