import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';

class GroupActivityList extends StatelessWidget {
  const GroupActivityList({
    super.key,
    required this.rows,
    required this.openingId,
    required this.onOpen,
  });

  final Map<String, String> rows;
  final String? openingId;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      child: rows.isEmpty
          ? AppEmptyState(
              icon: Icons.event_available_outlined,
              message: l10n.notificationTargetUnavailable,
            )
          : ListView(
              padding: Responsive.pagePadding(),
              children: [
                for (final entry in rows.entries)
                  ListTile(
                    title: Text(l10n.digits(entry.value)),
                    onTap: openingId == null ? () => onOpen(entry.key) : null,
                    trailing: openingId == entry.key
                        ? const CircularProgressIndicator.adaptive()
                        : null,
                  ),
              ],
            ),
    );
  }
}
