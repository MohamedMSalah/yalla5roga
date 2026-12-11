import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_details_skeleton.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_invitation_history.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/lists/group_outings_list.dart';

class GroupHistoryContent extends StatelessWidget {
  const GroupHistoryContent({
    super.key,
    required this.group,
    required this.onRetry,
    required this.loading,
    required this.invitations,
    required this.section,
  });

  final Group? group;
  final VoidCallback onRetry;
  final bool loading;
  final bool invitations;
  final GroupOutingsSection section;

  @override
  Widget build(BuildContext context) {
    final visibleGroup = group;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      child: loading && visibleGroup == null
          ? const GroupDetailsSkeleton()
          : visibleGroup == null
          ? AppErrorState(
              message: context.l10n.dataLoadFailed,
              onRetry: onRetry,
            )
          : ListView(
              padding: Responsive.pagePadding(),
              children: [
                Text(visibleGroup.name, style: context.texts.titleLarge),
                Responsive.spaceLg.gapH,
                if (invitations)
                  GroupInvitationHistory(group: visibleGroup)
                else
                  GroupOutingsList(group: visibleGroup, section: section),
              ],
            ),
    );
  }
}
