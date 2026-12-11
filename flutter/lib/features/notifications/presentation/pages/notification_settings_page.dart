import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

import '../../domain/repositories/location_travel_notification_repository.dart';
import '../providers/departure_reminder_preferences_provider.dart';
import '../providers/notifications_provider.dart';

import 'package:yalla_5roga/features/notifications/presentation/widgets/notification_settings_body.dart';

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
      if (mounted) context.read<NotificationsProvider>().refreshPreferences();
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
              child: const NotificationSettingsBody(),
            ),
    );
  }
}
