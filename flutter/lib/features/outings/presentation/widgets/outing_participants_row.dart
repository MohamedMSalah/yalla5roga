import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/participant_avatar_stack.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

class OutingParticipantsRow extends StatelessWidget {
  const OutingParticipantsRow({
    super.key,
    required this.outing,
    required this.participantCount,
    required this.onTap,
  });

  final Outing outing;
  final int? participantCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);
    final palette = style.palette;
    final summary = context.select(
      (OutingsProvider store) => (
        going: store.goingCountFor(outing.id),
        avatars: store
            .membersForOuting(outing)
            .map((member) => member.avatar.trim())
            .where((url) => url.isNotEmpty)
            .take(3)
            .toList(growable: false),
      ),
    );

    final subtitle = [
      if (participantCount != null)
        l10n.outingParticipantsCount(participantCount!),
      if (summary.going > 0) l10n.outingGoingSummary(summary.going),
    ].join(' · ');

    return Semantics(
      button: true,
      child: OutingInfoPanel(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: OutingInfoStyle.buttonMinHeight,
          ),
          child: Row(
            children: [
              if (summary.avatars.isNotEmpty)
                ParticipantAvatarStack(
                  urls: summary.avatars,
                  extra: 0,
                  size: 32,
                  ring: style.surface,
                  counterFill: palette.brandSoft,
                  counterText: palette.brandStrong,
                )
              else
                const OutingIconBox(icon: Icons.groups_rounded, size: 22),
              const SizedBox(width: OutingInfoStyle.itemSpacing),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      l10n.outingParticipants,
                      style: style.type(15, weight: FontWeight.w700),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: style.type(13, color: style.secondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: OutingInfoStyle.compactSpacing),
              Icon(Icons.chevron_right_rounded, size: 20, color: style.muted),
            ],
          ),
        ),
      ),
    );
  }
}
