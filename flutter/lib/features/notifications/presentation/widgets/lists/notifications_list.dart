import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/cards/notification_card.dart';

/// Notifications feed: today / earlier titles + cards / empty state.
class NotificationsList extends StatelessWidget {
  const NotificationsList({super.key, required this.onOpen});

  final ValueChanged<NotificationItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (loaded, filter) = context.select(
      (NotificationsProvider provider) => (provider.hasLoaded, provider.filter),
    );
    final rows = context.select(
      (NotificationsProvider provider) => provider.visibleRows,
    );
    final unreadOnly = filter == 1;

    final today = rows.where((row) => !row.earlier);
    final earlier = rows.where((row) => row.earlier);
    final entries = <_NotificationEntry>[
      if (today.isNotEmpty) ...[
        _NotificationEntry.header(
          const ValueKey('header:today'),
          l10n.today.toUpperCase(),
        ),
        for (final row in today)
          _NotificationEntry.item(row.id, showAction: true),
      ],
      if (earlier.isNotEmpty) ...[
        _NotificationEntry.header(
          const ValueKey('header:earlier'),
          l10n.earlier.toUpperCase(),
          topGap: today.isNotEmpty,
        ),
        for (final row in earlier) _NotificationEntry.item(row.id),
      ],
    ];
    final indices = {
      for (var index = 0; index < entries.length; index++)
        entries[index].key: index,
    };

    return ListView.builder(
      key: const PageStorageKey('notifications:scroll'),
      padding: Responsive.pagePadding(),
      itemCount: entries.isEmpty && loaded ? 1 : entries.length,
      findChildIndexCallback: (key) => indices[key],
      itemBuilder: (context, index) {
        if (entries.isEmpty) {
          return AppEmptyState(
            icon: unreadOnly
                ? Icons.mark_email_read_outlined
                : Icons.notifications_none_outlined,
            message: unreadOnly
                ? l10n.noUnreadNotifications
                : l10n.noNotifications,
            subtitle: unreadOnly
                ? l10n.noUnreadNotificationsHint
                : l10n.noNotificationsHint,
            compact: true,
          );
        }
        final entry = entries[index];
        if (entry.isHeader) {
          return Padding(
            key: entry.key,
            padding: EdgeInsets.only(
              top: entry.topGap ? Responsive.spaceLg : 0,
              bottom: Responsive.spaceSm,
            ),
            child: Text(
              entry.header!,
              style: TextStyle(
                color: context.palette.textMuted,
                fontSize: Responsive.fontCaption,
                fontWeight: FontWeight.w800,
              ),
            ),
          );
        }

        return _NotificationRow(
          key: entry.key,
          id: entry.id!,
          showAction: entry.showAction,
          onOpen: onOpen,
        );
      },
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required super.key,
    required this.id,
    required this.showAction,
    required this.onOpen,
  });

  final String id;
  final bool showAction;
  final ValueChanged<NotificationItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final item = context.select(
      (NotificationsProvider provider) => provider.item(id),
    );
    if (item == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: NotificationCard(
        title: _title(context, item),
        icon: _icon(item),
        body: item.body,
        time: l10n.formatRelative(item.createdAt, fallback: item.time),
        unread: item.unread,
        image: item.image,
        actionLabel: showAction && item.action ? l10n.voteNow : null,
        onAction: showAction && item.action ? () => onOpen(item) : null,
        onTap: () => onOpen(item),
      ),
    );
  }
}

String _title(BuildContext context, NotificationItem item) {
  final type = '${item.eventType ?? ''} ${item.type ?? ''}';
  if (type.contains('chat')) return context.l10n.outingChat;
  if (type.contains('invit')) return context.l10n.invitations;
  if (type.contains('vote') ||
      type.contains('voting') ||
      type.contains('winner')) {
    return context.l10n.voting;
  }
  if (type.contains('arrival') ||
      type.contains('attendance') ||
      type.contains('rsvp')) {
    return context.l10n.attendanceTitle;
  }
  if (type.contains('group') || type.contains('member')) {
    return context.l10n.groupsTitle;
  }
  if (item.outingId != null) return context.l10n.outingsTitle;
  return context.l10n.notifications;
}

IconData _icon(NotificationItem item) {
  final type = '${item.eventType ?? ''} ${item.type ?? ''}';
  if (type.contains('chat')) return Icons.chat_bubble_outline_rounded;
  if (type.contains('invit')) return Icons.mail_outline_rounded;
  if (type.contains('vote') ||
      type.contains('voting') ||
      type.contains('winner')) {
    return Icons.how_to_vote_outlined;
  }
  if (type.contains('arrival')) return Icons.location_on_outlined;
  if (type.contains('attendance') || type.contains('rsvp')) {
    return Icons.event_available_outlined;
  }
  if (type.contains('group') || type.contains('member')) {
    return Icons.group_outlined;
  }
  return Icons.event_outlined;
}

class _NotificationEntry {
  const _NotificationEntry._({
    required this.key,
    this.header,
    this.id,
    this.showAction = false,
    this.topGap = false,
  });

  factory _NotificationEntry.header(
    Key key,
    String label, {
    bool topGap = false,
  }) {
    return _NotificationEntry._(key: key, header: label, topGap: topGap);
  }

  factory _NotificationEntry.item(String id, {bool showAction = false}) {
    return _NotificationEntry._(
      key: ValueKey('notification:$id'),
      id: id,
      showAction: showAction,
    );
  }

  final Key key;
  final String? header;
  final String? id;
  final bool showAction;
  final bool topGap;

  bool get isHeader => header != null;
}
