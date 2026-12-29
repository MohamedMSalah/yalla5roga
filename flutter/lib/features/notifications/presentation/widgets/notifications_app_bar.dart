import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

class NotificationsAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const NotificationsAppBar({
    super.key,
    required this.toolbarHeight,
    required this.unreadCount,
    required this.onMarkAll,
  });

  final double toolbarHeight;
  final int unreadCount;
  final VoidCallback onMarkAll;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return AppBar(
      toolbarHeight: toolbarHeight,
      centerTitle: true,
      backgroundColor: Colors.transparent,
      foregroundColor: palette.brandStrong,
      systemOverlayStyle: palette.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleSpacing: 0,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.notifications,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.titleLarge?.copyWith(
                fontSize: 22,
                color: palette.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.unreadNotifications(unreadCount),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium?.copyWith(color: palette.textMuted),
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
        const SizedBox(width: 8),
      ],
    );
  }
}
