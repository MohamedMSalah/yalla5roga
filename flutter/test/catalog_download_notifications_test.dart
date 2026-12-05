import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/data/services/catalog_download_notifications.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('yalla5roga/test_catalog_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'throttles transfer samples and delivers terminal state immediately',
    () async {
      final updates = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'update') {
          updates.add(call.arguments as Map<Object?, Object?>);
        }
        return null;
      });
      final notifications = CatalogDownloadNotifications(
        channel: channel,
        onAction: (_) {},
        progressInterval: const Duration(hours: 1),
      );
      await notifications.initialize();
      for (final progress in [10, 11, 12]) {
        await notifications.update(
          CatalogNotificationUpdate(
            title: 'Downloading',
            body: '$progress%',
            openLabel: 'Open App',
            actionLabel: 'Pause',
            action: CatalogNotificationAction.pause,
            percent: progress,
            percentLabel: '$progress%',
            phase: CatalogInstallationPhase.downloading,
            ongoing: true,
            keepRunning: true,
          ),
        );
      }
      await notifications.update(
        const CatalogNotificationUpdate(
          title: 'Discover ready',
          body: 'Places are available offline.',
          openLabel: 'Open App',
          phase: CatalogInstallationPhase.ready,
          ongoing: false,
          announceOnIos: true,
        ),
      );

      expect(updates.map((update) => update['title']), [
        'Downloading',
        'Discover ready',
      ]);
      expect(updates.first['state'], 'download');
      expect(updates.last['state'], 'completed');
      expect(updates.first['percent'], 10);
      expect(updates.first['percentLabel'], '10%');
      expect(updates.first['action'], 'pause');
      expect(updates.last['keepRunning'], false);
      await notifications.dispose();
    },
  );

  test('posts each operation state and determinate paused progress', () async {
    final updates = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'update') {
        updates.add(call.arguments as Map<Object?, Object?>);
      }
      return null;
    });
    final notifications = CatalogDownloadNotifications(
      channel: channel,
      onAction: (_) {},
      progressInterval: const Duration(hours: 1),
    );
    for (final phase in CatalogInstallationPhase.values) {
      await notifications.update(
        CatalogNotificationUpdate(
          title: 'Catalog',
          body: '12%',
          openLabel: 'Open',
          phase: phase,
          ongoing: false,
          percent: 12,
        ),
      );
    }
    expect(updates.map((update) => update['state']), [
      'sync',
      'download',
      'sync',
      'paused',
      'error',
      'completed',
    ]);
    expect(updates.singleWhere((u) => u['state'] == 'paused')['percent'], 12);
    await notifications.dispose();
  });

  test(
    'dispatches queued native actions in order and ignores unknown actions',
    () async {
      final actions = <CatalogNotificationAction>[];
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'takeActions'
            ? ['pause', 'unknown', 'resume', 'retry', 'open']
            : null,
      );
      final notifications = CatalogDownloadNotifications(
        channel: channel,
        onAction: actions.add,
      );
      await notifications.initialize();

      expect(actions, [
        CatalogNotificationAction.pause,
        CatalogNotificationAction.resume,
        CatalogNotificationAction.retry,
        CatalogNotificationAction.open,
      ]);
      await notifications.dispose();
    },
  );
}
