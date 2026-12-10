import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/pages/location_privacy_page.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_option_card.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../../domain/repositories/saved_location_local_store.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/default_location_selection_sheet.dart';
import '../widgets/saved_location_card.dart';
import '../widgets/saved_locations_design.dart';
import '../widgets/transportation_selector.dart';
import 'add_edit_location_page.dart';

typedef _LocationsView = ({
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

class MyLocationsPage extends StatefulWidget {
  const MyLocationsPage({super.key});

  @override
  State<MyLocationsPage> createState() => _MyLocationsPageState();
}

class _MyLocationsPageState extends State<MyLocationsPage> {
  late final int _session = context.read<SavedLocationsProvider>().session;
  bool _openingEditor = false;

  @override
  void initState() {
    super.initState();
    final session = _session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<SavedLocationsProvider>();
      if (!provider.matchesSession(session)) return;
      unawaited(provider.refresh());
      final privacy = context.read<LocationPrivacyProvider>();
      unawaited(privacy.ensureSettings());
      final transportation = context.read<TransportationPreferencesProvider>();
      if (transportation.preference == null)
        unawaited(transportation.refresh());
    });
  }

  Future<void> _openEditor({SavedLocation? existing}) async {
    if (_openingEditor) return;
    setState(() => _openingEditor = true);
    try {
      await Get.to<bool>(
        () =>
            AddEditLocationPage(existing: existing, expectedSession: _session),
      );
    } finally {
      if (mounted) setState(() => _openingEditor = false);
    }
  }

  Future<void> _pickDefault(
    BuildContext sheetContext,
    _LocationsView state,
  ) async {
    final updated = await DefaultLocationSelectionSheet.show(
      sheetContext,
      locations: state.locations,
      selected: state.defaultLocation,
      session: _session,
    );
    if (mounted && updated == true) {
      AppSnackBar.show(context.l10n.savedLocationDefaultUpdated);
    }
  }

  @override
  Widget build(BuildContext context) => SavedLocationsScaffold(
    title: context.l10n.myLocations,
    body: Selector<SavedLocationsProvider, _LocationsView>(
      selector: (_, provider) => (
        active: provider.matchesSession(_session),
        busy: provider.isBusy,
        loaded: provider.hasLoaded,
        loading: provider.isLoading,
        locations: provider.locations,
        pending: provider.pending,
        defaultLocation: provider.defaultLocation,
        failure: provider.readFailure,
        writeFailure: provider.writeFailure,
      ),
      builder: (context, state, _) => state.active
          ? _body(context, state)
          : AppEmptyState(message: context.l10n.dataLoadFailed),
    ),
  );

  Widget _body(BuildContext context, _LocationsView state) {
    final l = context.l10n;
    final provider = context.read<SavedLocationsProvider>();
    final defaultId =
        state.defaultLocation?.source == StartingLocationSource.savedLocation
        ? state.defaultLocation?.referenceId
        : null;
    final drafts = {for (final change in state.pending) ?change.id: change};
    final locations = [...state.locations]
      ..sort((first, second) {
        if (first.id == defaultId) return first.id == second.id ? 0 : -1;
        if (second.id == defaultId) return 1;
        final date = second.createdAt.compareTo(first.createdAt);
        return date == 0 ? first.id.compareTo(second.id) : date;
      });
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
    final busy = state.busy || _openingEditor;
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.bookmark_border_rounded,
                            color: context.palette.brandStrong,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                l.savedLocationList,
                                style: context.texts.titleLarge,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (offline && usable) ...[
                        const SizedBox(height: 8),
                        const AppOfflineIndicator(isOffline: true),
                      ],
                    ],
                  ),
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
                                  : () => _openEditor(existing: location),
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
                              : () => _pickDefault(context, state),
                          icon: const Icon(Icons.swap_vert_rounded),
                          label: Text(l.startingLocationChange),
                        ),
                      ],
                      const SizedBox(height: 14),
                      const _LocationPrivacyCard(),
                      const SizedBox(height: 10),
                      const TransportationSelector(),
                      const SizedBox(height: 16),
                      SavedLocationsAction(
                        icon: Icons.add_rounded,
                        label: l.savedLocationAdd,
                        onPressed: busy ? null : () => _openEditor(),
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

class _LocationPrivacyCard extends StatelessWidget {
  const _LocationPrivacyCard();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final visibility = context.select(
      (LocationPrivacyProvider provider) => provider.displayVisibility,
    );
    return SavedLocationsSurface(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const SavedLocationGlyph(Icons.shield_outlined),
        title: Text(l.locationPrivacyTitle),
        subtitle: visibility == null ? null : Text(visibility.label(l)),
        trailing: Icon(context.chevronForward, size: 18),
        onTap: () => Get.to(() => const LocationPrivacyPage()),
      ),
    );
  }
}
