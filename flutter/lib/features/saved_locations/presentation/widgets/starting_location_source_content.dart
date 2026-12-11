import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/default_starting_location.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/location_source_selector.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_card.dart';

class StartingLocationSourceContent extends StatelessWidget {
  const StartingLocationSourceContent({
    super.key,
    required this.provider,
    required this.selection,
    required this.openingForm,
    required this.loadingBookmarks,
    required this.onChoose,
    required this.onChangeSource,
    required this.onSetDefault,
    required this.onRetryBookmarks,
  });

  final SavedLocationsProvider provider;
  final LocationSelectionMethod? selection;
  final bool openingForm;
  final bool loadingBookmarks;
  final ValueChanged<LocationSelectionMethod> onChoose;
  final VoidCallback onChangeSource;
  final void Function(StartingLocationSource, String) onSetDefault;
  final VoidCallback onRetryBookmarks;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListView(
      padding: Responsive.pagePadding(),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (selection == null)
                  LocationSourceSelector(
                    enabled: !provider.isSaving && !openingForm,
                    onSelect: onChoose,
                  )
                else ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: provider.isSaving ? null : onChangeSource,
                      child: Text(l.startingChangeSource),
                    ),
                  ),
                  if (selection == LocationSelectionMethod.personal)
                    ..._personal(context)
                  else
                    ..._bookmarks(context),
                ],
                if (provider.isSaving)
                  const Center(child: CircularProgressIndicator()),
                if (provider.writeFailure case final failure?)
                  Semantics(
                    liveRegion: true,
                    child: failure is NetworkFailure
                        ? const AppOfflineIndicator(isOffline: true)
                        : Text(FailureMessageMapper.localize(failure, l)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _personal(BuildContext context) {
    final l = context.l10n;
    return [
      if (provider.locations.isEmpty)
        AppEmptyState(message: l.savedLocationsEmpty, compact: true),
      for (final location in provider.locations)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SavedLocationCard(
            location: location,
            isDefault:
                provider.defaultLocation?.matches(
                  StartingLocationSource.savedLocation,
                  location.id,
                ) ??
                false,
            onTap: provider.isSaving
                ? null
                : () => onSetDefault(
                    StartingLocationSource.savedLocation,
                    location.id,
                  ),
          ),
        ),
    ];
  }

  List<Widget> _bookmarks(BuildContext context) {
    final l = context.l10n;
    final bookmarks = context.watch<DiscoverProvider>();
    if (loadingBookmarks || bookmarks.savedLoading) {
      return [const Center(child: CircularProgressIndicator())];
    }
    if (bookmarks.savedFailed) {
      return [
        AppErrorState(message: l.savedLoadFailed, onRetry: onRetryBookmarks),
      ];
    }
    return [
      if (bookmarks.savedPlaces.isEmpty)
        AppEmptyState(message: l.startingBookmarksEmpty, compact: true),
      for (final place in bookmarks.savedPlaces)
        ListTile(
          leading: const Icon(Icons.bookmark_outline),
          title: Text(place.localizedName(l)),
          subtitle: Text(
            [
              if (place.area.isNotEmpty) place.area,
              if (!place.toOutingPlace().hasCoordinates)
                l.startingCoordinatesUnavailable,
              if (provider.defaultLocation?.matches(
                    StartingLocationSource.savedPlace,
                    place.id,
                  ) ??
                  false)
                l.startingDefaultIndicator,
            ].join(' · '),
          ),
          enabled: !provider.isSaving && place.toOutingPlace().hasCoordinates,
          onTap: () =>
              onSetDefault(StartingLocationSource.savedPlace, place.id),
        ),
    ];
  }
}
