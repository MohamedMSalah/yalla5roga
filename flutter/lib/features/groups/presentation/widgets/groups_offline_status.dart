import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';

class GroupsOfflineStatus extends StatelessWidget {
  const GroupsOfflineStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final offline = context.select(
      (AppSyncProvider sync) => sync.status == SyncStatus.offline,
    );
    return offline
        ? const Padding(
            padding: EdgeInsets.only(top: 8),
            child: AppOfflineIndicator(isOffline: true),
          )
        : const SizedBox.shrink();
  }
}
