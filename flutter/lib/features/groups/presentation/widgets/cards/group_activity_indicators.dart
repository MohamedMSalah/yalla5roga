import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';

class GroupActivityIndicators extends StatelessWidget {
  const GroupActivityIndicators({
    super.key,
    required this.counts,
    required this.onTap,
  });

  final GroupActivityCounts counts;
  final ValueChanged<GroupActivityKind> onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final items = [
      if (counts.chat > 0)
        (
          GroupActivityKind.chat,
          Icons.chat_bubble_outline_rounded,
          counts.chat,
          l10n.groupUnreadMessages(counts.chat),
          colors.primary,
          colors.onPrimary,
        ),
      if (counts.outings > 0)
        (
          GroupActivityKind.outing,
          Icons.calendar_month_outlined,
          counts.outings,
          l10n.groupUnseenOutings(counts.outings),
          colors.tertiary,
          colors.onTertiary,
        ),
      if (counts.voting > 0)
        (
          GroupActivityKind.voting,
          Icons.poll_outlined,
          counts.voting,
          l10n.groupUnseenVoting(counts.voting),
          colors.secondary,
          colors.onSecondary,
        ),
    ];

    return AnimatedSize(
      alignment: AlignmentDirectional.topStart,
      duration: AppMotion.of(context, AppMotion.press),
      curve: AppMotion.settle,
      child: items.isEmpty
          ? const SizedBox.shrink()
          : Wrap(
              children: [
                for (final (kind, icon, count, label, tint, onTint) in items)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(kind),
                    tween: Tween(
                      begin: AppMotion.reduce(context) ? 1 : 0,
                      end: 1,
                    ),
                    duration: AppMotion.of(context, AppMotion.press),
                    builder: (_, opacity, child) =>
                        Opacity(opacity: opacity, child: child),
                    child: IconButton(
                      tooltip: label,
                      onPressed: () => onTap(kind),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: EdgeInsets.zero,
                      icon: SizedBox.square(
                        dimension: 48,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Icon(icon, size: 22, color: tint),
                            PositionedDirectional(
                              top: 3,
                              end: 0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tint,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  child: Text(
                                    l10n.digits(count > 99 ? '99+' : '$count'),
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      color: onTint,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
