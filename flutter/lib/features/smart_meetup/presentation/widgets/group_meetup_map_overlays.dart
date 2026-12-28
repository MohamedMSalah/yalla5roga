import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_results.dart';
import '../../domain/entities/meetup_session.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_search_provider.dart';
import 'group_meetup_preferences.dart';
import 'meetup_preference_chips.dart';
import 'smart_meetup_map_place_card.dart';

class SmartMeetAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SmartMeetAppBar({super.key, required this.onParticipants});

  final VoidCallback onParticipants;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
    centerTitle: true,
    title: Text(context.l10n.smartMeetTitle),
    actions: [
      IconButton(
        onPressed: onParticipants,
        tooltip: context.l10n.meetupParticipantsTitle,
        icon: const Icon(Icons.people_outline_rounded),
      ),
      const SizedBox(width: AppSpacing.xs),
    ],
  );
}

enum _MapState {
  preparing,
  ready,
  searching,
  results,
  empty,
  error,
  offline,
  cancelled,
}

class GroupMeetupMapOverlays extends StatelessWidget {
  const GroupMeetupMapOverlays({
    super.key,
    required this.preferences,
    required this.editing,
    required this.preparationFailed,
    required this.offline,
    required this.onPrepare,
    required this.onEditFilters,
    required this.onFilter,
    required this.onStart,
    required this.onParticipants,
    required this.onLocations,
    required this.onVoting,
    required this.onOuting,
    required this.onDetails,
    required this.selectionLimit,
    required this.selecting,
  });

  final MeetupPreferences preferences;
  final bool editing, preparationFailed, offline, selecting;
  final int selectionLimit;
  final VoidCallback onPrepare, onEditFilters, onStart, onParticipants;
  final VoidCallback onLocations, onVoting;
  final ValueChanged<GroupMeetupFilter> onFilter;
  final ValueChanged<MeetupPlaceSelection> onOuting, onDetails;

  @override
  Widget build(BuildContext context) {
    final search = context.watch<MeetupSearchProvider?>();
    final map = context.read<MeetupMapInteraction>();
    final hasOrigins = context.select(
      (MeetupMapInteraction map) => map.origins.isNotEmpty,
    );
    final selection = context.watch<MeetupMapSelection>();
    final readiness = search?.inputsVerified == true
        ? search?.session?.readiness
        : null;
    final rows = search?.canUsePlaces == true
        ? search!.recommendations.value
        : const <MeetupRecommendation>[];
    final picked = selection.value;
    final row = rows
        .where(
          (item) =>
              item.place.id == picked?.placeId &&
              item.discoveryBatchId == picked?.calculationId,
        )
        .firstOrNull;
    final state = _state(search, rows);
    final searching = state == _MapState.searching;
    final showResults = state == _MapState.results && !editing;
    final code = search?.search?.failureCode;
    final needsStarts =
        (search?.inputsVerified == true && (readiness?.usable ?? 0) == 0) ||
        code == 'LOCATION_INPUTS_REQUIRED';
    final tooMany = code == 'PARTICIPANT_LIMIT';
    final canVote = !editing && !searching && _canVote(rows);
    final l10n = context.l10n;
    final excluded = search?.currentResults?.excludedParticipantCount ?? 0;
    final status = switch (state) {
      _MapState.preparing => l10n.smartMeetupPreparing,
      _MapState.offline => l10n.smartMeetupNetworkRequired,
      _MapState.searching when search?.cancelling == true =>
        l10n.smartMeetupCancellingSearch,
      _MapState.searching => _stageText(context, search?.stage),
      _MapState.cancelled => l10n.meetupSearchCancelled,
      _MapState.empty => l10n.smartMeetupNoPlaces,
      _MapState.error when needsStarts => l10n.meetupMissingInputs,
      _MapState.error when tooMany => l10n.meetupSearchTooManyParticipants,
      _MapState.error
          when search?.session?.status == MeetupSessionStatus.expired =>
        l10n.meetupExpired,
      _MapState.error
          when search?.session?.status == MeetupSessionStatus.cancelled =>
        l10n.meetupCancelled,
      _MapState.error
          when search?.staleSearch == true ||
              search?.search?.status.ended == true =>
        l10n.smartMeetupSearchChanged,
      _MapState.error when search?.authorized == false =>
        l10n.smartMeetupSearchUnavailable,
      _MapState.error => l10n.smartMeetupSearchFailed,
      _MapState.ready when needsStarts => l10n.meetupMissingInputs,
      _ => null,
    };

    final preparationRetry =
        preparationFailed ||
        search?.session?.status == MeetupSessionStatus.expired ||
        search?.session?.status == MeetupSessionStatus.cancelled;
    final operationRetry =
        state == _MapState.error &&
        !needsStarts &&
        !tooMany &&
        search?.authorized == true &&
        !editing &&
        search?.staleSearch != true &&
        search?.search?.status.ended != true;
    final (label, icon, action) = switch (state) {
      _MapState.searching => (
        l10n.cancel,
        Icons.close_rounded,
        search?.canCancel == true ? search!.cancel : null,
      ),
      _MapState.results when !editing => (
        l10n.meetupSearchMoreAction,
        Icons.search_rounded,
        search?.canContinue == true ? search!.more : null,
      ),
      _MapState.error when preparationRetry => (
        l10n.retry,
        Icons.refresh,
        onPrepare,
      ),
      _MapState.error when operationRetry => (
        l10n.retry,
        Icons.refresh,
        search!.retry,
      ),
      _ => (
        l10n.smartMeetupStartSearch,
        Icons.auto_awesome_rounded,
        search?.canStart == true ? onStart : null,
      ),
    };

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.all(AppSpacing.compact),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
              child: AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.standard),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    for (final outgoing in previous)
                      IgnorePointer(child: ExcludeSemantics(child: outgoing)),
                    ?current,
                  ],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, -.13),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: searching
                    ? _MapStatus(
                        key: const ValueKey('searching'),
                        message: status!,
                        busy: true,
                      )
                    : showResults
                    ? _SearchResultsHeader(
                        key: const ValueKey('results'),
                        count: rows.length,
                        excluded: excluded,
                        onEditFilters: onEditFilters,
                        onVoting: canVote ? onVoting : null,
                      )
                    : Column(
                        key: const ValueKey('filters'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppSpacing.xs,
                        children: [
                          _SmartMeetFilterHeader(
                            draft: preferences,
                            onFilter: onFilter,
                          ),
                          _ParticipantsStatusChip(
                            readiness: readiness,
                            onPressed: onParticipants,
                          ),
                          if (status != null)
                            _MapStatus(
                              message: status,
                              search: needsStarts && state != _MapState.offline
                                  ? search
                                  : null,
                              busy: state == _MapState.preparing,
                              onLocations:
                                  needsStarts && state != _MapState.offline
                                  ? onLocations
                                  : null,
                            ),
                        ],
                      ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: row == null ? .7 : .5,
              widthFactor: 1,
              alignment: Alignment.bottomCenter,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: Responsive.contentMaxWidth,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: AppSpacing.sm,
                    children: [
                      if (hasOrigins && row == null)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: IconButton.filledTonal(
                            tooltip: l10n.smartMeetupFrameParticipants,
                            style: IconButton.styleFrom(
                              backgroundColor: context.palette.surface,
                              minimumSize: const Size.square(
                                AppSizes.touchTarget,
                              ),
                            ),
                            onPressed: map.frameOrigins,
                            icon: const Icon(Icons.center_focus_strong_rounded),
                          ),
                        ),
                      if (row != null &&
                          picked != null &&
                          !searching &&
                          !editing)
                        Flexible(
                          child: SingleChildScrollView(
                            child: SmartMeetupMapPlaceCard(
                              compact: true,
                              selecting: selecting,
                              row: row,
                              onDetails: () => onDetails(picked),
                              onSelect: () => onOuting(picked),
                              onDismiss: () => selection.value = null,
                            ),
                          ),
                        ),
                      _SmartMeetFloatingAction(
                        label: label,
                        icon: icon,
                        onPressed: action,
                        secondary: searching,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  _MapState _state(
    MeetupSearchProvider? search,
    List<MeetupRecommendation> rows,
  ) {
    final status = search?.search?.status;
    return switch (true) {
      _ when offline || search?.offline == true => _MapState.offline,
      _ when preparationFailed || search?.authorized == false =>
        _MapState.error,
      _ when search?.busy == true => _MapState.searching,
      _ when rows.isEmpty && search?.search?.failureCode == 'CATALOG_EMPTY' =>
        _MapState.empty,
      _
          when search?.failure != null ||
              search?.staleSearch == true ||
              status?.ended == true ||
              status == MeetupSearchStatus.failed ||
              status == MeetupSearchStatus.temporaryRoutingFailure =>
        _MapState.error,
      _ when search?.running == true => _MapState.searching,
      _ when search?.inputsVerified != true => _MapState.preparing,
      _ when status == MeetupSearchStatus.cancelled => _MapState.cancelled,
      _ when rows.isNotEmpty => _MapState.results,
      _
          when status == MeetupSearchStatus.exhausted ||
              search?.currentResults != null =>
        _MapState.empty,
      _ => _MapState.ready,
    };
  }

  bool _canVote(List<MeetupRecommendation> rows) {
    if (!selecting || selectionLimit < 2) return false;
    final batches = <String>{};
    return rows.any((row) {
      final batch = row.discoveryBatchId;
      return batch != null && !batches.add(batch);
    });
  }

  String _stageText(BuildContext context, MeetupDiscoveryStage? stage) {
    final l10n = context.l10n;
    return switch (stage) {
      null || MeetupDiscoveryStage.started => l10n.smartMeetupStartingSearch,
      MeetupDiscoveryStage.validatingParticipants =>
        l10n.smartMeetupCheckingParticipants,
      MeetupDiscoveryStage.calculatingSharedRegion =>
        l10n.smartMeetupFindingSharedArea,
      MeetupDiscoveryStage.expandingReachability =>
        l10n.smartMeetupExpandingSearchArea,
      MeetupDiscoveryStage.candidatesSelected =>
        l10n.smartMeetupFindingSuitablePlaces,
      MeetupDiscoveryStage.ranking => l10n.smartMeetupRankingRecommendations,
    };
  }
}

class _SmartMeetFilterHeader extends StatelessWidget {
  const _SmartMeetFilterHeader({required this.draft, required this.onFilter});

  final MeetupPreferences draft;
  final ValueChanged<GroupMeetupFilter> onFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final category = context
        .watch<MeetupPreferencesProvider>()
        .categories
        .where((option) => draft.categoryIds.contains(option.id))
        .map((option) => option.label(l10n.locale.languageCode))
        .join(', ');
    final budgets = draft.budgetLevels.where(
      (level) => level != BudgetLevel.unknown,
    );
    final filters = [
      (
        filter: GroupMeetupFilter.budget,
        icon: Icons.payments_outlined,
        label: budgets.isEmpty
            ? l10n.smartMeetupAnyBudget
            : budgets.map(budgetSymbol).join(', '),
        active: budgets.isNotEmpty,
      ),
      (
        filter: GroupMeetupFilter.optimization,
        icon: Icons.track_changes_rounded,
        label: groupMeetupOptimizationLabel(context, draft.optimization),
        active: true,
      ),
      (
        filter: GroupMeetupFilter.category,
        icon: Icons.category_outlined,
        label: category.isEmpty ? l10n.smartMeetupAllCategories : category,
        active: category.isNotEmpty,
      ),
      (
        filter: GroupMeetupFilter.rating,
        icon: Icons.star_border_rounded,
        label: groupMeetupRatingLabel(context, draft.minimumRating),
        active: draft.minimumRating != null,
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final filter in filters)
            ActionChip(
              tooltip: filter.label,
              avatar: Icon(filter.icon, size: 18),
              backgroundColor: filter.active
                  ? context.colors.primaryContainer
                  : context.palette.surface,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 168),
                    child: Text(
                      filter.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
                ],
              ),
              onPressed: () => onFilter(filter.filter),
            ),
        ],
      ),
    );
  }
}

class _ParticipantsStatusChip extends StatelessWidget {
  const _ParticipantsStatusChip({
    required this.readiness,
    required this.onPressed,
  });

  final MeetupReadinessSummary? readiness;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final summary = readiness;
    return _MapPanel(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.sheet),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.compact,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.sm,
            children: [
              Icon(
                Icons.people_alt_outlined,
                color: context.palette.brandStrong,
              ),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary == null
                          ? l10n.meetupParticipantsTitle
                          : l10n.smartMeetupParticipantCount(summary.intended),
                      style: context.texts.labelLarge,
                    ),
                    if (summary != null)
                      Text(
                        l10n.smartMeetupUsableStarts(summary.usable),
                        style: context.texts.bodySmall,
                      ),
                  ],
                ),
              ),
              Icon(context.chevronForward, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchResultsHeader extends StatelessWidget {
  const _SearchResultsHeader({
    super.key,
    required this.count,
    required this.excluded,
    required this.onEditFilters,
    this.onVoting,
  });

  final int count, excluded;
  final VoidCallback onEditFilters;
  final VoidCallback? onVoting;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _MapPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.compact),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Text(
                  [
                    l10n.smartMeetupPlacesFound(count),
                    if (excluded > 0)
                      l10n.meetupExcludedRoutingParticipants(excluded),
                  ].join('\n'),
                  style: context.texts.labelLarge,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: onEditFilters,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text(l10n.smartMeetupEditFilters),
            ),
            if (onVoting != null)
              TextButton(
                onPressed: onVoting,
                child: Text(l10n.meetupSelectVotingPlaces),
              ),
          ],
        ),
      ),
    );
  }
}

class _MapStatus extends StatelessWidget {
  const _MapStatus({
    super.key,
    required this.message,
    this.busy = false,
    this.onLocations,
    this.search,
  });

  final String message;
  final bool busy;
  final VoidCallback? onLocations;
  final MeetupSearchProvider? search;

  @override
  Widget build(BuildContext context) => _MapPanel(
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.compact,
        vertical: AppSpacing.sm,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          if (busy && !AppMotion.reduce(context))
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          Semantics(
            liveRegion: true,
            child: Text(message, style: context.texts.labelLarge),
          ),
          if (onLocations != null)
            TextButton(
              onPressed: onLocations,
              child: Text(context.l10n.myLocations),
            ),
        ],
      ),
    ),
  );
}

class _MapPanel extends StatelessWidget {
  const _MapPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    elevation: 3,
    color: context.palette.surface,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: context.palette.brandSoftBorder),
      borderRadius: BorderRadius.circular(AppRadii.sheet),
    ),
    child: child,
  );
}

class _SmartMeetFloatingAction extends StatelessWidget {
  const _SmartMeetFloatingAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.secondary,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool secondary;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: 200, maxWidth: 360),
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: const StadiumBorder(),
        elevation: 3,
        backgroundColor: secondary ? context.colors.secondaryContainer : null,
        foregroundColor: secondary ? context.colors.onSecondaryContainer : null,
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: 21),
      label: Text(label, textAlign: TextAlign.center),
    ),
  );
}
