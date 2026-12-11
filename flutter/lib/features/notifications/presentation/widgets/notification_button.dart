import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/widgets/notification_bell_button.dart';
import 'package:yalla_5roga/features/notifications/presentation/pages/notifications_page.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

class NotificationButton extends StatelessWidget {
  const NotificationButton({super.key, this.showUnreadDot = false, this.size});

  final bool showUnreadDot;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final unread = context.select((NotificationsProvider provider) {
      final count = provider.unreadCount;
      return showUnreadDot && count > 0 ? 1 : count;
    });
    return NotificationBellButton(
      unreadCount: unread,
      showUnreadDot: showUnreadDot,
      size: size,
      onTap: () => Get.to(() => const NotificationsPage()),
    );
  }
}
