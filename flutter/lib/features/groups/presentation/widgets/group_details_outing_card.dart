import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_details_empty_card.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_surface.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/vote_countdown_text.dart';

class ActiveVoteCard extends StatelessWidget {
  const ActiveVoteCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final (deadline, participation) = context.select(
      (OutingsProvider provider) => (
        provider.voteDeadlineFor(outing),
        provider.voteParticipationFor(outing.id),
      ),
    );
    final l10n = context.l10n;
    final secondaryStyle = context.texts.bodySmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return GroupSurface(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md.w,
        vertical: AppSpacing.compact.w,
      ),
      onTap: () => Get.to(
        () => EventPage(
          event: outing,
          initialSection: OutingDetailsSection.placeVoting,
        ),
      ),
      child: Row(
        spacing: AppSpacing.md.w,
        children: [
          const GroupVoteIcon(icon: Icons.how_to_vote_outlined),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                Text(
                  outing.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium,
                ),
                Text(outing.statusLabel(l10n), style: secondaryStyle),
                if (participation case final counts?)
                  Text(
                    l10n.votedCount(counts.voted, counts.eligible),
                    style: secondaryStyle,
                  ),
                if (deadline != null)
                  VoteCountdownText(
                    endsAt: deadline,
                    clock: context.read<OutingsProvider>().currentTime,
                    compact: true,
                    style: context.texts.labelSmall?.copyWith(
                      color: context.palette.brandStrong,
                    ),
                  ),
              ],
            ),
          ),
          Icon(context.chevronForward, color: context.palette.brandStrong),
        ],
      ),
    );
  }
}
