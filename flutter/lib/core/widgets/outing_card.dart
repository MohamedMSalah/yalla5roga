import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_avatar_stack.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/outing_date_badge.dart';

/// Shared layout. Feature callers own navigation, lifecycle and any extra actions.
class OutingCard extends StatelessWidget {
  const OutingCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.date,
    required this.time,
    required this.badge,
    required this.onTap,
    this.subtitleIcon = Icons.groups_outlined,
    this.memberAvatars = const [],
    this.footer,
    this.action,
  });
  final String title, subtitle, time;
  final DateTime? date;
  final Widget badge;
  final Widget? footer, action;
  final IconData subtitleIcon;
  final List<String> memberAvatars;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.texts;
    final border = p.isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Color.alphaBlend(p.brand.withValues(alpha: .10), p.border);
    return AppCard(
      color: p.isDark ? null : p.surface,
      showBorder: true,
      borderColor: border,
      radius: 22,
      padding: const EdgeInsets.all(AppSpacing.compact),
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, box) {
          final large =
              box.maxWidth < 260 ||
              MediaQuery.textScalerOf(context).scale(16) > 22;
          final dateTile = OutingDateBadge(date: date);
          final name = Text(
            title.trim().isEmpty
                ? context.l10n.outingCardUntitled
                : title.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.titleMedium?.copyWith(
              fontSize: 19,
              height: 1.28,
              fontWeight: FontWeight.w700,
              color: p.textPrimary,
            ),
          );
          final arrow = Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: p.textSecondary,
          );
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 4),
                  arrow,
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Icon(subtitleIcon, size: 17, color: p.textSecondary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyMedium?.copyWith(
                        fontSize: 15,
                        height: 1.3,
                        color: p.textSecondary,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
              Divider(height: 17, thickness: 1, color: border),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: p.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          time,
                          style: t.bodyMedium?.copyWith(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                  badge,
                ],
              ),
            ],
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (large) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: dateTile,
                ),
                const SizedBox(height: 10),
                details,
              ] else
                Row(
                  children: [
                    dateTile,
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: details),
                  ],
                ),
              if (memberAvatars.isNotEmpty ||
                  footer != null ||
                  action != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    if (memberAvatars.isNotEmpty) ...[
                      AppAvatarStack(
                        urls: memberAvatars,
                        size: 22,
                        maxVisible: 3,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(child: footer ?? const SizedBox.shrink()),
                    ?action,
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
