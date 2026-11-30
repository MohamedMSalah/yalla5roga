import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_cover_image.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';
import 'package:yalla_5roga/features/route_preview/presentation/route_preview_widgets.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_mode_chip.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_results.dart';
import '../providers/meetup_map_route_provider.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_search_provider.dart';
import 'meetup_preference_chips.dart';

class SmartMeetupMapPlaceCard extends StatelessWidget {
  const SmartMeetupMapPlaceCard({
    super.key,
    required this.row,
    required this.account,
    this.onDetails,
    this.onRoute,
    this.onSelect,
    required this.onDismiss,
  });

  final MeetupRecommendation row;
  final String? account;
  final VoidCallback? onDetails, onRoute, onSelect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final route = context.watch<MeetupMapRouteProvider>();
    final place = row.place;
    final categories = context.watch<MeetupPreferencesProvider>().categories;
    final category = categories
        .where((item) => item.id == place.categoryId)
        .firstOrNull;
    final language = l10n.locale.languageCode;
    final own = row.travelEstimates
        .where((item) => item.participantId == account)
        .firstOrNull;
    final title = place.localizedName(l10n);
    final budget = row.budgetLevel == BudgetLevel.unknown
        ? l10n.meetupUnknownPrice
        : budgetLabel(l10n, row.budgetLevel);
    return Material(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.compact),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlaceCoverImage.fromSuggested(
                  place: place,
                  width: 56,
                  height: 56,
                  radius: AppRadii.small,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.texts.titleMedium),
                      Text(
                        [
                          category?.label(language) ??
                              l10n.meetupUnavailableCategory,
                          row.city?.label(language) ??
                              place.localizedArea(l10n),
                        ].where((value) => value.isNotEmpty).join(' · '),
                        style: context.texts.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onDismiss,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.compact,
              runSpacing: AppSpacing.xs,
              children: [
                if (row.averageRating case final rating?)
                  Text(
                    l10n.meetupPlaceRatingSummary(rating, row.ratingCount),
                    style: context.texts.labelMedium,
                  )
                else
                  Text(
                    l10n.meetupNoPlaceRatings,
                    style: context.texts.labelMedium,
                  ),
                Text(budget, style: context.texts.labelMedium),
              ],
            ),
            _TravelReadout(estimate: own),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton(
                  onPressed: onSelect,
                  child: Text(l10n.meetupSelectMapVenue),
                ),
                TextButton(
                  onPressed: onDetails,
                  child: Text(l10n.meetupViewPlace),
                ),
                TextButton(
                  onPressed: route.loading ? null : onRoute,
                  child: Text(
                    route.loading
                        ? l10n.meetupLoadingRoute
                        : route.overlay == null
                        ? l10n.meetupViewRoute
                        : l10n.meetupHideRoute,
                  ),
                ),
              ],
            ),
            if (route.failure case final error?)
              Semantics(
                liveRegion: true,
                child: Text(FailureMessageMapper.localize(error, l10n)),
              )
            else if (route.unavailable case final status?) ...[
              RouteUnavailableWidget(status: status),
              if (const {
                RoutePreviewStatus.startingLocationRequired,
                RoutePreviewStatus.transportationRequired,
                RoutePreviewStatus.routingConsentRequired,
              }.contains(status))
                const _RouteSetup(),
            ],
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: AppSpacing.xs),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(
                l10n.meetupParticipantTravel,
                style: context.texts.titleSmall,
              ),
              children: [
                if (own != null)
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        child: Icon(
                          TransportationModeChip.icon(own.mode),
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.meetupYourTravel,
                              style: context.texts.labelLarge,
                            ),
                            Text(
                              TransportationModeChip.label(l10n, own.mode),
                              style: context.texts.bodySmall,
                            ),
                            _TravelReadout(estimate: own),
                          ],
                        ),
                      ),
                    ],
                  ),
                Text(
                  l10n.meetupTravelVisibility,
                  style: context.texts.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteSetup extends StatelessWidget {
  const _RouteSetup();

  @override
  Widget build(BuildContext context) {
    final search = context.read<MeetupSearchProvider>();
    return StartingLocationEditor(
      scope: (context: StartingLocationContext.meetup, id: search.id),
      inputVersion: search.search?.inputVersion,
      actionOnly: true,
      onChanged: search.recheckInputs,
    );
  }
}

class _TravelReadout extends StatelessWidget {
  const _TravelReadout({required this.estimate});
  final MeetupTravelEstimate? estimate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final seconds = estimate?.seconds, meters = estimate?.meters;
    return Wrap(
      spacing: AppSpacing.compact,
      runSpacing: AppSpacing.xs,
      children: [
        Text(
          l10n.meetupEstimatedTime(
            seconds == null
                ? l10n.routePreviewNoEstimate
                : l10n.routePreviewMinutes((seconds / 60).ceil()),
          ),
          style: context.texts.bodySmall,
        ),
        Text(
          l10n.meetupEstimatedRoadDistance(
            meters == null
                ? l10n.routePreviewNoEstimate
                : l10n.routePreviewMeters(meters.round()),
          ),
          style: context.texts.bodySmall,
        ),
      ],
    );
  }
}
