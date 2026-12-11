import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_controls.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_offline_status.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_summary_header.dart';

class GroupsFeedHeader extends StatelessWidget {
  const GroupsFeedHeader({super.key, required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<GroupsProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupsSummaryHeader(),
        const SizedBox(height: 13),
        CreateGroupButton(onTap: onCreate),
        const SizedBox(height: 9),
        Selector<GroupsProvider, String>(
          selector: (_, groups) => groups.query,
          builder: (_, query, _) =>
              GroupSearchBar(query: query, onChanged: provider.setQuery),
        ),
        const SizedBox(height: 7),
        Selector<GroupsProvider, GroupsFilter>(
          selector: (_, groups) => groups.filter,
          builder: (_, selected, _) => GroupsFilterBar(
            selected: selected,
            onSelected: provider.setFilter,
          ),
        ),
        const GroupsOfflineStatus(),
      ],
    );
  }
}
