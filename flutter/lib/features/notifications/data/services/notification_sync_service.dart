import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';
import 'package:yalla_5roga/features/notifications/data/models/notification_model.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';

/// Coordinates the durable inbox for one authenticated account. The app's
/// session coordinator forwards lifecycle and connectivity transitions.
class NotificationSyncService {
  NotificationSyncService({required this.repository, required this.socket});

  final NotificationSyncRepository repository;
  final OutingChatSocketClient socket;
  StreamSubscription<NotificationSocketEvent>? _events;
  StreamSubscription<bool>? _connections;
  StreamSubscription<NotificationStorageChange>? _storage;
  Timer? _scheduled;
  Timer? _pushCheck;
  int _pushRevision = 0;
  String? _userId;
  int _generation = 0;
  int _attempt = 0;
  bool _foreground = true;
  bool _online = false;
  bool _working = false;
  bool _disposed = false;
  bool _needsRecovery = false;
  bool _needsFlush = false;
  bool _needsPreferences = false;

  void bindAccount(String? userId) {
    if (_disposed || _userId == userId) return;
    _detach();
    _userId = userId;
    if (userId == null) return;

    final generation = _generation;
    _events = socket.notificationChanges.listen((event) {
      if (!_isCurrent(userId, generation) ||
          event.session != socket.sessionGeneration) {
        return;
      }
      final data = event.data;
      if (data == null) {
        recover();
      } else if (data['user_id'] == userId) {
        unawaited(_persist(userId, generation, data));
      }
    });
    _connections = socket.connectionChanges.listen((connected) {
      if (connected && socket.isConnected && _isCurrent(userId, generation)) {
        recover();
      }
    });
    _storage = repository.changes.listen((change) {
      if (change.userId != userId || !_isCurrent(userId, generation)) {
        return;
      }
      if (change.pendingMutation) {
        _needsFlush = true;
        _needsRecovery |= !socket.isConnected;
        _wake();
      }
      if (change.pushRevision case final revision?) {
        _checkPushRevision(userId, generation, revision);
      }
    });
    socket.retain(this);
    recover(preferences: true);
  }

  void setNetworkAvailable(bool online) {
    if (_online == online) return;
    _online = online;
    if (online) {
      if (_userId != null) unawaited(socket.ensureConnected());
      recover(preferences: true);
    } else {
      _cancelTimer();
    }
  }

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _cancelTimer();
      return;
    }
    final userId = _userId;
    if (userId == null) return;
    unawaited(socket.ensureConnected());
    unawaited(_reloadLocal(userId, _generation));
    recover(preferences: true);
  }

  void recover({bool preferences = false}) {
    if (_userId == null || _disposed) return;
    _needsRecovery = true;
    _needsFlush = true;
    _needsPreferences |= preferences;
    _wake();
  }

  Future<void> _persist(
    String userId,
    int generation,
    Map<String, dynamic> data,
  ) async {
    try {
      final event = NotificationSyncEventModel.fromJson(data);
      final contiguous = await repository.applyEvent(userId, event);
      if (!contiguous && _isCurrent(userId, generation)) recover();
    } catch (_) {
      if (!_isCurrent(userId, generation)) return;
      debugPrint('[NotificationSync] Inbox event deferred');
      recover();
    }
  }

  Future<void> _reloadLocal(String userId, int generation) async {
    try {
      await repository.reloadLocal(userId);
    } catch (_) {
      if (_isCurrent(userId, generation)) {
        debugPrint('[NotificationSync] Inbox cache reload deferred');
      }
    }
  }

  void _checkPushRevision(String userId, int generation, int revision) {
    if (!_canSync || revision <= _pushRevision) return;
    _pushRevision = revision;
    // Allow an already-in-flight socket event to advance the checkpoint.
    _pushCheck ??= Timer(const Duration(milliseconds: 500), () async {
      _pushCheck = null;
      final expected = _pushRevision;
      _pushRevision = 0;
      if (!_isCurrent(userId, generation) || !_canSync) return;
      try {
        if (await repository.readCursor(userId) >= expected) return;
      } catch (_) {
        // Recovery also retries a failed checkpoint read.
      }
      if (_isCurrent(userId, generation)) recover();
    });
  }

  bool _isCurrent(String userId, int generation) =>
      !_disposed && _userId == userId && _generation == generation;

  bool get _canSync => !_disposed && _online && _foreground && _userId != null;
  bool get _hasWork => _needsRecovery || _needsFlush || _needsPreferences;

  void _wake() {
    _attempt = 0;
    _schedule(const Duration(milliseconds: 100));
  }

  void _schedule(Duration delay) {
    if (!_canSync || _working || !_hasWork || _scheduled != null) return;
    _scheduled = Timer(delay, () {
      _scheduled = null;
      if (_canSync) unawaited(_synchronize(_userId!, _generation));
    });
  }

  Future<void> _synchronize(String userId, int generation) async {
    bool current() => _isCurrent(userId, generation);
    bool canContinue() => current() && _canSync;
    _working = true;
    var flush = _needsFlush;
    var catchUp = _needsRecovery;
    var preferences = _needsPreferences;
    _needsFlush = _needsRecovery = _needsPreferences = false;
    var failed = false;
    Future<bool> attempt(Future<bool> Function() work) async {
      try {
        return await work();
      } catch (_) {
        failed = true;
        debugPrint('[NotificationSync] Inbox synchronization deferred');
        return false;
      }
    }

    try {
      if (flush && canContinue()) {
        flush = !await attempt(() async {
          await repository.flushPending(userId, isCurrent: canContinue);
          return canContinue();
        });
      }
      if (catchUp && canContinue()) {
        catchUp = !await attempt(() => _catchUp(userId, canContinue));
      }
      if (preferences && canContinue()) {
        preferences = !await attempt(() async {
          await repository.refreshPreferences(userId, isCurrent: canContinue);
          return canContinue();
        });
      }
    } finally {
      if (current()) {
        _working = false;
        _needsFlush |= flush;
        _needsRecovery |= catchUp;
        _needsPreferences |= preferences;
        if (failed) {
          // Retries belong to this failed recovery, never to a polling loop.
          if (_attempt < 5) {
            _schedule(Duration(seconds: 1 << _attempt++));
          }
        } else {
          _attempt = 0;
          _schedule(const Duration(milliseconds: 100));
        }
      }
    }
  }

  Future<bool> _catchUp(String userId, bool Function() canContinue) async {
    var cursor = await repository.readCursor(userId);
    while (canContinue()) {
      final page = await repository.fetchSyncPage(userId, cursor);
      if (!canContinue()) return false;
      if (page.hasMore && page.cursor <= cursor) {
        throw const FormatException('Notification cursor did not advance');
      }
      await repository.applySyncPage(userId, page, afterCursor: cursor);
      if (!page.hasMore) return true;
      cursor = page.cursor;
    }
    return false;
  }

  void _cancelTimer() {
    _scheduled?.cancel();
    _scheduled = null;
    _pushCheck?.cancel();
    _pushCheck = null;
    _pushRevision = 0;
  }

  void _detach() {
    _generation++;
    _attempt = 0;
    _working = false;
    _needsFlush = _needsRecovery = _needsPreferences = false;
    _cancelTimer();
    unawaited(_events?.cancel());
    unawaited(_connections?.cancel());
    unawaited(_storage?.cancel());
    _events = null;
    _connections = null;
    _storage = null;
    socket.release(this);
  }

  void dispose() {
    _disposed = true;
    _userId = null;
    _detach();
  }
}
