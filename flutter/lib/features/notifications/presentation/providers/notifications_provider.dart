import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/app_error_feedback.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notification_preferences_repository.dart';

class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider({
    required this.repository,
    this.inbox,
    this.onSynchronized,
    this.onDeleted,
  });

  final NotificationsRepository repository;
  final NotificationSyncRepository? inbox;
  final Future<void> Function(
    String,
    List<NotificationItem>,
    int,
    Map<String, bool>,
  )?
  onSynchronized;
  final Future<void> Function(String, String)? onDeleted;
  String? _userId;
  StreamSubscription<NotificationStorageChange>? _changes;
  Timer? _systemDisplay;
  final _byId = <String, NotificationItem>{};
  Map<String, bool> _preferences = {};
  Map<String, bool> get preferences => Map.unmodifiable(_preferences);
  bool get pushEnabled => _preferences['pushEnabled'] ?? true;
  bool _savingPreferences = false;
  bool get isSavingPreferences => _savingPreferences;
  int _preferencesRevision = 0;

  Future<void> setPushEnabled(bool value) =>
      updatePreferences({'pushEnabled': value});

  Future<void> updatePreferences(Map<String, bool> patch) async {
    final source = repository;
    if (source is! NotificationPreferencesRepository || _savingPreferences) {
      return;
    }
    final account = _accountEpoch;
    final previous = Map<String, bool>.of(_preferences);
    _preferencesRevision++;
    _savingPreferences = true;
    _preferences = {..._preferences, ...patch};
    notifyListeners();
    final result = await (source as NotificationPreferencesRepository)
        .updatePreferences(patch);
    if (account != _accountEpoch) return;
    result.fold((failure) {
      _preferences = previous;
      AppErrorFeedback.report(failure, kind: AppErrorKind.send);
    }, (prefs) => _preferences = prefs);
    _savingPreferences = false;
    _preferencesRevision++;
    notifyListeners();
    _scheduleSystemDisplay();
  }

  var _items = <NotificationItem>[];
  int _unreadCount = 0;
  int _filter = 0;
  var _isLoading = false;
  var _isUpdating = false;
  var _hasLoaded = false;
  String? _errorMessage;
  var _epoch = 0;
  var _accountEpoch = 0;

  List<NotificationItem> get items => List.unmodifiable(_items);
  NotificationItem? item(String id) => _byId[id];

  List<NotificationItem> get todayItems => todayFrom(visible);

  List<NotificationItem> get earlierItems => earlierFrom(visible);

  static List<NotificationItem> todayFrom(List<NotificationItem> items) => [
    for (final item in items)
      if (!item.isEarlier) item,
  ];

  static List<NotificationItem> earlierFrom(List<NotificationItem> items) => [
    for (final item in items)
      if (item.isEarlier) item,
  ];

  int get filter => _filter;

  int get unreadCount => _unreadCount;

  int get unreadNotificationCount => _unreadCount;

  bool get isLoading => _isLoading;

  bool get isUpdating => _isUpdating;

  bool get hasLoaded => _hasLoaded;

  bool get isInitialLoading => !_hasLoaded;

  bool get isHydrating => _isLoading || (_userId != null && !_hasLoaded);

  String? get errorMessage => _errorMessage;

  List<NotificationItem> get visible =>
      _filter == 0 ? items : _items.where((item) => item.unread).toList();

  List<({String id, bool earlier})> get visibleRows => [
    for (final item in _items)
      if (_filter == 0 || item.unread) (id: item.id, earlier: item.isEarlier),
  ];

  void bindAccount(String? userId) {
    if (_userId == userId) return;
    clear();
    _userId = userId;
    final source = inbox;
    if (source == null || userId == null) return;
    final account = _accountEpoch;
    final preferencesRevision = _preferencesRevision;
    final pending = <NotificationStorageChange>[];
    var localRevision = -1;
    var hydrated = false;
    bool applyIfNew(NotificationStorageChange change) {
      final revision = change.localRevision;
      if (revision != null && revision <= localRevision) {
        for (final id in change.deletedIds) {
          if (!_byId.containsKey(id)) {
            unawaited(_removeSystemNotification(userId, id));
          }
        }
        return false;
      }
      if (revision != null) localRevision = revision;
      _applyChange(change);
      return true;
    }

    _changes = source.changes.listen((change) {
      if (account != _accountEpoch || change.userId != userId) return;
      if (!hydrated) {
        pending.add(change);
      } else if (applyIfNew(change)) {
        notifyListeners();
        _scheduleSystemDisplay();
      }
    });
    unawaited(() async {
      try {
        final feed = await source.readLocal(userId);
        if (account != _accountEpoch) return;
        localRevision = feed.localRevision ?? -1;
        _replaceItems(feed.items);
        _unreadCount = feed.unreadCount;
        if (!_savingPreferences &&
            preferencesRevision == _preferencesRevision) {
          _preferences = feed.preferences;
        }
      } catch (_) {
        debugPrint('[Notifications] Inbox cache hydration deferred');
      }
      if (account != _accountEpoch) return;
      hydrated = true;
      for (final change in pending) {
        applyIfNew(change);
      }
      pending.clear();
      _hasLoaded = true;
      notifyListeners();
      _scheduleSystemDisplay();
    }());
  }

  void _applyChange(NotificationStorageChange change) {
    for (final id in change.deletedIds) {
      _byId.remove(id);
      unawaited(_removeSystemNotification(change.userId, id));
    }
    for (final item in change.items) {
      _byId[item.id] = item;
    }
    if (change.items.isNotEmpty || change.deletedIds.isNotEmpty) {
      _items = _byId.values.toList()
        ..sort((a, b) {
          final byTime = (b.createdAt?.microsecondsSinceEpoch ?? 0).compareTo(
            a.createdAt?.microsecondsSinceEpoch ?? 0,
          );
          return byTime == 0 ? b.id.compareTo(a.id) : byTime;
        });
    }
    _unreadCount = change.unreadCount;
    if (change.preferences case final preferences? when !_savingPreferences) {
      _preferences = preferences;
    }
  }

  void _replaceItems(List<NotificationItem> items) {
    _items = items;
    _byId
      ..clear()
      ..addEntries(items.map((item) => MapEntry(item.id, item)));
  }

  Future<void> _removeSystemNotification(String userId, String id) async {
    try {
      await onDeleted?.call(userId, id);
    } catch (_) {
      debugPrint('[Notifications] System notification removal deferred');
    }
  }

  Future<void> refreshPreferences() async {
    final source = inbox;
    final userId = _userId;
    if (source == null || userId == null || _savingPreferences) return;
    final account = _accountEpoch;
    final preferencesRevision = _preferencesRevision;
    try {
      await source.refreshPreferences(
        userId,
        isCurrent: () =>
            account == _accountEpoch &&
            preferencesRevision == _preferencesRevision,
      );
    } catch (_) {
      // The settings page keeps its cached values while recovery is pending.
    }
  }

  void setFilter(int value) {
    if (_filter == value) return;
    _filter = value;
    notifyListeners();
  }

  Future<void> refresh({bool forceRefresh = false}) async {
    if (inbox != null) {
      return refreshPreferences();
    }
    final token = ++_epoch;
    final preferencesRevision = _preferencesRevision;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final feedResult = await repository.getNotifications(
      forceRefresh: forceRefresh,
    );
    if (token != _epoch) return;
    feedResult.fold<void>(
      (failure) {
        _errorMessage = AppErrorFeedback.messageOf(failure);
        AppErrorFeedback.report(
          failure,
          kind: AppErrorKind.load,
          context: 'notificationsFeed',
        );
      },
      (feed) {
        _replaceItems(feed.items);
        _unreadCount = feed.unreadCount;
        if (!_savingPreferences &&
            preferencesRevision == _preferencesRevision) {
          _preferences = feed.preferences;
        }
        _errorMessage = null;
      },
    );

    if (_errorMessage == null) await _synchronizeSystemDisplay();
    if (token != _epoch) return;
    _isLoading = false;
    _hasLoaded = true;
    notifyListeners();
  }

  Future<bool> markAllRead() {
    if (inbox case final local?) {
      final userId = _userId;
      if (userId == null) return Future.value(false);
      return _runUpdate(() => _saveLocal(() => local.queueMarkAllRead(userId)));
    }
    final account = _accountEpoch;
    return _runUpdate(() async {
      final result = await repository.markAllRead();
      if (account != _accountEpoch) return false;
      return result.fold(
        (failure) {
          _errorMessage = AppErrorFeedback.messageOf(failure);
          AppErrorFeedback.report(
            failure,
            kind: AppErrorKind.send,
            context: 'markAllRead',
          );
          return false;
        },
        (count) {
          _unreadCount = count;
          _replaceItems([
            for (final item in _items) item.copyWith(unread: false),
          ]);
          return true;
        },
      );
    });
  }

  Future<bool> markRead(String id) {
    if (inbox case final local?) {
      final userId = _userId;
      if (userId == null) return Future.value(false);
      return _saveLocal(() => local.queueRead(userId, id));
    }
    final account = _accountEpoch;
    return _runUpdate(() async {
      final result = await repository.markRead(id);
      if (account != _accountEpoch) return false;
      return result.fold(
        (failure) {
          _errorMessage = AppErrorFeedback.messageOf(failure);
          AppErrorFeedback.report(
            failure,
            kind: AppErrorKind.send,
            context: 'markRead',
          );
          return false;
        },
        (count) {
          _unreadCount = count;
          _replaceItems([
            for (final item in _items)
              if (item.id == id) item.copyWith(unread: false) else item,
          ]);
          return true;
        },
      );
    });
  }

  void clear() {
    _accountEpoch++;
    _epoch++;
    unawaited(_changes?.cancel());
    _changes = null;
    _systemDisplay?.cancel();
    _systemDisplay = null;
    _userId = null;
    repository.clearCache();
    _replaceItems([]);
    _preferences = {};
    _savingPreferences = false;
    _preferencesRevision++;
    _unreadCount = 0;
    _filter = 0;
    _isLoading = false;
    _isUpdating = false;
    _hasLoaded = false;
    _errorMessage = null;
    notifyListeners();
  }

  Future<bool> _saveLocal(Future<void> Function() write) async {
    final account = _accountEpoch;
    try {
      await write();
      return account == _accountEpoch;
    } catch (_) {
      if (account == _accountEpoch) {
        debugPrint('[Notifications] Inbox change could not be saved locally');
      }
      return false;
    }
  }

  Future<bool> _runUpdate(Future<bool> Function() action) async {
    final account = _accountEpoch;
    _epoch++;
    _isLoading = false;
    _isUpdating = true;
    _errorMessage = null;
    notifyListeners();
    final success = await action();
    if (account != _accountEpoch) return false;
    _isUpdating = false;
    notifyListeners();
    if (success) _scheduleSystemDisplay();
    return success;
  }

  void _scheduleSystemDisplay() {
    if (onSynchronized == null || _userId == null) return;
    _systemDisplay ??= Timer(const Duration(milliseconds: 100), () {
      _systemDisplay = null;
      unawaited(_synchronizeSystemDisplay());
    });
  }

  Future<void> _synchronizeSystemDisplay() async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await onSynchronized?.call(userId, _items, _unreadCount, _preferences);
    } catch (_) {
      debugPrint('[Notifications] System display reconciliation deferred');
    }
  }

  @override
  void dispose() {
    _accountEpoch++;
    _epoch++;
    unawaited(_changes?.cancel());
    _systemDisplay?.cancel();
    super.dispose();
  }
}
