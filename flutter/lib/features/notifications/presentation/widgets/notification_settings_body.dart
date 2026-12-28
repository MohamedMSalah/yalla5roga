import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/permissions_page.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/settings_tile.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/animated_icon_switch.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/departure_reminder_preferences_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/notification_master_switch.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/preparation_time_selector.dart';

class NotificationSettingsBody extends StatelessWidget {
  const NotificationSettingsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final notifications = context.watch<NotificationsProvider>();
    final departure = context.watch<DepartureReminderPreferencesProvider>();
    final preferences = notifications.preferences;
    final busy = notifications.isSavingPreferences;
    final muted = !notifications.pushEnabled;
    final categories =
        <
          ({
            String key,
            String title,
            IconData activeIcon,
            IconData inactiveIcon,
          })
        >[
          (
            key: 'chatMessages',
            title: l.notificationMessages,
            activeIcon: Icons.chat_bubble_rounded,
            inactiveIcon: Icons.speaker_notes_off_rounded,
          ),
          (
            key: 'mentions',
            title: l.settingsMentions,
            activeIcon: Icons.alternate_email,
            inactiveIcon: Icons.alternate_email,
          ),
          (
            key: 'mentionPriority',
            title: l.settingsPriority,
            activeIcon: Icons.priority_high,
            inactiveIcon: Icons.low_priority,
          ),
          (
            key: 'attendance',
            title: l.settingsAttendance,
            activeIcon: Icons.people,
            inactiveIcon: Icons.people_outline,
          ),
          (
            key: 'reminders',
            title: l.settingsReminders,
            activeIcon: Icons.alarm,
            inactiveIcon: Icons.alarm_off,
          ),
          (
            key: 'lockScreenPreview',
            title: l.settingsPreview,
            activeIcon: Icons.visibility,
            inactiveIcon: Icons.visibility_off,
          ),
          (
            key: 'groupEvents',
            title: l.notificationGroupUpdates,
            activeIcon: Icons.groups_rounded,
            inactiveIcon: Icons.group_off_rounded,
          ),
          (
            key: 'outings',
            title: l.notificationOutings,
            activeIcon: Icons.event_available_rounded,
            inactiveIcon: Icons.event_busy_rounded,
          ),
          (
            key: 'voting',
            title: l.notificationVoting,
            activeIcon: Icons.how_to_vote_rounded,
            inactiveIcon: Icons.ballot_outlined,
          ),
          (
            key: 'invitationNotifications',
            title: l.notificationInvitations,
            activeIcon: Icons.mail_rounded,
            inactiveIcon: Icons.unsubscribe_rounded,
          ),
          (
            key: 'smartMeetup',
            title: l.notificationSmartMeetup,
            activeIcon: Icons.auto_awesome_rounded,
            inactiveIcon: Icons.auto_fix_off_rounded,
          ),
        ];
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: ListView(
            padding: Responsive.pagePadding(),
            children: [
              AppCard(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 6, 12),
                showBorder: true,
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_outlined,
                      color: context.palette.brandStrong,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.notificationMaster,
                            style: context.texts.titleMedium,
                          ),
                          Text(
                            l.notificationMasterHint,
                            style: TextStyle(
                              color: context.palette.textMuted,
                              fontSize: Responsive.fontSm,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const NotificationMasterSwitch(),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SettingsTile(
                icon: Icons.phonelink_setup,
                title: l.settingsDevicePush,
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const PermissionsPage(notificationsOnly: true),
                  ),
                ),
              ),
              Text(l.notificationCategories, style: context.texts.titleMedium),
              const SizedBox(height: 6),
              AppCard(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 6, 2),
                child: Column(
                  children: [
                    for (final (index, category) in categories.indexed) ...[
                      if (index > 0) const Divider(height: 1),
                      _SwitchRow(
                        title: category.title,
                        activeIcon: category.activeIcon,
                        inactiveIcon: category.inactiveIcon,
                        value: notifications.hasLoaded
                            ? preferences[category.key] ??
                                  (category.key != 'lockScreenPreview')
                            : null,
                        onChanged:
                            busy ||
                                muted ||
                                !notifications.hasLoaded ||
                                (category.key == "mentionPriority" &&
                                    preferences["mentions"] == false)
                            ? null
                            : (value) => notifications.updatePreferences({
                                category.key: value,
                              }),
                      ),
                    ],
                  ],
                ),
              ),
              if (muted)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 4, 0),
                  child: Text(
                    l.notificationMutedByMaster,
                    style: TextStyle(
                      color: context.palette.textMuted,
                      fontSize: Responsive.fontSm,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 6, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SwitchRow(
                      title: l.departureReminders,
                      subtitle: l.notificationDepartureHint,
                      activeIcon: Icons.alarm_on_rounded,
                      inactiveIcon: Icons.alarm_off_rounded,
                      value: departure.value?.enabled,
                      onChanged:
                          muted ||
                              !notifications.hasLoaded ||
                              preferences['reminders'] == false ||
                              departure.busy ||
                              departure.value == null
                          ? null
                          : (enabled) => departure.update(enabled: enabled),
                    ),
                    if (departure.value?.enabled == true) ...[
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          10,
                          12,
                          0,
                        ),
                        child: PreparationTimeSelector(
                          minutes: departure.value!.bufferMinutes,
                          onChanged:
                              muted ||
                                  !notifications.hasLoaded ||
                                  preferences['reminders'] == false ||
                                  departure.busy
                              ? null
                              : (minutes) =>
                                    departure.update(bufferMinutes: minutes),
                        ),
                      ),
                    ],
                    if (departure.failure case final failure?)
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          8,
                          12,
                          0,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                FailureMessageMapper.localize(failure, l),
                              ),
                            ),
                            TextButton(
                              onPressed: departure.load,
                              child: Text(l.retry),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.activeIcon,
    required this.inactiveIcon,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData activeIcon;
  final IconData inactiveIcon;
  final bool? value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(title, style: context.texts.bodyMedium),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: context.palette.textMuted,
                    fontSize: Responsive.fontSm,
                  ),
                ),
            ],
          ),
        ),
        AnimatedIconSwitch(
          value: value,
          semanticLabel: title,
          semanticValue: value == null ? context.l10n.loadingPreferences : null,
          activeIcon: activeIcon,
          inactiveIcon: inactiveIcon,
          onChanged: onChanged,
        ),
      ],
    ),
  );
}
