import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_session.dart';
import '../providers/meetup_reachability_overlay.dart';
import '../providers/meetup_search_provider.dart';
import 'smart_meetup_continue_button.dart';
import 'smart_meetup_search_stage_panel.dart';

class SmartMeetupSearchControls extends StatelessWidget {
  const SmartMeetupSearchControls({
    super.key,
    required this.onVoting,
    required this.selectionLimit,
    this.showContinue = true,
  });

  final VoidCallback onVoting;
  final int selectionLimit;
  final bool showContinue;

  @override
  Widget build(BuildContext context) {
    final search = context.watch<MeetupSearchProvider>();
    final l10n = context.l10n;
    final busy =
        search.busy ||
        search.running ||
        (search.authorized &&
            !search.inputsVerified &&
            search.failure == null &&
            !search.offline);
    final status = search.search?.status;
    final code = search.search?.failureCode;
    final excluded = search.currentResults?.excludedParticipantCount ?? 0;
    final failure = search.failure;
    final sessionStatus = search.session?.status;
    final matchingBatchCounts = <String?, int>{};
    for (final row in search.recommendations.value) {
      matchingBatchCounts.update(
        row.discoveryBatchId,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final canVote =
        search.canUsePlaces &&
        selectionLimit >= 2 &&
        matchingBatchCounts.values.any((count) => count >= 2);
    final retry =
        failure != null ||
        status == MeetupSearchStatus.temporaryRoutingFailure ||
        status == MeetupSearchStatus.failed;
    final message = switch ((
      sessionStatus,
      failure,
      search.offline,
      busy,
      status,
    )) {
      (MeetupSessionStatus.expired, _, _, _, _) => l10n.meetupExpired,
      (MeetupSessionStatus.cancelled, _, _, _, _) => l10n.meetupCancelled,
      (_, _, true, _, _) => l10n.meetupSearchOffline,
      (_, final error?, _, _, _) => FailureMessageMapper.localize(error, l10n),
      (_, _, _, _, MeetupSearchStatus.running)
          when !search.busy && search.stage != null =>
        switch (search.stage!) {
          MeetupDiscoveryStage.started =>
            (search.search?.batchSequence ?? 1) > 1
                ? l10n.meetupSearchingMore
                : l10n.meetupSearchingFirst,
          MeetupDiscoveryStage.validatingParticipants =>
            l10n.meetupValidatingParticipants,
          MeetupDiscoveryStage.calculatingReachability =>
            l10n.meetupCalculatingReachability,
          MeetupDiscoveryStage.calculatingSharedRegion =>
            l10n.meetupFindingSharedRegion,
          MeetupDiscoveryStage.expandingReachability =>
            l10n.meetupExpandingReachability,
          MeetupDiscoveryStage.geometryReady ||
          MeetupDiscoveryStage.candidatesSelected =>
            l10n.meetupCheckingCandidates,
          MeetupDiscoveryStage.routingStarted ||
          MeetupDiscoveryStage.routingProgress => l10n.meetupCheckingTravel,
          MeetupDiscoveryStage.ranking => l10n.meetupRankingPlaces,
        },
      (_, _, _, true, _) =>
        (search.search?.resultCount ?? 0) > 0 ||
                (search.search?.batchSequence ?? 1) > 1
            ? l10n.meetupSearchingMore
            : l10n.meetupSearchingFirst,
      (_, _, _, _, _) when search.staleSearch => l10n.meetupStaleResults,
      (_, _, _, _, _) when code == 'ROUTING_INPUTS_REQUIRED' =>
        l10n.meetupSearchRoutingInputsRequired,
      (_, _, _, _, _) when code == 'UNSUPPORTED_TRANSPORTATION' =>
        l10n.meetupUnsupportedRoutingMode,
      (_, _, _, _, _) when code == 'PARTICIPANT_LIMIT' =>
        l10n.meetupSearchTooManyParticipants,
      (_, _, _, _, _) when code == 'DEADLINE_EXCEEDED' =>
        l10n.meetupSearchDeadline,
      (_, _, _, _, _) when code == 'SHARED_AREA_EMPTY' =>
        l10n.meetupNoSharedRegion,
      (_, _, _, _, _)
          when code == 'COVERAGE_UNAVAILABLE' ||
              code == 'DESTINATIONS_UNREACHABLE' =>
        l10n.meetupSearchRoutingCoverageUnavailable,
      (_, _, _, _, _)
          when code == 'ROUTING_UNAVAILABLE' ||
              code == 'INVALID_REACHABLE_GEOMETRY' ||
              code == 'REACHABLE_GEOMETRY_LIMIT' =>
        l10n.meetupSearchRoutingFailed,
      (_, _, _, _, _) when search.atLimit => l10n.meetupSearchLimit(
        search.search!.maxResults,
      ),
      (_, _, _, _, MeetupSearchStatus.exhausted) => l10n.meetupSearchExhausted,
      (_, _, _, _, _)
          when code == 'CATALOG_EMPTY' || code == 'CANDIDATE_LIMIT' =>
        l10n.meetupNoMatchingVenues,
      (_, _, _, _, _) when code == 'MATRIX_PARTIAL' =>
        l10n.meetupSearchMatrixIncomplete,
      (_, _, _, _, MeetupSearchStatus.temporaryRoutingFailure) =>
        l10n.meetupSearchRoutingFailed,
      (_, _, _, _, MeetupSearchStatus.failed) => l10n.meetupCalculationFailed,
      (_, _, _, _, MeetupSearchStatus.cancelled) => l10n.meetupSearchCancelled,
      (
        _,
        _,
        _,
        _,
        MeetupSearchStatus.superseded || MeetupSearchStatus.expired,
      ) =>
        l10n.meetupStaleResults,
      _ when !search.canUsePlaces => l10n.meetupSearchingFirst,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (busy) ...[
          const SmartMeetupSearchStagePanel(),
          const SizedBox(height: 10),
        ],
        if (message != null)
          Row(
            children: [
              if (busy && !AppMotion.reduce(context))
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(message, style: context.texts.bodySmall),
                ),
              ),
            ],
          ),
        if (excluded > 0)
          Text(
            l10n.meetupExcludedRoutingParticipants(excluded),
            style: context.texts.bodySmall,
          ),
        if (!busy &&
            search.canUsePlaces &&
            search.recommendations.value.isNotEmpty)
          ValueListenableBuilder(
            valueListenable: context.read<MeetupReachabilityOverlay>(),
            builder: (context, frame, _) =>
                frame != null && frame.regions.isEmpty && frame.roads.isEmpty
                ? Text(
                    l10n.meetupReachableContoursUnavailable,
                    style: context.texts.bodySmall,
                  )
                : const SizedBox.shrink(),
          ),
        const SizedBox(height: 8),
        if (search.canCancel)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: search.cancel,
              icon: const Icon(Icons.close_rounded),
              label: Text(l10n.meetupCancelSearch),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ),
        if (retry && search.authorized)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: search.busy || search.offline ? null : search.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.retry),
            ),
          )
        else if (showContinue)
          const SmartMeetupContinueButton(),
        if (canVote)
          TextButton(
            onPressed: onVoting,
            child: Text(l10n.meetupSelectVotingPlaces),
          ),
      ],
    );
  }
}
