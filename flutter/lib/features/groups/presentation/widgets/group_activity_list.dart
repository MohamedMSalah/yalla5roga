import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_avatar_stack.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';

class GroupActivityRowItem {
  const GroupActivityRowItem({
    required this.outingId,
    required this.title,
    required this.kind,
    this.subtitle,
    this.unreadCount = 0,
    this.memberAvatars = const [],
  });

  final String outingId;
  final String title;
  final GroupActivityKind kind;
  final String? subtitle;
  final int unreadCount;
  final List<String> memberAvatars;
}

class GroupActivityList extends StatelessWidget {
  const GroupActivityList({
    super.key,
    required this.items,
    required this.openingId,
    required this.onOpen,
  });

  final List<GroupActivityRowItem> items;
  final String? openingId;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      child: items.isEmpty
          ? Padding(
              padding: Responsive.pagePadding(),
              child: Center(
                child: AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: AppPalette.actionGradient,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 26,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        l10n.notificationTargetUnavailable,
                        textAlign: TextAlign.center,
                        style: context.texts.titleMedium?.copyWith(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: Responsive.pagePadding(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _GroupActivityCard(
                item: items[index],
                opening: openingId == items[index].outingId,
                disabled: openingId != null,
                onTap: () => onOpen(items[index].outingId),
              ),
            ),
    );
  }
}

class _GroupActivityCard extends StatelessWidget {
  const _GroupActivityCard({
    required this.item,
    required this.opening,
    required this.disabled,
    required this.onTap,
  });

  final GroupActivityRowItem item;
  final bool opening;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final (gradient, icon) = switch (item.kind) {
      GroupActivityKind.chat => (
        AppPalette.actionGradient,
        Icons.chat_bubble_rounded,
      ),
      GroupActivityKind.voting => (
        AppPalette.sunsetGradient,
        Icons.how_to_vote_rounded,
      ),
      GroupActivityKind.outing => (
        AppPalette.tealGlowGradient,
        Icons.event_rounded,
      ),
    };
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: disabled ? null : onTap,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 22, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.digits(item.title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                if (item.subtitle case final sub?
                    when sub.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    l10n.digits(sub),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall?.copyWith(
                      fontSize: 13,
                      color: p.textSecondary,
                    ),
                  ),
                ],
                if (item.memberAvatars.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  AppAvatarStack(
                    urls: item.memberAvatars,
                    size: 22,
                    maxVisible: 4,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (opening)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator.adaptive(strokeWidth: 2.2),
            )
          else ...[
            if (item.unreadCount > 0) ...[
              Container(
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.sunsetCoral,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  item.unreadCount > 99
                      ? '${l10n.n(99)}+'
                      : l10n.n(item.unreadCount),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Icon(context.chevronForward, size: 20, color: p.textSecondary),
          ],
        ],
      ),
    );
  }
}
