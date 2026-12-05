import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/default_starting_location_tile.dart';
import '../widgets/saved_location_card.dart';
import '../widgets/saved_locations_design.dart';
import 'add_edit_location_page.dart';
import 'select_starting_location_page.dart';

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
      if (provider.matchesSession(session)) unawaited(provider.refresh());
    });
  }

  Future<void> _remove(SavedLocation location) async {
    final l = context.l10n;
    final confirmed = await AppAlert.confirm(
      title: l.savedLocationDelete,
      message: l.savedLocationDeletePrompt,
      confirmText: l.savedLocationDelete,
      cancelText: l.cancel,
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    final provider = context.read<SavedLocationsProvider>();
    if (provider.matchesSession(_session)) await provider.delete(location.id);
  }

  Future<void> _openEditor({
    SavedLocation? existing,
    SavedLocationType? type,
  }) async {
    if (_openingEditor) return;
    setState(() => _openingEditor = true);
    try {
      await Get.to(
        () => AddEditLocationPage(
          existing: existing,
          initialType: type,
          expectedSession: _session,
        ),
      );
    } finally {
      if (mounted) setState(() => _openingEditor = false);
    }
  }

  bool _isDefault(SavedLocationsProvider provider, SavedLocation location) =>
      provider.defaultLocation?.matches(
        StartingLocationSource.savedLocation,
        location.id,
      ) ??
      false;

  void _openType(SavedLocationsProvider provider, SavedLocationType type) {
    if (type == SavedLocationType.custom) {
      unawaited(_openEditor(type: type));
      return;
    }
    final candidates = provider.locations.where(
      (location) => location.type == type,
    );
    final existing =
        candidates
            .where((location) => _isDefault(provider, location))
            .firstOrNull ??
        candidates.firstOrNull;
    if (existing != null && provider.hasPendingEdit(existing.id)) return;
    unawaited(_openEditor(existing: existing, type: type));
  }

  Future<void> _toggleDefault(
    SavedLocationsProvider provider,
    SavedLocation location,
  ) => _isDefault(provider, location)
      ? provider.clearDefault()
      : provider.setDefault(StartingLocationSource.savedLocation, location.id);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = context.watch<SavedLocationsProvider>();
    return SavedLocationsScaffold(
      title: l.myLocations,
      body: Builder(
        builder: (context) => provider.matchesSession(_session)
            ? _body(context, provider)
            : AppEmptyState(message: l.dataLoadFailed),
      ),
    );
  }

  Widget _body(BuildContext context, SavedLocationsProvider provider) {
    final l = context.l10n;
    final failure = provider.readFailure;
    final offline =
        failure is NetworkFailure || provider.writeFailure is NetworkFailure;
    if (!provider.hasLoaded &&
        provider.isLoading &&
        failure == null &&
        provider.pending.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final busy = provider.isBusy || _openingEditor;
    final manage = provider.hasLoaded && !busy && !offline;
    final personalDefault = provider.locations
        .where((location) => _isDefault(provider, location))
        .firstOrNull;
    final typeStyle = Theme.of(context).textTheme.titleLarge;
    Future<void> revalidate() => provider.recover(revalidate: true);
    return RefreshIndicator(
      onRefresh: revalidate,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: Responsive.pagePadding(),
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (provider.hasLoaded || !provider.isLoading)
                    DefaultStartingLocationTile(
                      location: provider.defaultLocation,
                      personalLocation: personalDefault,
                      onSelect: manage
                          ? () =>
                                Get.to(() => const SelectStartingLocationPage())
                          : null,
                      onClear: manage ? provider.clearDefault : null,
                      onTransportationChanged: manage
                          ? provider.updateDefaultBookmarkTransportation
                          : null,
                    ),
                  if (offline) const AppOfflineIndicator(isOffline: true),
                  if (failure != null && failure is! NetworkFailure)
                    Text(FailureMessageMapper.localize(failure, l)),
                  if (provider.writeFailure case final failure?)
                    if (failure is! NetworkFailure)
                      Semantics(
                        liveRegion: true,
                        child: Text(FailureMessageMapper.localize(failure, l)),
                      ),
                  if (offline || failure != null || provider.pending.isNotEmpty)
                    TextButton(
                      onPressed: busy ? null : revalidate,
                      child: Text(l.retry),
                    ),
                  if (provider.isSaving) const LinearProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(l.savedLocationQuickTypes, style: typeStyle),
                  const SizedBox(height: 8),
                  SavedLocationTypeGrid(
                    selected: personalDefault?.type,
                    onSelect: busy ? null : (type) => _openType(provider, type),
                  ),
                  const SizedBox(height: 16),
                  SavedLocationsAction(
                    icon: Icons.add_rounded,
                    label: l.savedLocationAdd,
                    onPressed: busy ? null : () => _openEditor(),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Icon(
                        Icons.bookmark_border_rounded,
                        color: context.palette.brandStrong,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l.savedLocationList, style: typeStyle),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (provider.hasLoaded &&
                      provider.locations.isEmpty &&
                      provider.pending.isEmpty)
                    AppEmptyState(
                      message: l.savedLocationsEmpty,
                      compact: true,
                    ),
                  for (final location in provider.locations)
                    if (!provider.hasPendingEdit(location.id))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SavedLocationCard(
                          location: location,
                          isDefault: _isDefault(provider, location),
                          onTap: busy
                              ? null
                              : () => _openEditor(existing: location),
                          onDefaultChanged: manage
                              ? () => _toggleDefault(provider, location)
                              : null,
                          onRemove: manage ? () => _remove(location) : null,
                        ),
                      ),
                  for (final change in provider.pending)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SavedLocationCard(
                        location: change.draft,
                        isDefault:
                            provider.defaultLocation?.matches(
                              StartingLocationSource.savedLocation,
                              change.id ?? '',
                            ) ??
                            false,
                        pending: true,
                        onRemove: busy ? null : () => provider.discard(change),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
