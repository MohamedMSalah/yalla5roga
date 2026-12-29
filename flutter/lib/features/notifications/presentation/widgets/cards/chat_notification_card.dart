import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

/// The latest message in an outing chat's notification stack.
class ChatNotificationCard extends StatelessWidget {
  const ChatNotificationCard({
    super.key,
    required this.messages,
    required this.expanded,
    required this.onToggle,
    required this.onOpen,
  });

  final List<NotificationItem> messages;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final latest = messages.first;
    final outingId = latest.outingId;
    final outing = outingId == null
        ? null
        : context.select(
            (OutingsProvider? provider) => provider?.findById(outingId),
          );
    final groupId = latest.groupId ?? outing?.groupId;
    final group = groupId == null
        ? null
        : context.select(
            (GroupsProvider? provider) => provider?.findById(groupId),
          );

    final venue = outing?.location?.name ?? _payloadText(latest, 'venueName');
    final outingName =
        _payloadText(latest, 'conversationTitle') ??
        _payloadText(latest, 'outingTitle') ??
        outing?.title ??
        _legacyTitleParts(latest).$2;
    final groupName = group?.name ?? _payloadText(latest, 'groupName');

    final avatars = <String>[];
    final seenSenders = <String>{};
    var unread = 0;
    for (final message in messages) {
      if (message.unread) unread++;
      if (avatars.length == 2) continue;
      final senderId = _payloadText(message, 'senderId');
      final senderKey = senderId ?? _senderName(message) ?? '';
      if (!seenSenders.add(senderKey)) continue;
      avatars.add(
        message.image ??
            (senderId == null ? null : group?.memberById(senderId)?.avatar) ??
            '',
      );
    }

    final stacked = messages.length > 1 && !expanded;
    const radius = BorderRadius.all(Radius.circular(AppRadii.card));
    return Padding(
      padding: EdgeInsets.only(bottom: stacked ? 26 : 12),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The exposed edges echo the number of additional message layers.
          if (stacked) ...[
            if (messages.length > 2)
              Positioned.fill(
                left: 18,
                right: 18,
                top: 14,
                bottom: -14,
                child: _StackEdge(radius: radius),
              ),
            Positioned.fill(
              left: 10,
              right: 10,
              top: 7,
              bottom: -7,
              child: _StackEdge(radius: radius),
            ),
          ],
          Material(
            color: palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      top: 10,
                      start: 7,
                    ),
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        onTap: onOpen,
                        behavior: HitTestBehavior.opaque,
                        child: _ChatAvatars(
                          avatars: avatars,
                          count: messages.length,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          borderRadius: radius,
                          onTap: onOpen,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              6,
                              10,
                              8,
                              10,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _ChatHeadline(
                                  title: l10n.outingChat,
                                  time: _relativeTime(context, latest),
                                ),
                                if (outingName?.isNotEmpty == true ||
                                    venue?.isNotEmpty == true ||
                                    groupName?.isNotEmpty == true)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (venue?.isNotEmpty == true)
                                          _TopicPill(
                                            label: venue!,
                                            icon: Icons.place_rounded,
                                            warm: true,
                                          )
                                        else if (outingName?.isNotEmpty == true)
                                          _TopicPill(
                                            label: outingName!,
                                            icon: Icons.event_outlined,
                                            warm: true,
                                          ),
                                        if (groupName?.isNotEmpty == true)
                                          _TopicPill(
                                            label: groupName!,
                                            icon: Icons.group_rounded,
                                          ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(child: _PreviewText(item: latest)),
                                    if (unread > 0) ...[
                                      const SizedBox(width: 7),
                                      _UnreadCount(count: unread),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (messages.length > 1)
                          Semantics(
                            expanded: expanded,
                            child: TextButton(
                              onPressed: onToggle,
                              style: TextButton.styleFrom(
                                foregroundColor: palette.textMuted,
                                minimumSize: const Size(48, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      expanded
                                          ? l10n.showFewerNotificationMessages
                                          : l10n.moreNotificationMessages(
                                              messages.length - 1,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    expanded
                                        ? Icons.expand_less_rounded
                                        : Icons.expand_more_rounded,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An older message revealed immediately beneath the conversation's card.
class ChatNotificationMessageRow extends StatelessWidget {
  const ChatNotificationMessageRow({
    super.key,
    required this.item,
    required this.onOpen,
  });

  final NotificationItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: palette.border),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (item.unread) ...[
                      Icon(Icons.circle, size: 7, color: palette.brandStrong),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        _relativeTime(context, item),
                        style: context.texts.labelMedium?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _PreviewText(item: item),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatHeadline extends StatelessWidget {
  const _ChatHeadline({required this.title, required this.time});

  final String title;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(flex: 3, child: Text(title, style: context.texts.titleMedium)),
        if (time.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              time,
              textAlign: TextAlign.end,
              style: context.texts.labelMedium?.copyWith(
                color: context.palette.textMuted,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TopicPill extends StatelessWidget {
  const _TopicPill({
    required this.label,
    required this.icon,
    this.warm = false,
  });

  final String label;
  final IconData icon;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = warm ? palette.warning : palette.textSecondary;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: StadiumBorder(
          side: warm ? BorderSide.none : BorderSide(color: palette.border),
        ),
        color: warm ? palette.warningSoft : palette.surfaceMuted,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewText extends StatelessWidget {
  const _PreviewText({required this.item});

  final NotificationItem item;

  @override
  Widget build(BuildContext context) {
    final sender = _senderName(item);
    final body = item.body.trim();
    final preview = switch ((sender, body)) {
      (final name?, '') => name,
      (final name?, final text) => '\u2068$name\u2069: \u2068$text\u2069',
      (_, '') => item.title ?? '',
      (_, final text) => text,
    };
    return Text(
      preview,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: context.texts.bodyMedium?.copyWith(
        color: context.palette.textPrimary,
      ),
    );
  }
}

class _ChatAvatars extends StatelessWidget {
  const _ChatAvatars({required this.avatars, required this.count});

  final List<String> avatars;
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    const size = 36.0;
    Widget portrait(String url) => Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: palette.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: palette.isDark ? AppColors.brand500 : palette.brand,
          width: 2,
        ),
        boxShadow: palette.isDark
            ? [BoxShadow(color: palette.brandSoft, blurRadius: 10)]
            : null,
      ),
      child: AppNetworkImage.avatar(
        url: url,
        width: size,
        height: size,
        radius: size / 2,
      ),
    );

    if (count == 1) return portrait(avatars.first);

    return SizedBox(
      width: 59,
      height: 61,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PositionedDirectional(top: 0, end: 0, child: portrait(avatars.first)),
          if (avatars.length > 1)
            PositionedDirectional(
              top: 16,
              start: 0,
              child: portrait(avatars[1]),
            ),
          PositionedDirectional(
            bottom: 0,
            end: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.brandSoft,
                border: Border.all(color: palette.surface, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  '+${context.l10n.n(count)}',
                  style: context.texts.labelSmall?.copyWith(
                    color: palette.brandStrong,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnreadCount extends StatelessWidget {
  const _UnreadCount({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: context.l10n.unreadNotifications(count),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: palette.brandSoft,
          shape: StadiumBorder(
            side: BorderSide(color: palette.brandSoftBorder),
          ),
          shadows: palette.isDark
              ? [BoxShadow(color: palette.brandSoft, blurRadius: 10)]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            context.l10n.n(count),
            style: context.texts.labelMedium?.copyWith(
              color: palette.brandStrong,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _StackEdge extends StatelessWidget {
  const _StackEdge({required this.radius});
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: radius,
        border: Border.all(color: palette.border),
      ),
    );
  }
}

String _relativeTime(BuildContext context, NotificationItem item) {
  final l10n = context.l10n;
  return l10n.digits(l10n.formatRelative(item.createdAt, fallback: item.time));
}

String? _senderName(NotificationItem item) =>
    _payloadText(item, 'senderName') ?? _legacyTitleParts(item).$1;

(String?, String?) _legacyTitleParts(NotificationItem item) {
  final title = item.title?.trim() ?? '';
  final separator = title.indexOf(' — ');
  return separator < 0
      ? (null, null)
      : (title.substring(0, separator), title.substring(separator + 3));
}

String? _payloadText(NotificationItem item, String key) {
  final value = item.payload[key];
  return value is String && value.trim().isNotEmpty ? value.trim() : null;
}
