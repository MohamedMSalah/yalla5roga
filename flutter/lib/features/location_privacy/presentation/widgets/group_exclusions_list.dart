import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';

class GroupExclusionsList extends StatelessWidget {
  const GroupExclusionsList({super.key, required this.provider});

  final LocationPrivacyProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (provider.exclusionsReadFailure case final failure?) {
      return AppErrorState(
        message: FailureMessageMapper.localize(failure, l10n),
        onRetry: provider.refreshExclusions,
      );
    }
    final groups = provider.exclusionGroups;
    if (groups == null) return const Center(child: CircularProgressIndicator());
    if (groups.isEmpty) {
      return AppEmptyState(message: l10n.locationExcludedGroupsEmpty);
    }
    final busy = provider.isLoadingExclusions || provider.isSavingExclusion;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
        child: RefreshIndicator(
          onRefresh: provider.refreshExclusions,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: Responsive.pagePadding(),
            itemCount: groups.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l10n.locationExcludedGroupsHint),
                    if (provider.exclusionsWriteFailure case final failure?)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          FailureMessageMapper.localize(failure, l10n),
                        ),
                      ),
                  ],
                );
              }
              final group = groups[index - 1];
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(group.name),
                value: provider.isGroupExcluded(group.id),
                onChanged: busy
                    ? null
                    : (excluded) =>
                          provider.setGroupExcluded(group.id, excluded),
              );
            },
          ),
        ),
      ),
    );
  }
}
