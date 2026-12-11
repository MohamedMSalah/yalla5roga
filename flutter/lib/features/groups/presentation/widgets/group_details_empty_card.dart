import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_surface.dart';

class EmptyVotesCard extends StatelessWidget {
  const EmptyVotesCard({super.key, this.onCreate});

  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) => GroupOutingsEmptyCard(
    icon: Icons.event_available_outlined,
    title: context.l10n.groupNoActiveVotes,
    subtitle: onCreate == null ? null : context.l10n.groupStartVote,
    onTap: onCreate,
  );
}

class GroupOutingsEmptyCard extends StatelessWidget {
  const GroupOutingsEmptyCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GroupSurface(
    padding: EdgeInsets.symmetric(
      horizontal: AppSpacing.md.w,
      vertical: AppSpacing.compact.w,
    ),
    onTap: onTap,
    child: Row(
      spacing: AppSpacing.md.w,
      children: [
        GroupVoteIcon(icon: icon),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              Text(title, style: context.texts.titleMedium),
              if (subtitle case final label?)
                Text(
                  label,
                  style: context.texts.bodySmall?.copyWith(
                    color: context.palette.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        if (onTap != null)
          Icon(context.chevronForward, color: context.palette.brandStrong),
      ],
    ),
  );
}

class GroupVoteIcon extends StatelessWidget {
  const GroupVoteIcon({super.key, required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: AppSizes.button.w,
    height: AppSizes.button.w,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: AppPalette.selectedGradient,
    ),
    child: Icon(icon, color: AppPalette.gradientText, size: 28.w),
  );
}
