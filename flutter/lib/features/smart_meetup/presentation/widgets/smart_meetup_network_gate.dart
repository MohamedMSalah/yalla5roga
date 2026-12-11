import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';

Future<bool> requireSmartMeetupNetwork(BuildContext context) async {
  final sync = context.read<AppSyncProvider?>();
  final offline = sync != null && await _isOffline(sync);
  if (!context.mounted) return false;
  if (!offline) return true;
  await AppAlert.networkError(
    title: context.l10n.smartMeetup,
    message: context.l10n.smartMeetupNetworkRequired,
    okText: context.l10n.ok,
  );
  return false;
}

Future<bool> _isOffline(AppSyncProvider sync) async {
  if (sync.status == SyncStatus.offline) return true;
  // The connectivity stream may not have updated sync status when tapped.
  try {
    if (!await sync.network.isConnected) return true;
  } on PlatformException {
    // Fall back to the last known state if the platform probe fails.
  } on MissingPluginException {
    // Some hosts do not provide a connectivity plugin.
  }
  return sync.status == SyncStatus.offline;
}
