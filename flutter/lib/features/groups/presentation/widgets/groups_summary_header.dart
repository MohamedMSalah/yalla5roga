import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_controls.dart';

class GroupsSummaryHeader extends StatelessWidget {
  const GroupsSummaryHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = context.select((AuthProvider auth) => auth.user?.id);
    final (count, friends) = context.select((GroupsProvider groups) {
      final hasCount = groups.hasGroupsSnapshot;
      return (
        hasCount ? groups.groups.length : null,
        hasCount ? groups.uniqueFriendsCount(userId) : null,
      );
    });
    final l10n = context.l10n;
    return GroupsHeader(
      summary: count == null
          ? null
          : friends == null
          ? l10n.groupListSummary(count)
          : l10n.activeGroupsFriends(count, friends),
    );
  }
}
