import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/app_switch.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

import '../../domain/repositories/location_travel_notification_repository.dart';
import '../providers/departure_reminder_preferences_provider.dart';
import '../providers/notifications_provider.dart';
import '../widgets/notification_master_switch.dart';
import '../widgets/preparation_time_selector.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({super.key});

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationsProvider>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final auth = context.watch<AuthProvider>();
    final account = auth.isAuthenticated ? auth.user?.id : null;
    return Scaffold(
      appBar: AppBar(title: Text(l.notifications)),
      body: account == null
          ? Center(child: Text(l.errorSessionExpired))
          : ChangeNotifierProvider(
              key: ValueKey(account),
              create: (context) => DepartureReminderPreferencesProvider(
                context.read<LocationTravelNotificationRepository>(),
                account,
                () => auth.isAuthenticated && auth.user?.id == account,
              )..load(),
              child: const _NotificationSettingsBody(),
            ),
    );
  }
}

class _NotificationSettingsBody extends StatelessWidget {
  const _NotificationSettingsBody();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final notifications = context.watch<NotificationsProvider>();
    final departure = context.watch<DepartureReminderPreferencesProvider>();
    final preferences = notifications.preferences;
    final busy = notifications.isSavingPreferences;
    final muted = !notifications.pushEnabled;
    final categories = <(String, String, IconData)>[
      ('chatMessages', l.notificationMessages, Icons.chat_bubble_outline),
      ('groupEvents', l.notificationGroupUpdates, Icons.groups_outlined),
      ('outings', l.notificationOutings, Icons.event_outlined),
      ('voting', l.notificationVoting, Icons.how_to_vote_outlined),
      ('invitationNotifications', l.notificationInvitations, Icons.mail_outline),
      ('smartMeetup', l.notificationSmartMeetup, Icons.auto_awesome_outlined),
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
                      Icons.notifications_active_outlined,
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
              Text(l.notificationCategories, style: context.texts.titleMedium),
              const SizedBox(height: 6),
              AppCard(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 6, 2),
                child: Column(
                  children: [
                    for (var i = 0; i < categories.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _SwitchRow(
                        icon: categories[i].$3,
                        title: categories[i].$2,
                        value: preferences[categories[i].$1] ?? true,
                        onChanged: busy || muted
                            ? null
                            : (value) => notifications.updatePreferences({
                                categories[i].$1: value,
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
                      icon: Icons.alarm_outlined,
                      title: l.departureReminders,
                      subtitle: l.notificationDepartureHint,
                      value: departure.value?.enabled ?? false,
                      onChanged:
                          muted ||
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
                          onChanged: muted || departure.busy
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
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Icon(icon, size: 18, color: context.palette.brandStrong),
        const SizedBox(width: 12),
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
        AppSwitch(value: value, onChanged: onChanged),
      ],
    ),
  );
}
