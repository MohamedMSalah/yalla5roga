import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../providers/meetup_search_provider.dart';
import 'meetup_surface.dart';

class SmartMeetupSearchStagePanel extends StatelessWidget {
  const SmartMeetupSearchStagePanel({super.key});
  @override
  Widget build(BuildContext context) {
    final search = context.watch<MeetupSearchProvider>();
    final l10n = context.l10n;
    // Only a received processing stage advances this display.
    final active = switch (search.stage) {
      MeetupDiscoveryStage.routingStarted ||
      MeetupDiscoveryStage.routingProgress => 2,
      MeetupDiscoveryStage.ranking => 3,
      MeetupDiscoveryStage.calculatingReachability ||
      MeetupDiscoveryStage.calculatingSharedRegion ||
      MeetupDiscoveryStage.expandingReachability ||
      MeetupDiscoveryStage.geometryReady ||
      MeetupDiscoveryStage.candidatesSelected => 1,
      _ => 0,
    };
    final labels = [
      l10n.meetupValidatingParticipants,
      l10n.meetupCheckingCandidates,
      l10n.meetupCheckingTravel,
      l10n.meetupRankingPlaces,
      l10n.meetupPreparingResults,
    ];
    return MeetupSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.meetupFindingTitle,
            style: context.texts.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          for (final (index, label) in labels.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: index == active && !AppMotion.reduce(context)
                        ? CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.palette.brandStrong,
                          )
                        : Icon(
                            index < active
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined,
                            size: 18,
                            color: index <= active
                                ? context.palette.brandStrong
                                : context.palette.textMuted.withValues(
                                    alpha: .5,
                                  ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: context.texts.bodySmall?.copyWith(
                        color: index <= active
                            ? context.palette.textPrimary
                            : context.palette.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
