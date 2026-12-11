import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/location_privacy_settings.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_location_privacy_sheet.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_privacy_card.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_introduction.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_option_card.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_skeleton.dart';
import 'package:yalla_5roga/core/widgets/app_status_card.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/private_routing_preference_card.dart';

class LocationPrivacySettingsList extends StatelessWidget {
  const LocationPrivacySettingsList({
    super.key,
    required this.provider,
    required this.onAutomaticUsage,
    required this.onLocations,
    required this.onExclusions,
  });

  final LocationPrivacyProvider provider;
  final void Function(LocationPrivacySettings, bool) onAutomaticUsage;
  final VoidCallback onLocations;
  final VoidCallback onExclusions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = provider.settings;
    final visibility = provider.displayVisibility;
    final groups = provider.groups;
    final busy = provider.mutating || provider.isLoadingSettings;
    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          provider.refreshSettings(),
          provider.refreshGroups(),
        ]);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: Responsive.pagePadding(bottom: 0),
            sliver: SliverList.list(
              children: [
                const LocationPrivacyIntroduction(),
                const SizedBox(height: 24),
                SectionHeader(
                  title: l10n.locationPrivacyDefaultTitle,
                  subtitle: l10n.locationPrivacyDefaultHint,
                  icon: Icons.settings_outlined,
                ),
                const SizedBox(height: 10),
                if (settings != null && visibility != null) ...[
                  for (final option in LocationVisibility.values) ...[
                    LocationPrivacyOptionCard(
                      title: option.label(l10n),
                      description: option.description(l10n),
                      icon: option.icon,
                      selected: option == visibility,
                      onTap: busy
                          ? null
                          : () => provider.updateVisibility(option),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (provider.isSavingSettings)
                    const LinearProgressIndicator(),
                  if (provider.settingsReadFailure != null)
                    AppStatusCard(
                      message: l10n.locationPrivacySavedCopy,
                      icon: Icons.cloud_off_outlined,
                    ),
                ] else if (provider.settingsReadFailure case final failure?)
                  AppErrorState(
                    message: FailureMessageMapper.localize(failure, l10n),
                    onRetry: provider.refreshSettings,
                  )
                else
                  const LocationPrivacySkeleton(),
                if (provider.settingsWriteFailure case final failure?)
                  AppStatusCard(
                    message: FailureMessageMapper.localize(failure, l10n),
                  ),
                if (settings != null) ...[
                  const SizedBox(height: 14),
                  PrivateRoutingPreferenceCard(
                    settings: settings,
                    busy: busy,
                    onAutomaticUsage: (enabled) =>
                        onAutomaticUsage(settings, enabled),
                    onLocations: onLocations,
                    onExclusions: onExclusions,
                  ),
                ],
                if (provider.isSavingVisibility ||
                    provider.hasPendingPrivacy) ...[
                  const SizedBox(height: 12),
                  AppStatusCard(
                    message: l10n.locationPrivacyPending,
                    icon: Icons.cloud_upload_outlined,
                  ),
                ],
                const SizedBox(height: 24),
                SectionHeader(
                  title: l10n.locationPrivacyGroupTitle,
                  subtitle: l10n.locationPrivacyGroupHint,
                  icon: Icons.groups_outlined,
                ),
                const SizedBox(height: 8),
                if (groups != null && provider.groupsReadFailure != null)
                  AppStatusCard(
                    message: l10n.locationPrivacySavedCopy,
                    icon: Icons.cloud_off_outlined,
                  ),
                if (groups == null)
                  if (provider.groupsReadFailure case final failure?)
                    AppErrorState(
                      message: FailureMessageMapper.localize(failure, l10n),
                      onRetry: provider.refreshGroups,
                    )
                  else
                    const LocationPrivacySkeleton()
                else if (groups.isEmpty)
                  AppEmptyState(message: l10n.locationExcludedGroupsEmpty),
              ],
            ),
          ),
          if (groups != null && groups.isNotEmpty)
            SliverPadding(
              padding: Responsive.pagePadding(top: 0),
              sliver: SliverList.builder(
                itemCount: groups.length,
                itemBuilder: (context, index) {
                  final group = groups[index];
                  return Padding(
                    key: ValueKey(group.groupId),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GroupPrivacyCard(
                      group: group,
                      provider: provider,
                      onTap: visibility == null
                          ? null
                          : () => GroupLocationPrivacySheet.show(
                              context,
                              group.groupId,
                            ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
