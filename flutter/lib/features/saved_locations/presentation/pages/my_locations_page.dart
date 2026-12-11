import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';

import '../../domain/entities/saved_location.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/default_location_selection_sheet.dart';
import '../widgets/saved_locations_design.dart';
import 'add_edit_location_page.dart';

import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_list.dart';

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
      if (transportation.preference == null) {
        unawaited(transportation.refresh());
      }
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
    SavedLocationsView state,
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
    body: Selector<SavedLocationsProvider, SavedLocationsView>(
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
          ? SavedLocationsList(
              state: state,
              openingEditor: _openingEditor,
              onEdit: (location) => _openEditor(existing: location),
              onPickDefault: () => _pickDefault(context, state),
            )
          : AppEmptyState(message: context.l10n.dataLoadFailed),
    ),
  );
}
