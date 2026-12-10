import 'package:dartz/dartz.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_sync.dart';

abstract class NotificationsRepository {
  Future<Either<Failure, NotificationsFeed>> getNotifications({
    bool forceRefresh = false,
  });

  Future<Either<Failure, int>> markAllRead();

  Future<Either<Failure, int>> markRead(String id);

  void clearCache();
}

abstract interface class NotificationSyncRepository {
  Stream<NotificationStorageChange> get changes;

  Future<NotificationsFeed> readLocal(String userId);

  Future<void> reloadLocal(String userId);

  Future<int> readCursor(String userId);

  /// Applies a live event immediately. Returns false for a cursor gap.
  Future<bool> applyEvent(String userId, NotificationSyncEvent event);

  Future<NotificationSyncPage> fetchSyncPage(String userId, int afterCursor);

  Future<void> applySyncPage(
    String userId,
    NotificationSyncPage page, {
    required int afterCursor,
  });

  Future<void> queueRead(String userId, String id);

  Future<void> queueMarkAllRead(String userId);

  Future<void> flushPending(
    String userId, {
    required bool Function() isCurrent,
  });

  Future<void> refreshPreferences(
    String userId, {
    required bool Function() isCurrent,
  });
}
