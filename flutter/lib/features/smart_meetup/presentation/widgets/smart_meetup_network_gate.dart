import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';

Future<bool> requireSmartMeetupNetwork(BuildContext context) async {
  if (context.read<AppSyncProvider?>()?.status != SyncStatus.offline) {
    return true;
  }
  await AppAlert.networkError(
    title: context.l10n.smartMeetup,
    message: context.l10n.smartMeetupNetworkRequired,
    okText: context.l10n.ok,
  );
  return false;
}
