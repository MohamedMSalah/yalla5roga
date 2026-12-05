import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/participant_avatar_stack.dart';
import 'package:yalla_5roga/core/widgets/planning_cover.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_vote_widget.dart';

import 'group_details_surface.dart';

class GroupDetailsOutingCard extends StatelessWidget {
  const GroupDetailsOutingCard({
    super.key,
    required this.outing,
    this.voting = false,
  });
  final Outing outing;
  final bool voting;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<OutingsProvider>();
    final l10n = context.l10n;
    final palette = context.palette;
    final voted = store.votedCountFor(outing.id);
    final eligible = store.eligibleVoterCountFor(outing.id);
    final progress = eligible > 0 ? (voted / eligible).clamp(0.0, 1.0) : null;
    final endsAt = store.voteEndsAt(outing.id) ?? outing.voteEndsAt;
    final going = store.goingCountFor(outing.id);
    final members = store
        .membersForOuting(outing)
        .where(
          (member) =>
              store.attendanceFor(outing.id, member.id) ==
              AttendanceStatus.going,
        )
        .take(3)
        .toList();
    final attendance = store.cuserAttendance(
      outing.id,
      context.watch<AuthProvider>().user?.id,
    );
    final placeId = outing.location?.placeId;
    final discovered = context.select(
      (DiscoverProvider p) =>
          placeId == null ? null : p.findById(placeId)?.coverImageUrl,
    );
    final image =
        [store.winningOptionFor(outing.id)?.imageUrl, discovered, outing.image]
            .whereType<String>()
            .firstWhere((url) => url.trim().isNotEmpty, orElse: () => '');
    return GroupDetailsSurface(
      onTap: () => Get.to(
        () => EventPage(
          event: outing,
          initialSection: voting ? OutingDetailsSection.placeVoting : null,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            PlanningCover(
              url: image,
              art: outing.occasion.coverArt,
              width: (constraints.maxWidth * .25).clamp(52.0, 84.0),
              height: 88,
              radius: 14,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    outing.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  if (voting) ...[
                    Text(
                      l10n.votedCount(voted, eligible),
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    if (endsAt != null)
                      VoteCountdownText(
                        endsAt: endsAt,
                        isClosed: store.isVoteFinalized(outing.id),
                      ),
                    if (progress != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 5,
                              borderRadius: BorderRadius.circular(8),
                              color: palette.brandStrong,
                              backgroundColor: palette.brandSoft,
                              semanticsLabel: l10n.votedCount(voted, eligible),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${l10n.n((progress * 100).round())}%',
                            style: context.texts.labelSmall?.copyWith(
                              color: palette.brandStrong,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ] else ...[
                    Text(
                      outing.location?.name.trim().isNotEmpty == true
                          ? outing.location!.name
                          : l10n.groupLocationPending,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      outing.localizedWhen(l10n),
                      style: context.texts.labelSmall?.copyWith(
                        color: palette.brandStrong,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (going > 0)
                          ParticipantAvatarStack(
                            urls: members.map((m) => m.avatar).toList(),
                            extra: (going - members.length).clamp(0, going),
                            ring: palette.border,
                            counterFill: palette.brandSoft,
                            counterText: palette.brandStrong,
                          ),
                        if (attendance != AttendanceStatus.unset)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.brandSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              switch (attendance) {
                                AttendanceStatus.going => l10n.votedGoing,
                                AttendanceStatus.notGoing => l10n.notIn,
                                _ => l10n.maybe,
                              },
                              style: context.texts.labelSmall?.copyWith(
                                color: palette.brandStrong,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(context.chevronForward, size: 18, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}
