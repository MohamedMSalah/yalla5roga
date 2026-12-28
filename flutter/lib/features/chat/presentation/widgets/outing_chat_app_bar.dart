import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

/// Outing chat top bar displaying the actual outing name, participant avatars
/// with live connection indicator, recording/typing status, and details action.
class OutingChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const OutingChatAppBar({
    super.key,
    required this.outingTitle,
    required this.members,
    required this.isConnected,
    this.statusText,
    this.statusIsRecording = false,
    this.groupName,
    this.onBack,
    this.onInfoTap,
  });

  final String outingTitle;
  final List<GroupMember> members;
  final bool isConnected;
  final String? statusText;
  final bool statusIsRecording;
  final String? groupName;
  final VoidCallback? onBack;
  final VoidCallback? onInfoTap;

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final previewMembers = members.take(2).toList();
    final fallbackSubtitle = [
      if (groupName != null && groupName!.trim().isNotEmpty) groupName!.trim(),
      if (members.isNotEmpty) l10n.chatParticipantsSubtitle(members.length),
    ].join(' · ');
    final activeSubtitle = statusText ?? fallbackSubtitle;
    final subtitleColor = statusIsRecording
        ? palette.danger
        : statusText != null
        ? palette.brandStrong
        : palette.textSecondary;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: palette.isDark ? 0.92 : 0.98),
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 68,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Row(
              children: [
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(AppSizes.touchTarget),
                    backgroundColor: palette.surfaceMuted,
                    foregroundColor: palette.textPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: palette.border),
                    ),
                  ),
                  onPressed: onBack ?? Get.back,
                  icon: Icon(context.chevronBack, size: 22),
                ),
                const SizedBox(width: AppSpacing.sm),
                _HeaderAvatarCluster(
                  members: previewMembers,
                  isConnected: isConnected,
                ),
                const SizedBox(width: AppSpacing.compact),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          outingTitle,
                          key: const ValueKey('outing_chat_header_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.titleMedium?.copyWith(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            height: 1.15,
                          ),
                        ),
                      ),
                      if (activeSubtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Semantics(
                          liveRegion: statusText != null,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (statusIsRecording) ...[
                                const Icon(
                                  Icons.mic_rounded,
                                  size: 13,
                                  color: AppColors.sunsetCoral,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  activeSubtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.texts.bodySmall?.copyWith(
                                    color: subtitleColor,
                                    fontWeight: statusText != null
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onInfoTap != null)
                  IconButton(
                    key: const ValueKey('outing_chat_info_button'),
                    tooltip: l10n.outingDetailsTooltip,
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(AppSizes.touchTarget),
                      foregroundColor: palette.textSecondary,
                    ),
                    onPressed: onInfoTap,
                    icon: const Icon(Icons.info_outline_rounded, size: 23),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderAvatarCluster extends StatelessWidget {
  const _HeaderAvatarCluster({
    required this.members,
    required this.isConnected,
  });

  final List<GroupMember> members;
  final bool isConnected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasTwo = members.length >= 2;
    return SizedBox(
      width: hasTwo ? 54 : 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (members.isEmpty)
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.brandSoft,
                border: Border.all(color: palette.brandSoftBorder),
              ),
              child: Icon(
                Icons.groups_rounded,
                size: 20,
                color: palette.brandStrong,
              ),
            )
          else ...[
            PositionedDirectional(
              start: 0,
              top: 2,
              child: Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.surface,
                ),
                child: UserAvatar(
                  url: members[0].avatar,
                  size: 34,
                  enabled: false,
                ),
              ),
            ),
            if (hasTwo)
              PositionedDirectional(
                start: 16,
                top: 2,
                child: Container(
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.surface,
                  ),
                  child: UserAvatar(
                    url: members[1].avatar,
                    size: 34,
                    enabled: false,
                  ),
                ),
              ),
          ],
          PositionedDirectional(
            end: hasTwo ? 0 : 2,
            bottom: 0,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isConnected ? AppColors.emeraldMint : palette.textMuted,
                border: Border.all(color: palette.surface, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
