import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_session.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_reachability_overlay.dart';
import '../providers/meetup_search_provider.dart';

class SmartMeetupMapHeader extends StatelessWidget {
  const SmartMeetupMapHeader({
    super.key,
    required this.groupId,
    required this.onFilters,
    required this.onList,
  });

  final String? groupId;
  final VoidCallback onFilters, onList;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final search = context.watch<MeetupSearchProvider>();
    final options = context.watch<MeetupPreferencesProvider>();
    final session = search.session;
    final current = search.staleSearch ? null : search.search;
    final geography = options.options?.selectedGeography(
      current?.preferences ?? session?.preferences ?? const MeetupPreferences(),
      current?.areaIds ?? const {},
    );
    final count = current?.resultCount ?? 0;
    final limit = current?.maxResults ?? MeetupDiscovery.resultLimit;
    return Material(
      color: context.palette.surface,
      child: Column(
        children: [
          Row(
            children: [
              const BackButton(),
              Expanded(
                child: Text(l10n.smartMeetup, style: context.texts.titleLarge),
              ),
              TextButton.icon(
                onPressed: search.recommendations.value.isNotEmpty
                    ? onList
                    : null,
                icon: const Icon(Icons.place_outlined, size: AppSizes.icon),
                label: Semantics(
                  label: l10n.meetupDiscoveredPlaces(count, limit),
                  excludeSemantics: true,
                  child: Text(
                    l10n.meetupDiscoveredCount(count, limit),
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
              IconButton(
                onPressed: search.authorized ? onFilters : null,
                tooltip: l10n.mapFilters,
                icon: const Icon(Icons.tune_rounded),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
          ),
          if (session?.status == MeetupSessionStatus.active)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  _Participants(session: session!, groupId: groupId),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: AppSpacing.xs,
                        children: [
                          for (final location
                              in geography ?? const <MeetupCityOption>[])
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                location.label(l10n.locale.languageCode),
                              ),
                            ),
                        ],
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

class _Participants extends StatelessWidget {
  const _Participants({required this.session, required this.groupId});
  final MeetupSession session;
  final String? groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = context.watch<AuthProvider>().user;
    final members = groupId == null
        ? null
        : context.watch<GroupsProvider>().findById(groupId!)?.members;
    final people = [
      if (groupId != null)
        for (final person
            in session.readiness?.participants ??
                const <MeetupParticipantReadiness>[])
          (
            name: person.isSelf ? l10n.meetupYourTravel : person.name,
            avatar: person.isSelf
                ? account?.imageUrl
                : members
                      ?.where(
                        (member) =>
                            !member.isPending &&
                            (person.requestTargetUserId == null
                                ? member.name == person.name
                                : member.id == person.requestTargetUserId),
                      )
                      .singleOrNull
                      ?.avatar,
          )
      else ...[
        if (account != null) (name: account.name, avatar: account.imageUrl),
        for (final guest in session.standaloneParticipants)
          if (!guest.isOwner)
            (
              name: guest.displayName ?? l10n.meetupGuest,
              avatar: null as String?,
            ),
      ],
    ];
    if (people.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        for (final person in people.take(2))
          Tooltip(
            message: person.name,
            child: Semantics(
              label: person.name,
              image: true,
              child: person.avatar?.isNotEmpty == true
                  ? UserAvatar(url: person.avatar!, size: 26)
                  : CircleAvatar(
                      radius: 13,
                      foregroundColor: context.colors.onSecondaryContainer,
                      backgroundColor: context.colors.secondaryContainer,
                      child: const Icon(Icons.person_outline, size: 16),
                    ),
            ),
          ),
        if (people.length > 2)
          Text(
            '+${l10n.n(people.length - 2)}',
            style: context.texts.labelMedium,
          ),
      ],
    );
  }
}

class SmartMeetupSearchControls extends StatelessWidget {
  const SmartMeetupSearchControls({
    super.key,
    required this.onVoting,
    required this.selectionLimit,
  });

  final VoidCallback onVoting;
  final int selectionLimit;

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
        Wrap(
          spacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (search.canCancel)
              TextButton(
                onPressed: search.cancel,
                child: Text(l10n.meetupCancelSearch),
              ),
            if (retry && search.authorized)
              TextButton.icon(
                onPressed: search.busy || search.offline ? null : search.retry,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.retry),
              )
            else if (search.canContinue)
              FilledButton.tonalIcon(
                onPressed: search.more,
                icon: const Icon(Icons.search),
                label: Text(
                  status == null || status.ended || search.staleSearch
                      ? l10n.meetupStartSearch
                      : l10n.meetupSearchMore,
                ),
              ),
            if (canVote)
              TextButton(
                onPressed: onVoting,
                child: Text(l10n.meetupSelectVotingPlaces),
              ),
          ],
        ),
      ],
    );
  }
}
