import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_preferences.dart';
import 'meetup_preference_chips.dart';

class MeetupRecommendationModeCard extends StatelessWidget {
  const MeetupRecommendationModeCard({
    super.key,
    required this.mode,
    required this.selected,
    this.onTap,
  });
  final MeetupOptimization mode;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? palette.brandSoft : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(17),
          side: BorderSide(
            color: selected ? palette.brandStrong : palette.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 86),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        switch (mode) {
                          MeetupOptimization.balanced => Icons.balance_rounded,
                          MeetupOptimization.shortestDistance =>
                            Icons.near_me_outlined,
                          MeetupOptimization.shortestTotalTime =>
                            Icons.timer_outlined,
                          MeetupOptimization.maximumFairness =>
                            Icons.groups_outlined,
                        },
                        color: selected
                            ? palette.brandStrong
                            : palette.textMuted,
                        size: 24,
                      ),
                      if (selected) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: palette.brandStrong,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    optimizationLabel(context.l10n, mode),
                    textAlign: TextAlign.center,
                    style: context.texts.labelMedium?.copyWith(
                      color: selected
                          ? palette.brandStrong
                          : palette.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
