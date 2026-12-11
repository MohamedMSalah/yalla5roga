import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

class NotificationsAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const NotificationsAppBar({super.key, required this.onMarkAll});

  final VoidCallback onMarkAll;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppBar(
      centerTitle: true,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.notifications, style: context.texts.titleMedium),
          Selector<NotificationsProvider, int>(
            selector: (_, provider) => provider.unreadCount,
            builder: (context, count, _) => Text(
              l10n.unreadUpdates(count),
              style: context.texts.labelSmall,
            ),
          ),
        ],
      ),
      actions: [
        Selector<NotificationsProvider, bool>(
          selector: (_, provider) =>
              provider.unreadCount > 0 && !provider.isUpdating,
          builder: (context, enabled, _) => IconButton(
            tooltip: l10n.markAllRead,
            onPressed: enabled ? onMarkAll : null,
            icon: const Icon(Icons.done_all_rounded),
          ),
        ),
      ],
    );
  }
}
