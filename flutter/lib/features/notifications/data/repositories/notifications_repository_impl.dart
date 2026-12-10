import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/network/remote_guard.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_local_datasource.dart';
import 'package:yalla_5roga/features/notifications/data/datasources/notifications_remote_datasource.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notification_preferences_repository.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';

class NotificationsRepositoryImpl
    implements
        NotificationsRepository,
        NotificationSyncRepository,
        NotificationPreferencesRepository {
  NotificationsRepositoryImpl({
    required this.remote,
    required this.networkInfo,
    required this.local,
    this.activeUserId,
  });

  final NotificationsRemoteDataSource remote;
  final NetworkInfo networkInfo;
  final NotificationsLocalDataSource local;
  final String? Function()? activeUserId;
  final _preferenceRevision = <String, int>{};
  final _preferenceWrites = <String, int>{};

  int _nextPreferenceRevision(String userId) => _preferenceRevision.update(
    userId,
    (revision) => revision + 1,
    ifAbsent: () => 1,
  );

  NotificationPreferencesRemoteDataSource get _preferences =>
      remote as NotificationPreferencesRemoteDataSource;

  @override
  Stream<NotificationStorageChange> get changes => local.changes;

  @override
  Future<NotificationsFeed> readLocal(String userId) => local.readLocal(userId);

  @override
  Future<void> reloadLocal(String userId) => local.reloadLocal(userId);

  @override
  Future<int> readCursor(String userId) => local.readCursor(userId);

  @override
  Future<bool> applyEvent(String userId, NotificationSyncEvent event) =>
      local.applyEvent(userId, event);

  @override
  Future<NotificationSyncPage> fetchSyncPage(String userId, int afterCursor) =>
      remote.getSyncPage(userId, afterCursor);

  @override
  Future<void> applySyncPage(
    String userId,
    NotificationSyncPage page, {
    required int afterCursor,
  }) => local.applySyncPage(userId, page, afterCursor: afterCursor);

  @override
  Future<void> queueRead(String userId, String id) =>
      local.queueRead(userId, id);

  @override
  Future<void> queueMarkAllRead(String userId) =>
      local.queueMarkAllRead(userId);

  @override
  Future<void> flushPending(
    String userId, {
    required bool Function() isCurrent,
  }) async {
    while (isCurrent()) {
      final mutation = await local.nextPending(userId);
      if (mutation == null || !isCurrent()) return;
      final id = mutation.id;
      final cutoff = mutation.throughCursor;
      if (id == null) {
        await remote.markAllRead(userId, cutoff);
        if (!isCurrent()) return;
        await local.acknowledgeRead(
          userId,
          id: null,
          throughCursor: cutoff,
          missing: false,
        );
      } else {
        final result = await remote.markRead(userId, id);
        if (!isCurrent()) return;
        await local.acknowledgeRead(
          userId,
          id: id,
          throughCursor: cutoff,
          missing: result.missing,
          canonical: result.item,
        );
      }
    }
  }

  @override
  Future<void> refreshPreferences(
    String userId, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent() || _preferenceWrites.containsKey(userId)) return;
    final revision = _nextPreferenceRevision(userId);
    final preferences = await _preferences.getPreferences(userId);
    bool isLatest() => isCurrent() && _preferenceRevision[userId] == revision;
    if (isLatest()) {
      await local.savePreferences(userId, preferences, isCurrent: isLatest);
    }
  }

  @override
  Future<Either<Failure, Map<String, bool>>> updatePreferences(
    Map<String, bool> patch,
  ) async {
    final userId = activeUserId?.call();
    if (userId == null) return const Left(AuthFailure());
    final revision = _nextPreferenceRevision(userId);
    _preferenceWrites[userId] = revision;
    bool isLatest() =>
        activeUserId?.call() == userId &&
        _preferenceRevision[userId] == revision;
    try {
      final result = await guardRemote(
        networkInfo,
        () => _preferences.updatePreferences(userId, patch),
        reason: 'notificationPreferences',
      );
      await result.fold((_) async {}, (preferences) async {
        if (!isLatest()) return;
        try {
          await local.savePreferences(userId, preferences, isCurrent: isLatest);
        } catch (_) {
          // The accepted server preferences can be cached on the next recovery.
        }
      });
      return result;
    } finally {
      if (_preferenceWrites[userId] == revision) {
        _preferenceWrites.remove(userId);
      }
    }
  }

  @override
  Future<Either<Failure, NotificationsFeed>> getNotifications({
    bool forceRefresh = false,
  }) => _forActiveAccount(readLocal);

  @override
  void clearCache() {}

  @override
  Future<Either<Failure, int>> markAllRead() =>
      _forActiveAccount((userId) async {
        await queueMarkAllRead(userId);
        return (await local.readLocal(userId)).unreadCount;
      });

  @override
  Future<Either<Failure, int>> markRead(String id) =>
      _forActiveAccount((userId) async {
        await queueRead(userId, id);
        return (await local.readLocal(userId)).unreadCount;
      });

  Future<Either<Failure, T>> _forActiveAccount<T>(
    Future<T> Function(String) action,
  ) async {
    final userId = activeUserId?.call();
    if (userId == null) return const Left(AuthFailure());
    try {
      final result = await action(userId);
      if (activeUserId?.call() != userId) return const Left(AuthFailure());
      return Right(result);
    } catch (_) {
      return const Left(CacheFailure());
    }
  }
}
