import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_info_section_card.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_location_privacy_sheet.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_privacy_card.dart';
import 'package:yalla_5roga/core/widgets/app_status_card.dart';
import 'package:yalla_5roga/features/notifications/presentation/pages/notification_settings_page.dart';

class GroupPersonalSettings extends StatefulWidget {
  const GroupPersonalSettings({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupPersonalSettings> createState() => _GroupPersonalSettingsState();
}

class _GroupPersonalSettingsState extends State<GroupPersonalSettings> {
  late final int _session;
  bool _openingPrivacy = false;

  @override
  void initState() {
    super.initState();
    final privacy = context.read<LocationPrivacyProvider>();
    _session = privacy.session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !privacy.matchesSession(_session)) return;
      unawaited(privacy.observeGroupPrivacy());
    });
  }

  Future<void> _openPrivacy(LocationPrivacyProvider privacy) async {
    if (_openingPrivacy) return;
    _openingPrivacy = true;
    final groupId = widget.groupId;
    try {
      await privacy.observeGroupPrivacy();
      if (!mounted || !privacy.matchesSession(_session)) return;
      await Future.wait([
        if (privacy.settings == null) privacy.refreshSettings(),
        if (privacy.groupById(groupId) == null) privacy.refreshGroups(),
      ]);
      if (!mounted ||
          widget.groupId != groupId ||
          !privacy.matchesSession(_session) ||
          privacy.displayVisibility == null ||
          privacy.groupById(groupId) == null) {
        return;
      }
      await GroupLocationPrivacySheet.show(context, groupId);
    } finally {
      _openingPrivacy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final privacy = context.watch<LocationPrivacyProvider>();
    final l10n = context.l10n;
    final group = privacy.groupById(widget.groupId);
    if (!privacy.matchesSession(_session)) return const SizedBox.shrink();

    final failure = privacy.groupsReadFailure ?? privacy.settingsReadFailure;
    final hasVisibility =
        group != null && privacy.groupVisibility(group) != null;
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
          body: loading && !hasVisibility
              ? const LinearProgressIndicator()
              : Text(
                  hasVisibility
                      ? groupPrivacyStatus(context, privacy, group)
                      : failure == null
                      ? l10n.locationPrivacyLoad
                      : FailureMessageMapper.localize(failure, l10n),
                ),
          onTap: loading && !hasVisibility ? null : () => _openPrivacy(privacy),
        ),
        const SizedBox(height: 8),
        AppStatusCard(message: l10n.locationPrivacyGroupScope),
        if (group != null && privacy.groupPrivacyPending(group)) ...[
          const SizedBox(height: 8),
          AppStatusCard(
            message: l10n.locationPrivacyPending,
            icon: Icons.cloud_upload_outlined,
          ),
        ],
      ],
    );
  }
}
