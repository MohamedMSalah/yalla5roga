import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_arrivals_section.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_attendance_widget.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_going_sheet.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_skeleton.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_section.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_management_actions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_manual_invites.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_overview.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_participants_row.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_vote_widget.dart';

/// Modular body composition for Outing Details (`EventPage`).
class OutingDetailsContent extends StatelessWidget {
  const OutingDetailsContent({
    super.key,
    required this.outingId,
    required this.live,
    required this.loading,
    required this.available,
    required this.tied,
    required this.eligible,
    required this.invited,
    required this.owner,
    required this.participant,
    required this.canOpenGroup,
    required this.loadingDetails,
    required this.showVotingDeadline,
    required this.showVotingSection,
    required this.participantCount,
    required this.location,
    required this.userId,
    required this.createdVotingDeadline,
    required this.manualWhatsAppUrls,
    required this.initialSectionIsVoting,
    required this.initialSectionIsAttendance,
    required this.detailsActivityKey,
    required this.votingActivityKey,
    required this.initialSectionKey,
    required this.coverKey,
    this.coverHeroTag,
    required this.onRefresh,
    required this.onDirections,
    required this.onOpenManualInvite,
  });

  final String outingId;
  final Outing? live;
  final bool loading;
  final bool available;
  final bool tied;
  final bool eligible;
  final bool invited;
  final bool owner;
  final bool participant;
  final bool canOpenGroup;
  final bool loadingDetails;
  final bool showVotingDeadline;
  final bool showVotingSection;
  final int? participantCount;
  final PlaceLocation? location;
  final String? userId;
  final DateTime? createdVotingDeadline;
  final List<String> manualWhatsAppUrls;
  final bool initialSectionIsVoting;
  final bool initialSectionIsAttendance;
  final GlobalKey detailsActivityKey;
  final GlobalKey votingActivityKey;
  final GlobalKey initialSectionKey;
  final GlobalKey coverKey;
  final String? coverHeroTag;
  final VoidCallback onRefresh;
  final VoidCallback onDirections;
  final Future<void> Function(String url) onOpenManualInvite;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);

    if (live == null) {
      if (loading) return const OutingInfoSkeleton();
      return Column(
        children: [
          AppEmptyState(
            icon: Icons.event_busy_outlined,
            message: l10n.dataLoadFailed,
          ),
          if (available)
            TextButton(onPressed: onRefresh, child: Text(l10n.tryAgain)),
        ],
      );
    }

    final outing = live!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutingOverview(
          key: detailsActivityKey,
          outing: outing,
          tied: tied,
          participantCount: eligible ? participantCount : null,
          canOpenGroup: canOpenGroup,
        ),
        if (showVotingDeadline && createdVotingDeadline != null) ...[
          const SizedBox(height: OutingInfoStyle.sectionSpacing),
          Text(
            l10n.votingDeadlineSummary(createdVotingDeadline!),
            style: style.type(13, color: style.secondary),
          ),
        ],
        if (initialSectionIsVoting && showVotingSection)
          SizedBox.shrink(key: initialSectionKey),
        if (showVotingSection) ...[
          const SizedBox(height: OutingInfoStyle.sectionSpacing),
          OutingVoteWidget(
            key: votingActivityKey,
            outing: outing,
            canParticipate: participant,
          ),
        ] else
          KeyedSubtree(
            key: votingActivityKey,
            child: OutingVoteWidget(
              outing: outing,
              canParticipate: participant,
            ),
          ),
        const SizedBox(height: OutingInfoStyle.sectionSpacing),
        OutingLocationSection(
          key: initialSectionIsVoting && !showVotingSection
              ? initialSectionKey
              : null,
          location: location,
          imageUrl: location == null
              ? ''
              : context.read<OutingsProvider>().coverImageFor(outing),
          vibe: outing.primaryVibe,
          thumbnailKey: coverKey,
          heroTag: coverHeroTag,
          onDirections:
              location != null &&
                  (location!.hasCoordinates || location!.label.isNotEmpty)
              ? onDirections
              : null,
        ),
        const SizedBox(height: OutingInfoStyle.sectionSpacing),
        OutingAttendanceWidget(
          key: initialSectionIsAttendance ? initialSectionKey : null,
          outing: outing,
          userId: userId!,
          onRetry: !loadingDetails && !eligible && !invited ? onRefresh : null,
        ),
        if (participant && eligible) ...[
          const SizedBox(height: OutingInfoStyle.sectionSpacing),
          OutingParticipantsRow(
            outing: outing,
            participantCount: participantCount,
            onTap: () => OutingGoingSheet.show(outing, viewerId: userId!),
          ),
        ],
        if (participant) ...[
          const SizedBox(height: OutingInfoStyle.sectionSpacing),
          OutingArrivalsSection(
            key: ValueKey((outingId, userId)),
            outing: outing,
            userId: userId!,
          ),
        ],
        if (manualWhatsAppUrls.isNotEmpty && owner) ...[
          const SizedBox(height: OutingInfoStyle.sectionSpacing),
          OutingManualInvites(
            urls: manualWhatsAppUrls,
            onOpen: onOpenManualInvite,
          ),
        ],
        if (owner || invited)
          OutingManagementActions(outing: outing, userId: userId!),
      ],
    );
  }
}
