import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_results.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_search_provider.dart';
import 'smart_meetup_map_place_card.dart';

class GroupMeetupMapOverlays extends StatelessWidget {
  const GroupMeetupMapOverlays({
    super.key,
    required this.preparing,
    required this.preparationFailed,
    required this.offline,
    required this.onPrepare,
    required this.onPreferences,
    required this.onLocations,
    required this.onVoting,
    required this.onOuting,
    required this.onDetails,
    required this.selectionLimit,
    required this.selecting,
  });

  final bool preparing, preparationFailed, offline, selecting;
  final int selectionLimit;
  final VoidCallback onPrepare, onPreferences, onLocations, onVoting;
  final ValueChanged<MeetupPlaceSelection> onOuting, onDetails;

  @override
  Widget build(BuildContext context) {
    final search = context.watch<MeetupSearchProvider?>();
    final selection = context.watch<MeetupMapSelection>();
    final picked = selection.value;
    final rows = search?.recommendations.value ?? const [];
    final row = rows
        .where(
          (item) =>
              item.place.id == picked?.placeId &&
              item.discoveryBatchId == picked?.calculationId,
        )
        .firstOrNull;
    final l10n = context.l10n;
    final status = search?.search?.status;
    final code = search?.search?.failureCode;
    final isOffline = offline || search?.offline == true;
    final unavailable = search != null && !search.authorized;
    final stale =
        search?.staleSearch == true ||
        search?.needsNewSearch == true ||
        status == MeetupSearchStatus.cancelled;
    final failed =
        preparationFailed ||
        search?.failure != null ||
        status == MeetupSearchStatus.failed ||
        status == MeetupSearchStatus.temporaryRoutingFailure;
    final waiting =
        !isOffline &&
        !failed &&
        !unavailable &&
        !stale &&
        (preparing ||
            search?.running == true ||
            search?.busy == true ||
            search?.search == null ||
            search?.currentResults == null &&
                status != MeetupSearchStatus.exhausted);
    final noSuitablePlaces =
        !waiting &&
        rows.isEmpty &&
        (status == MeetupSearchStatus.exhausted || code == 'CATALOG_EMPTY');
    final needStartingPoint = code == 'LOCATION_INPUTS_REQUIRED';
    final tooMany = code == 'PARTICIPANT_LIMIT';
    final excluded = search?.currentResults?.excludedParticipantCount ?? 0;
    final count = search?.currentResults?.recommendations.length ?? rows.length;
    final message = switch (true) {
      _ when isOffline => l10n.smartMeetupNetworkRequired,
      _ when unavailable => l10n.smartMeetupSearchUnavailable,
      _ when waiting => l10n.smartMeetupSearching,
      _ when stale => l10n.smartMeetupSearchChanged,
      _ when needStartingPoint => l10n.meetupSearchRoutingInputsRequired,
      _ when tooMany => l10n.meetupSearchTooManyParticipants,
      _ when noSuitablePlaces => l10n.smartMeetupNoPlaces,
      _ when failed => l10n.smartMeetupSearchFailed,
      _ => l10n.smartMeetupPlacesFound(count),
    };
    final canAct = !waiting && !isOffline && !unavailable;
    final canEdit =
        canAct && search?.inputsVerified == true && noSuitablePlaces;
    final canRetry =
        canAct && failed && !canEdit && !needStartingPoint && !tooMany;
    final canContinue =
        canAct &&
        !failed &&
        !stale &&
        rows.isNotEmpty &&
        search?.canContinue == true;
    final canVote = _canSelectMultiple(search, rows, canAct);
    final canOpenLocations = canAct && needStartingPoint;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.all(AppSpacing.compact),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: _MapStatus(
              message: message,
              detail: excluded > 0 && rows.isNotEmpty
                  ? l10n.meetupExcludedRoutingParticipants(excluded)
                  : null,
              searching: waiting,
              completed: !waiting && !isOffline && !failed && rows.isNotEmpty,
            ),
          ),
          if (canEdit ||
              canOpenLocations ||
              canRetry ||
              canContinue ||
              canVote ||
              (stale && canAct))
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.xs,
                children: [
                  if (canOpenLocations)
                    ActionChip(
                      label: Text(l10n.myLocations),
                      onPressed: onLocations,
                    ),
                  if (canEdit)
                    ActionChip(
                      label: Text(l10n.meetupPreferences),
                      onPressed: onPreferences,
                    ),
                  if (canRetry)
                    ActionChip(
                      label: Text(l10n.retry),
                      onPressed: search == null ? onPrepare : search.retry,
                    ),
                  if (stale && canAct && search != null)
                    ActionChip(
                      label: Text(l10n.smartMeetupSearchAgain),
                      onPressed: search.restart,
                    ),
                  if (canContinue)
                    ActionChip(
                      label: Text(l10n.meetupSearchMore),
                      onPressed: search!.more,
                    ),
                  if (canVote)
                    ActionChip(
                      label: Text(l10n.meetupSelectVotingPlaces),
                      onPressed: onVoting,
                    ),
                ],
              ),
            ),
          if (!isOffline && row != null && picked != null)
            Flexible(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: Responsive.contentMaxWidth,
                  ),
                  child: SingleChildScrollView(
                    child: SmartMeetupMapPlaceCard(
                      compact: true,
                      selecting: selecting,
                      row: row,
                      onDetails: search?.canUsePlaces == true
                          ? () => onDetails(picked)
                          : null,
                      onSelect: search?.canUsePlaces == true
                          ? () => onOuting(picked)
                          : null,
                      onDismiss: () => selection.value = null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool _canSelectMultiple(
    MeetupSearchProvider? search,
    List<MeetupRecommendation> rows,
    bool canAct,
  ) {
    if (!canAct ||
        !selecting ||
        selectionLimit < 2 ||
        search?.canUsePlaces != true) {
      return false;
    }
    final batches = <String?>{};
    return rows.any(
      (row) =>
          row.discoveryBatchId != null && !batches.add(row.discoveryBatchId),
    );
  }
}

class _MapStatus extends StatelessWidget {
  const _MapStatus({
    required this.message,
    required this.detail,
    required this.searching,
    required this.completed,
  });
  final String message;
  final String? detail;
  final bool searching, completed;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 330),
      child: Material(
        elevation: 2,
        color: context.palette.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: context.palette.brandSoftBorder),
          borderRadius: BorderRadius.circular(AppRadii.sheet),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.compact,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.sm,
            children: [
              if (searching && !AppMotion.reduce(context))
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (completed)
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: context.palette.brandStrong,
                ),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: context.texts.labelLarge,
                    ),
                    if (detail != null)
                      Text(
                        detail!,
                        textAlign: TextAlign.center,
                        style: context.texts.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
