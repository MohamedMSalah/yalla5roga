import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/filter_chip_row.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

class NotificationsFilterBar extends StatelessWidget {
  const NotificationsFilterBar({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: Responsive.pagePadding().copyWith(top: 0, bottom: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Selector<NotificationsProvider, (int, int)>(
            selector: (_, provider) => (provider.filter, provider.unreadCount),
            builder: (context, state, _) => FilterChipRow(
              labels: [l10n.all, '${l10n.unread} (${l10n.n(state.$2)})'],
              index: state.$1,
              onChanged: context.read<NotificationsProvider>().setFilter,
            ),
          ),
        ],
      ),
    );
  }
}
