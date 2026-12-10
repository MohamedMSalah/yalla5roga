import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/filter_chip_row.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/lists/notifications_list.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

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
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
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
              onPressed: enabled ? () => _markAll(context) : null,
              icon: const Icon(Icons.done_all_rounded),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Column(
              children: [
                Padding(
                  padding: Responsive.pagePadding().copyWith(top: 0, bottom: 8),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Selector<NotificationsProvider, (int, int)>(
                        selector: (_, provider) =>
                            (provider.filter, provider.unreadCount),
                        builder: (context, state, _) => FilterChipRow(
                          labels: [
                            l10n.all,
                            '${l10n.unread} (${l10n.n(state.$2)})',
                          ],
                          index: state.$1,
                          onChanged: context
                              .read<NotificationsProvider>()
                              .setFilter,
                        ),
                      ),
                    ],
                  ),
                ),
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
    );
  }
}
