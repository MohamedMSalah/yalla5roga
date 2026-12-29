import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

/// Grouped glass card for editing Group Name and Group Photo on Group Info.
class GroupManagementCard extends StatelessWidget {
  const GroupManagementCard({
    super.key,
    required this.groupName,
    this.onEditName,
    this.onEditImage,
  });

  final String groupName;
  final VoidCallback? onEditName;
  final VoidCallback? onEditImage;

  @override
  Widget build(BuildContext context) {
    if (onEditName == null && onEditImage == null) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final p = context.palette;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (onEditName != null)
            _ManagementRow(
              icon: Icons.edit_rounded,
              gradient: AppPalette.actionGradient,
              title: l10n.groupName,
              subtitle: groupName,
              onTap: onEditName!,
            ),
          if (onEditName != null && onEditImage != null)
            Divider(
              height: 1,
              indent: 68,
              color: p.isDark ? Colors.white.withValues(alpha: 0.09) : p.border,
            ),
          if (onEditImage != null)
            _ManagementRow(
              icon: Icons.photo_camera_rounded,
              gradient: AppPalette.tealGlowGradient,
              title: l10n.changeGroupImage,
              onTap: onEditImage!,
            ),
        ],
      ),
    );
  }
}

class _ManagementRow extends StatelessWidget {
  const _ManagementRow({
    required this.icon,
    required this.gradient,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Gradient gradient;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: context.texts.bodyLarge?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    if (subtitle case final sub?
                        when sub.trim().isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.bodySmall?.copyWith(
                          fontSize: 13,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(context.chevronForward, size: 20, color: p.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
