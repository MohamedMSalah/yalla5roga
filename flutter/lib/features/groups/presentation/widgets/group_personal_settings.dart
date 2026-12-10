import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_info_section_card.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_location_privacy_sheet.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_privacy_card.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_status.dart';
import 'package:yalla_5roga/features/notifications/presentation/pages/notification_settings_page.dart';

class GroupPersonalSettings extends StatefulWidget {
  const GroupPersonalSettings({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupPersonalSettings> createState() => _GroupPersonalSettingsState();
}

class _GroupPersonalSettingsState extends State<GroupPersonalSettings> {
  late final int _session;

  @override
  void initState() {
    super.initState();
    final privacy = context.read<LocationPrivacyProvider>();
    _session = privacy.session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !privacy.matchesSession(_session)) return;
      privacy.ensureSettings();
      privacy.ensureGroups();
    });
  }

  @override
  Widget build(BuildContext context) {
    final privacy = context.watch<LocationPrivacyProvider>();
    final l10n = context.l10n;
    final group = privacy.groupById(widget.groupId);
    if (!privacy.matchesSession(_session)) return const SizedBox.shrink();

    final failure = privacy.groupsReadFailure ?? privacy.settingsReadFailure;
    final canEdit = group != null && privacy.displayVisibility != null;
    final loading = privacy.isLoadingGroups || privacy.isLoadingSettings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.locationPrivacyYourSettings,
            style: context.texts.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        GroupInfoSectionCard(
          title: l10n.locationPrivacyGroupNotifications,
          icon: Icons.notifications_outlined,
          inlineBody: true,
          body: Text(l10n.locationPrivacyGroupNotificationsScope),
          onTap: () => Get.to<void>(() => const NotificationSettingsPage()),
        ),
        const SizedBox(height: 8),
        GroupInfoSectionCard(
          title: l10n.locationPrivacyMyGroupTitle,
          icon: Icons.shield_outlined,
          inlineBody: true,
          body: loading && !canEdit
              ? const LinearProgressIndicator()
              : Text(
                  group == null
                      ? l10n.locationSetupUnavailable
                      : groupPrivacyStatus(context, privacy, group),
                ),
          onTap: canEdit
              ? () => GroupLocationPrivacySheet.show(context, widget.groupId)
              : null,
        ),
        const SizedBox(height: 8),
        LocationPrivacyStatus(message: l10n.locationPrivacyGroupScope),
        if (privacy.groupPending(widget.groupId)) ...[
          const SizedBox(height: 8),
          LocationPrivacyStatus(
            message: l10n.locationPrivacyPending,
            icon: Icons.cloud_upload_outlined,
          ),
        ],
        if (!canEdit && failure != null)
          TextButton(
            onPressed: loading
                ? null
                : () async {
                    await Future.wait([
                      privacy.refreshSettings(),
                      privacy.refreshGroups(),
                    ]);
                  },
            child: Text(FailureMessageMapper.localize(failure, l10n)),
          ),
      ],
    );
  }
}
