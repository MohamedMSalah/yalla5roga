import 'package:flutter/material.dart';

import 'notification_settings_page.dart';

/// Kept as a compatibility route for older departure-reminder deep links.
/// All notification and departure timing controls now live in one place.
class DepartureReminderSettingsPage extends StatelessWidget {
  const DepartureReminderSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => const NotificationSettingsPage();
}
