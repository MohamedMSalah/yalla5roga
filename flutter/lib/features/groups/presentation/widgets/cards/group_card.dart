import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_avatar_stack.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/planning_cover.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/groups_style.dart';

import 'group_activity_indicators.dart';

typedef GroupCardMessage = ({String sender, String body, DateTime? time});

class GroupCard extends StatelessWidget {
  const GroupCard({
    super.key,
    required this.groupId,
    required this.name,
    required this.bio,
    required this.image,
    required this.members,
    required this.outings,
    required this.onTap,
    this.isOwner = false,
    this.memberAvatars = const [],
    this.message,
    this.activity = (chat: 0, outings: 0, voting: 0),
    this.onActivity,
  });

  final String groupId;
  final String name;
  final String bio;
  final String image;
  final int? members;
  final int? outings;
  final VoidCallback onTap;
  final bool isOwner;
  final List<String> memberAvatars;
  final GroupCardMessage? message;
  final GroupActivityCounts activity;
  final ValueChanged<GroupActivityKind>? onActivity;

  Color _accentForGroup() {
    const accents = [
      AppColors.vividViolet,
      Color(0xFFF59E0B),
      AppColors.emeraldMint,
      AppColors.vividMagenta,
      AppColors.skyTeal,
    ];
    final hash = groupId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return accents[hash % accents.length];
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final description = bio.trim();
    final largerText = MediaQuery.textScalerOf(context).scale(17) > 23;
    final accent = _accentForGroup();
    final unread = activity.chat + activity.outings + activity.voting;
    final statParts = [
      if (members case final count?) l10n.groupMembersCount(count),
      if (outings case final count?) l10n.groupOutingsCount(count),
    ];
    return DecoratedBox(
      decoration: GroupsStyle.panel(palette, GroupsStyle.cardRadius),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(GroupsStyle.cardRadius),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: GroupsStyle.cardHeight,
            ),
            padding: const EdgeInsetsDirectional.fromSTEB(
              12,
              GroupsStyle.cardVerticalPadding,
              14,
              GroupsStyle.cardVerticalPadding,
            ),
            child: Row(
              children: [
                AppHero(
                  tag: HeroTags.groupCover(groupId),
                  url: image,
                  radius: 16,
                  child: Container(
                    width: GroupsStyle.imageSize,
                    height: GroupsStyle.imageSize,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: palette.isDark
                          ? accent.withValues(alpha: 0.16)
                          : accent.withValues(alpha: 0.12),
                      border: Border.all(
                        color: accent.withValues(
                          alpha: palette.isDark ? 0.55 : 0.42,
                        ),
                        width: 1.4,
                      ),
                      boxShadow: palette.isDark
                          ? [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.25),
                                blurRadius: 12,
                                spreadRadius: -2,
                              ),
                            ]
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: image.trim().isNotEmpty
                        ? PlanningCover(
                            url: image,
                            art: PlanningCoverArt.group,
                            width: GroupsStyle.imageSize,
                            height: GroupsStyle.imageSize,
                            radius: 14,
                          )
                        : Icon(
                            Icons.groups_rounded,
                            size: 28,
                            color: palette.isDark ? accent : accent,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              l10n.digits(name),
                              maxLines: largerText ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: GroupsStyle.text(
                                context,
                                17,
                                palette.textPrimary,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (isOwner) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.workspace_premium_rounded,
                              size: 18,
                              color: AppColors.warmGold,
                            ),
                          ],
                          if (unread > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              constraints: const BoxConstraints(
                                minWidth: 22,
                                minHeight: 22,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: AppColors.sunsetCoral,
                                shape: BoxShape.rectangle,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(999),
                                ),
                              ),
                              child: Text(
                                unread > 99 ? '${l10n.n(99)}+' : l10n.n(unread),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          l10n.digits(description),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GroupsStyle.text(
                            context,
                            13,
                            palette.textSecondary,
                          ),
                        ),
                      ],
                      if (memberAvatars.isNotEmpty || statParts.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 5,
                          children: [
                            if (memberAvatars.isNotEmpty)
                              AppAvatarStack(
                                urls: memberAvatars,
                                size: 22,
                                maxVisible: 4,
                              ),
                            if (statParts.isNotEmpty)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: palette.isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : palette.surfaceMuted,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: palette.isDark
                                        ? Colors.white.withValues(alpha: 0.12)
                                        : palette.border,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    statParts.join(' · '),
                                    style: GroupsStyle.text(
                                      context,
                                      11.5,
                                      palette.textSecondary,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (message case final preview?) ...[
                        const SizedBox(height: 8),
                        _GroupMessageLine(
                          message: preview,
                          unread: activity.chat > 0,
                        ),
                      ],
                      if (onActivity case final open?)
                        GroupActivityIndicators(counts: activity, onTap: open),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  context.chevronForward,
                  size: 20,
                  color: palette.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupMessageLine extends StatelessWidget {
  const _GroupMessageLine({required this.message, required this.unread});

  final GroupCardMessage message;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final accent = unread ? palette.brandStrong : palette.textSecondary;
    final timeLabel = message.time == null
        ? ''
        : l10n.formatRelative(message.time, fallback: '');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: unread
            ? palette.brandSoft.withValues(alpha: palette.isDark ? 0.45 : 0.75)
            : (palette.isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : palette.surfaceMuted),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: unread
              ? palette.brandSoftBorder
              : (palette.isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : palette.border),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.chat_bubble_rounded, size: 13, color: accent),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (message.sender.isNotEmpty)
                    TextSpan(
                      text: '\u2068${l10n.digits(message.sender)}\u2069: ',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  TextSpan(text: '\u2068${l10n.digits(message.body)}\u2069'),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GroupsStyle.text(
                context,
                12,
                unread ? palette.textPrimary : palette.textSecondary,
                weight: unread ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          if (timeLabel.isNotEmpty) ...[
            const SizedBox(width: 6),
            Flexible(
              flex: 0,
              child: Text(
                timeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GroupsStyle.text(
                  context,
                  10.5,
                  palette.textMuted,
                  weight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
