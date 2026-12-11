import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';

import '../../domain/entities/default_starting_location.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/location_source_selector.dart';
import 'add_edit_location_page.dart';

import 'package:yalla_5roga/features/saved_locations/presentation/widgets/starting_location_source_content.dart';

class SelectStartingLocationPage extends StatefulWidget {
  const SelectStartingLocationPage({super.key});

  @override
  State<SelectStartingLocationPage> createState() =>
      _SelectStartingLocationPageState();
}

class _SelectStartingLocationPageState
    extends State<SelectStartingLocationPage> {
  late final int _session;
  LocationSelectionMethod? _selection;
  bool _loadingBookmarks = false;
  bool _openingForm = false;

  @override
  void initState() {
    super.initState();
    final provider = context.read<SavedLocationsProvider>();
    _session = provider.session;
  }

  Future<void> _choose(LocationSelectionMethod method) async {
    if (method == LocationSelectionMethod.gps ||
        method == LocationSelectionMethod.map) {
      if (_openingForm) return;
      final provider = context.read<SavedLocationsProvider>();
      final previousDefault = provider.defaultLocation?.referenceId;
      setState(() => _openingForm = true);
      final selected = await Get.to<bool>(
        () => AddEditLocationPage(
          makeDefault: true,
          initialMethod: method,
          expectedSession: _session,
        ),
      );
      if (!mounted) return;
      setState(() => _openingForm = false);
      if (selected == true &&
          provider.matchesSession(_session) &&
          provider.defaultLocation?.referenceId != previousDefault) {
        Get.back();
      }
      return;
    }
    setState(() => _selection = method);
    if (method == LocationSelectionMethod.bookmark) await _loadBookmarks();
  }

  Future<void> _loadBookmarks() async {
    setState(() => _loadingBookmarks = true);
    await context.read<DiscoverProvider>().loadSavedPlaces(force: true);
    if (mounted) setState(() => _loadingBookmarks = false);
  }

  Future<void> _setDefault(StartingLocationSource source, String id) async {
    final provider = context.read<SavedLocationsProvider>();
    if (!provider.matchesSession(_session)) return;
    final saved = await provider.setDefault(source, id);
    if (mounted && saved && provider.matchesSession(_session)) Get.back();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = context.watch<SavedLocationsProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(l.defaultStartingLocation)),
      body: SafeArea(
        child: provider.matchesSession(_session)
            ? StartingLocationSourceContent(
                provider: provider,
                selection: _selection,
                openingForm: _openingForm,
                loadingBookmarks: _loadingBookmarks,
                onChoose: _choose,
                onChangeSource: () => setState(() => _selection = null),
                onSetDefault: _setDefault,
                onRetryBookmarks: _loadBookmarks,
              )
            : AppEmptyState(message: l.dataLoadFailed),
      ),
    );
  }
}
