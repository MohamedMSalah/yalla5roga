import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';

class HomeOfflineNotice extends StatelessWidget {
  const HomeOfflineNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final offline = context.select<AppSyncProvider, bool>(
      (p) => p.status == SyncStatus.offline,
    );
    return Padding(
      padding: EdgeInsets.only(top: offline ? 12 : 0),
      child: AppOfflineIndicator(isOffline: offline),
    );
  }
}
