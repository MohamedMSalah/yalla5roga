import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/lists/notifications_list.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/notifications_app_bar.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/notifications_filter_bar.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  Future<void> _open(BuildContext context, NotificationItem item) =>
      context.read<FcmProvider>().openInboxItem(item);

  Future<void> _markAll(BuildContext context) async {
    final l10n = context.l10n;
    final marked = await context.read<NotificationsProvider>().markAllRead();
    if (marked && context.mounted) {
      AppSnackBar.show(l10n.allNotificationsRead);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textScaler = MediaQuery.textScalerOf(context);
    final unreadCount = context.select(inboxUnreadRows);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: NotificationsAppBar(
        toolbarHeight: 48 + textScaler.scale(26),
        unreadCount: unreadCount,
        onMarkAll: () => _markAll(context),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.background,
          gradient: RadialGradient(
            center: const AlignmentDirectional(0.75, -0.65),
            radius: 0.8,
            colors: [
              palette.brandSoft.withValues(alpha: palette.isDark ? 0.62 : 0.85),
              palette.background,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
              child: Column(
                children: [
                  NotificationsFilterBar(unreadCount: unreadCount),
                  Expanded(
                    child: NotificationsList(
                      onOpen: (item) => _open(context, item),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
