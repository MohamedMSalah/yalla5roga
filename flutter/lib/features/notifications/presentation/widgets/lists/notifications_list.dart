import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/cards/chat_notification_card.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/cards/notification_card.dart';
import 'package:yalla_5roga/features/notifications/presentation/widgets/notifications_skeleton.dart';

/// Notifications feed: today / earlier titles + cards / empty state.
class NotificationsList extends StatefulWidget {
  const NotificationsList({super.key, required this.onOpen});

  final ValueChanged<NotificationItem> onOpen;

  @override
  State<NotificationsList> createState() => _NotificationsListState();
}

class _NotificationsListState extends State<NotificationsList> {
  Key? _expandedStack;

  List<_NotificationEntry> _section(
    List<NotificationItem> items, {
    required String name,
    required String label,
    required bool earlier,
    bool topGap = false,
  }) {
    if (items.isEmpty) return const [];
    final conversations = <String, List<NotificationItem>>{};
    final entries = [
      _NotificationEntry(
        key: ValueKey('header:$name'),
        header: label,
        topGap: topGap,
      ),
    ];
    for (final item in items) {
      if (!_isChat(item)) {
        entries.add(
          _NotificationEntry(
            key: ValueKey('notification:${item.id}'),
            item: item,
            showAction: !earlier,
          ),
        );
        continue;
      }
      final outingId = _chatOutingId(item);
      final conversationKey = outingId == null
          ? 'message:${item.id}'
          : 'outing:$outingId';
      final conversation = conversations.putIfAbsent(conversationKey, () {
        final messages = <NotificationItem>[];
        entries.add(
          _NotificationEntry(
            key: ValueKey('chat:$name:$conversationKey'),
            conversation: messages,
          ),
        );
        return messages;
      });
      conversation.add(item);
    }
    return [
      for (final entry in entries) ...[
        entry,
        if (_expandedStack == entry.key && entry.conversation != null)
          for (final item in entry.conversation!.skip(1))
            _NotificationEntry(
              key: ValueKey('chat-preview:${item.id}'),
              item: item,
              chatPreview: true,
            ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (showSkeleton, filter) = context.select(
      (NotificationsProvider provider) =>
          (provider.isHydrating, provider.filter),
    );
    final items = context.select(
      (NotificationsProvider provider) => provider.visible,
    );
    final unreadOnly = filter == 1;

    final today = <NotificationItem>[];
    final earlier = <NotificationItem>[];
    for (final item in items) {
      (item.isEarlier ? earlier : today).add(item);
    }
    final entries = <_NotificationEntry>[
      ..._section(today, name: 'today', label: l10n.today, earlier: false),
      ..._section(
        earlier,
        name: 'earlier',
        label: l10n.earlier,
        earlier: true,
        topGap: today.isNotEmpty,
      ),
    ];
    final indices = {
      for (var index = 0; index < entries.length; index++)
        entries[index].key: index,
    };

    return ListView.builder(
      key: const PageStorageKey('notifications:scroll'),
      padding: Responsive.pagePadding(),
      itemCount: entries.isEmpty ? 1 : entries.length,
      findChildIndexCallback: (key) => indices[key],
      itemBuilder: (context, index) {
        if (entries.isEmpty) {
          if (showSkeleton) return const NotificationsSkeleton();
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
        if (entry.header case final label?) {
          return Padding(
            key: entry.key,
            padding: EdgeInsets.only(
              top: entry.topGap ? Responsive.spaceLg : 0,
              bottom: Responsive.spaceMd,
            ),
            child: Row(
              children: [
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      label.toUpperCase(),
                      style: context.texts.labelMedium?.copyWith(
                        color: context.palette.textMuted,
                        letterSpacing: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Divider(color: context.palette.border)),
              ],
            ),
          );
        }

        if (entry.conversation case final messages?) {
          final expanded = _expandedStack == entry.key;
          return ChatNotificationCard(
            key: entry.key,
            messages: messages,
            expanded: expanded,
            onToggle: () =>
                setState(() => _expandedStack = expanded ? null : entry.key),
            onOpen: () => widget.onOpen(messages.first),
          );
        }

        final item = entry.item!;
        if (entry.chatPreview) {
          return ChatNotificationMessageRow(
            key: entry.key,
            item: item,
            onOpen: () => widget.onOpen(item),
          );
        }
        return _NotificationRow(
          key: entry.key,
          item: item,
          showAction: entry.showAction,
          onOpen: widget.onOpen,
        );
      },
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required super.key,
    required this.item,
    required this.showAction,
    required this.onOpen,
  });

  final NotificationItem item;
  final bool showAction;
  final ValueChanged<NotificationItem> onOpen;

  @override
  Widget build(BuildContext context) {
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

bool _isChat(NotificationItem item) =>
    item.eventType?.contains('chat') == true ||
    item.type?.contains('chat') == true;

String? _chatOutingId(NotificationItem item) {
  final id = item.outingId;
  return _isChat(item) && id != null && id.isNotEmpty ? id : null;
}

/// Count each visible conversation stack once. Preserve any unread count from
/// the backing feed that isn't represented by a loaded row yet.
int inboxUnreadRows(NotificationsProvider provider) {
  final conversations = <(String, bool)>{};
  var unreadRows = 0;
  var duplicateMessages = 0;
  for (final item in provider.items) {
    if (!item.unread) continue;
    final outingId = _chatOutingId(item);
    if (outingId != null && !conversations.add((outingId, item.isEarlier))) {
      duplicateMessages++;
    } else {
      unreadRows++;
    }
  }
  final reportedRows = provider.unreadCount - duplicateMessages;
  return reportedRows > unreadRows ? reportedRows : unreadRows;
}

class _NotificationEntry {
  const _NotificationEntry({
    required this.key,
    this.header,
    this.item,
    this.conversation,
    this.chatPreview = false,
    this.showAction = false,
    this.topGap = false,
  });

  final Key key;
  final String? header;
  final NotificationItem? item;
  final List<NotificationItem>? conversation;
  final bool chatPreview;
  final bool showAction;
  final bool topGap;
}
