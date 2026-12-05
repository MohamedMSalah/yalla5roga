import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'group_details_surface.dart';

class GroupDetailsEmptyCard extends StatelessWidget {
  const GroupDetailsEmptyCard({super.key, this.voting = false, this.onCreate});
  final bool voting;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) => GroupDetailsSurface(
    onTap: onCreate,
    child: Row(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            gradient: AppPalette.actionGradient,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Icon(
            voting ? Icons.how_to_vote_rounded : Icons.event_available_rounded,
            color: Colors.white,
            size: 29,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                voting
                    ? context.l10n.groupNoActiveVotes
                    : context.l10n.noGroupOutings,
                style: context.texts.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                voting
                    ? context.l10n.groupStartVote
                    : context.l10n.createOuting,
                style: context.texts.bodySmall?.copyWith(
                  color: context.palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
