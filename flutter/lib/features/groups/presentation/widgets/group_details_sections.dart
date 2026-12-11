import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/lists/group_outings_list.dart';

class GroupDetailsOfflineStatus extends StatelessWidget {
  const GroupDetailsOfflineStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final offline = context.select(
      (AppSyncProvider provider) => provider.status == SyncStatus.offline,
    );
    if (!offline) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: AppOfflineIndicator(isOffline: true),
        ),
      ),
    );
  }
}

class ActiveVotesSection extends StatelessWidget {
  const ActiveVotesSection({
    super.key,
    required this.group,
    required this.onSeeAll,
    required this.onCreate,
  });

  final Group group;
  final VoidCallback onSeeAll;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => GroupOutingsList(
    group: group,
    section: GroupOutingsSection.activeVotes,
    preview: true,
    onSeeAll: onSeeAll,
    onCreate: onCreate,
  );
}

class UpcomingOutingsSection extends StatelessWidget {
  const UpcomingOutingsSection({
    super.key,
    required this.group,
    required this.onSeeAll,
  });

  final Group group;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) =>
      GroupOutingsList(group: group, preview: true, onSeeAll: onSeeAll);
}
