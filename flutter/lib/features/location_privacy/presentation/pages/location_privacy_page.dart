import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';

import '../../domain/entities/location_privacy_settings.dart';
import '../providers/location_privacy_provider.dart';
import '../widgets/group_location_privacy_sheet.dart';
import '../widgets/group_privacy_card.dart';
import '../widgets/location_privacy_option_card.dart';
import '../widgets/location_privacy_status.dart';
import '../widgets/location_usage_consent_sheet.dart';
import 'group_exclusions_page.dart';

class LocationPrivacyPage extends StatefulWidget {
  const LocationPrivacyPage({super.key});

  @override
  State<LocationPrivacyPage> createState() => _LocationPrivacyPageState();
}

class _LocationPrivacyPageState extends State<LocationPrivacyPage> {
  late final int _session;

  @override
  void initState() {
    super.initState();
    final provider = context.read<LocationPrivacyProvider>();
    _session = provider.session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && provider.matchesSession(_session)) {
        provider.ensureSettings();
        provider.ensureGroups();
      }
    });
  }

  Future<void> _setAutomaticUsage(
    LocationPrivacyProvider provider,
    LocationPrivacySettings settings,
    bool enabled,
  ) async {
    if (!enabled) {
      await provider.withdrawConsent();
      return;
    }
    final confirmed = await LocationUsageConsentSheet.show(context);
    if (mounted && confirmed == true && provider.matchesSession(_session)) {
      await provider.grantConsent(settings.requiredPolicyVersion);
    }
  }

  Future<void> _openLocations(LocationPrivacyProvider provider) async {
    await Get.to<void>(() => const MyLocationsPage());
    if (mounted && provider.matchesSession(_session)) {
      await provider.refreshSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = context.watch<LocationPrivacyProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.locationPrivacyTitle), centerTitle: true),
      body: SafeArea(
        top: false,
        child: !provider.matchesSession(_session)
            ? AppEmptyState(message: l10n.locationSetupUnavailable)
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: Responsive.contentMaxWidth,
                  ),
                  child: _privacyList(provider),
                ),
              ),
      ),
    );
  }

  Widget _privacyList(LocationPrivacyProvider provider) {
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
                const _PrivacyIntroduction(),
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
                    LocationPrivacyStatus(
                      message: l10n.locationPrivacySavedCopy,
                      icon: Icons.cloud_off_outlined,
                    ),
                ] else if (provider.settingsReadFailure case final failure?)
                  AppErrorState(
                    message: FailureMessageMapper.localize(failure, l10n),
                    onRetry: provider.refreshSettings,
                  )
                else
                  const _PrivacySkeleton(),
                if (provider.settingsWriteFailure case final failure?)
                  LocationPrivacyStatus(
                    message: FailureMessageMapper.localize(failure, l10n),
                  ),
                if (settings != null) ...[
                  const SizedBox(height: 14),
                  _routingPreference(provider, settings, busy),
                ],
                if (provider.hasPendingPrivacy) ...[
                  const SizedBox(height: 12),
                  LocationPrivacyStatus(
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
                  LocationPrivacyStatus(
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
                    const _PrivacySkeleton()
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

  Widget _routingPreference(
    LocationPrivacyProvider provider,
    LocationPrivacySettings settings,
    bool busy,
  ) {
    final l10n = context.l10n;
    final canToggle =
        settings.automaticUsageEnabled || settings.canPresentConsent;
    return AppCard(
      padding: EdgeInsets.zero,
      showBorder: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            secondary: Icon(
              Icons.verified_user_outlined,
              color: context.palette.brandStrong,
            ),
            title: Text(l10n.locationPrivateRoutingTitle),
            subtitle: Text(l10n.locationPrivateRoutingHint),
            value: settings.automaticUsageEnabled,
            onChanged: busy || !canToggle
                ? null
                : (enabled) => _setAutomaticUsage(provider, settings, enabled),
          ),
          if (!canToggle)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(l10n.locationConsentUpdateRequired),
            ),
          if (settings.setupStatus ==
              LocationSetupStatus.startingLocationRequired)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextButton(
                onPressed: busy ? null : () => _openLocations(provider),
                child: Text(l10n.locationSetupStartingPointRequired),
              ),
            ),
          if (settings.automaticUsageEnabled)
            ListTile(
              leading: const Icon(Icons.group_off_outlined),
              title: Text(l10n.locationExcludedGroups),
              trailing: Icon(context.chevronForward),
              onTap: () => Get.to<void>(() => const GroupExclusionsPage()),
            ),
        ],
      ),
    );
  }
}

class _PrivacyIntroduction extends StatelessWidget {
  const _PrivacyIntroduction();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return AppCard(
      color: palette.brandSoft,
      borderColor: palette.brandSoftBorder,
      showBorder: true,
      radius: 20,
      child: Column(
        children: [
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: SizedBox(
                height: 52,
                width: 64,
                child: Stack(
                  alignment: AlignmentDirectional.center,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: 12,
                        bottom: 6,
                      ),
                      child: Icon(
                        Icons.location_on,
                        size: 32,
                        color: palette.brandStrong,
                      ),
                    ),
                    Align(
                      alignment: AlignmentDirectional.bottomEnd,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: 9,
                          bottom: 7,
                        ),
                        child: Icon(
                          Icons.shield,
                          size: 22,
                          color: palette.brand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.locationPrivacyControlTitle,
            textAlign: TextAlign.center,
            style: context.texts.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.locationPrivacyControlHint,
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacySkeleton extends StatelessWidget {
  const _PrivacySkeleton();

  @override
  Widget build(BuildContext context) => const AppShimmer(
    child: ShimmerBone(width: double.infinity, height: 68, radius: 16),
  );
}
