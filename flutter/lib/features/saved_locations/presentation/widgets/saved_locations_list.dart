import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/default_starting_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/domain/repositories/saved_location_local_store.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_card.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_privacy_card.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_header.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/transportation_selector.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';

typedef SavedLocationsView = ({
  bool active,
  bool busy,
  bool loaded,
  bool loading,
  List<SavedLocation> locations,
  List<PendingLocationChange> pending,
  DefaultStartingLocation? defaultLocation,
  Failure? failure,
  Failure? writeFailure,
});

class SavedLocationsList extends StatelessWidget {
  const SavedLocationsList({
    super.key,
    required this.state,
    required this.openingEditor,
    required this.onEdit,
    required this.onPickDefault,
  });

  final SavedLocationsView state;
  final bool openingEditor;
  final ValueChanged<SavedLocation?> onEdit;
  final VoidCallback onPickDefault;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = context.read<SavedLocationsProvider>();
    final defaultId =
        state.defaultLocation?.source == StartingLocationSource.savedLocation
        ? state.defaultLocation?.referenceId
        : null;
    final drafts = {for (final change in state.pending) ?change.id: change};
    final locations = SavedLocationsProvider.orderForDisplay(
      state.locations,
      defaultId,
    );
    final additions = state.pending
        .where((change) => change.id == null)
        .toList();
    final keys = [
      for (final location in locations) ValueKey(location.id),
      for (final change in additions) ValueKey(change.draft.clientId),
    ];
    final indices = {for (final entry in keys.indexed) entry.$2: entry.$1};
    final offline =
        state.failure is NetworkFailure || state.writeFailure is NetworkFailure;
    final usable = state.loaded || keys.isNotEmpty;
    final busy = state.busy || openingEditor;
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = math.max(
          16.0,
          (constraints.maxWidth - Responsive.contentMaxWidth) / 2,
        );
        final inset = EdgeInsets.symmetric(horizontal: horizontal);
        return RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              provider.recover(revalidate: true),
              context.read<LocationPrivacyProvider>().refreshSettings(),
              context.read<TransportationPreferencesProvider>().refresh(),
            ]);
          },
          child: CustomScrollView(
            key: const PageStorageKey('my-locations'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: inset.copyWith(top: 16, bottom: 12),
                sliver: SliverToBoxAdapter(
                  child: SavedLocationsHeader(isOffline: offline && usable),
                ),
              ),
              SliverPadding(
                padding: inset,
                sliver: SliverList.builder(
                  itemCount: keys.length,
                  findChildIndexCallback: (key) => indices[key],
                  itemBuilder: (context, index) {
                    final location = index < locations.length
                        ? locations[index]
                        : null;
                    final change = location == null
                        ? additions[index - locations.length]
                        : drafts[location.id];
                    return Padding(
                      key: keys[index],
                      padding: const EdgeInsets.only(bottom: 8),
                      child:
                          Selector<
                            TransportationPreferencesProvider,
                            TransportationMode?
                          >(
                            selector: (_, provider) =>
                                provider.preference?.defaultMode,
                            builder: (context, mode, _) => SavedLocationCard(
                              location: change?.draft ?? location!,
                              isDefault:
                                  location != null && location.id == defaultId,
                              inheritedTransportation: mode,
                              pending: change != null,
                              onTap: busy || change != null || location == null
                                  ? null
                                  : () => onEdit(location),
                              onRemove: busy || change == null
                                  ? null
                                  : () => provider.discard(change),
                            ),
                          ),
                    );
                  },
                ),
              ),
              SliverPadding(
                padding: inset.copyWith(bottom: 24),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!usable && state.failure == null)
                        const AppShimmer(
                          child: Column(
                            children: [
                              ShimmerBone(height: 84, width: double.infinity),
                              SizedBox(height: 8),
                              ShimmerBone(height: 84, width: double.infinity),
                            ],
                          ),
                        ),
                      if (state.loaded && keys.isEmpty)
                        AppEmptyState(
                          icon: Icons.place_outlined,
                          message: l.savedLocationsEmpty,
                          subtitle: l.savedLocationEmptyHint,
                          compact: true,
                        ),
                      if (state.failure case final failure? when !usable)
                        Column(
                          children: [
                            Text(FailureMessageMapper.localize(failure, l)),
                            TextButton(
                              onPressed: state.loading
                                  ? null
                                  : () => provider.recover(revalidate: true),
                              child: Text(l.retry),
                            ),
                          ],
                        ),
                      if (state.writeFailure case final failure?)
                        if (failure is! NetworkFailure)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              FailureMessageMapper.localize(failure, l),
                            ),
                          ),
                      if (locations.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: busy || offline || locations.length < 2
                              ? null
                              : onPickDefault,
                          icon: const Icon(Icons.swap_vert_rounded),
                          label: Text(l.startingLocationChange),
                        ),
                      ],
                      const SizedBox(height: 14),
                      const SavedLocationPrivacyCard(),
                      const SizedBox(height: 10),
                      const TransportationSelector(),
                      const SizedBox(height: 16),
                      SavedLocationsAction(
                        icon: Icons.add_rounded,
                        label: l.savedLocationAdd,
                        onPressed: busy ? null : () => onEdit(null),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
