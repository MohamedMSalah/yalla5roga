import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/maps/location_search_provider.dart';
import 'package:yalla_5roga/core/utils/client_uuid.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/core/widgets/app_search_field.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_mode_selector.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/location_source_selector.dart';
import '../widgets/saved_locations_design.dart';
import 'saved_location_map_page.dart';

class AddEditLocationPage extends StatefulWidget {
  const AddEditLocationPage({
    super.key,
    this.existing,
    this.makeDefault = false,
    this.initialMethod,
    this.initialPoint,
    this.initialType,
    this.expectedSession,
  });

  final SavedLocation? existing;
  final bool makeDefault;
  final LocationSelectionMethod? initialMethod;
  final LatLng? initialPoint;
  final SavedLocationType? initialType;
  final int? expectedSession;

  @override
  State<AddEditLocationPage> createState() => _AddEditLocationPageState();
}

class _AddEditLocationPageState extends State<AddEditLocationPage> {
  final _query = TextEditingController();
  final _name = TextEditingController();
  late final _clientId = newClientUuid();
  late final int _session;
  LocationSearchProvider? _search;
  Completer<void>? _reverse;
  SavedLocationType? _type;
  TransportationMode? _transportation;
  bool _transportationChanged = false;
  bool _transportationExpanded = false;
  LatLng? _point;
  String? _address;
  String? _area;
  String? _placeId;
  MapLocationIssue? _locationIssue;
  late bool _setAsDefault = widget.makeDefault;
  bool _choosing = false;
  bool _submitting = false;
  bool _started = false;
  bool _saveAttempted = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _session =
        widget.expectedSession ??
        context.read<SavedLocationsProvider>().session;
    _type = existing?.type ?? widget.initialType;
    if (existing?.type == SavedLocationType.custom) _name.text = existing!.name;
    _transportation = existing?.preferredTransportationMode;
    _placeId = existing?.placeId;
    _address = existing?.address;
    _area = existing?.approximateArea;
    _point = existing == null
        ? widget.initialPoint
        : LatLng(existing.latitude, existing.longitude);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = context.l10n.locale.languageCode;
    if (_search?.language != language) {
      _search?.dispose();
      _search = LocationSearchProvider(
        context.read<LocationRepository>(),
        language: language,
      );
      if (_query.text.isNotEmpty) _search!.search(_query.text);
    }
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_active) return;
      if (widget.initialMethod case final method?) {
        unawaited(_choose(method));
      } else if (widget.initialPoint != null && widget.existing == null) {
        unawaited(_resolve(widget.initialPoint!));
      }
    });
  }

  bool get _active =>
      context.read<SavedLocationsProvider>().matchesSession(_session);

  void _cancelReverse() {
    _reverse?.complete();
    _reverse = null;
  }

  @override
  void dispose() {
    _cancelReverse();
    _search?.dispose();
    _query.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _choose(LocationSelectionMethod method) async {
    if (_choosing || _submitting || !_active) return;
    _clearSearch();
    FocusScope.of(context).unfocus();
    setState(() {
      _choosing = true;
      _locationIssue = null;
    });
    LatLng? point;
    MapLocationIssue? issue;
    if (method == LocationSelectionMethod.gps) {
      final result = await const MapLocation().locate(requestPermission: true);
      point = result.point;
      issue = result.issue;
    } else {
      point = await Navigator.of(context).push<LatLng>(
        MaterialPageRoute(
          builder: (_) =>
              SavedLocationMapPage(initial: _point, session: _session),
        ),
      );
    }
    if (!mounted || !_active) return;
    setState(() {
      _choosing = false;
      _locationIssue = issue;
    });
    if (point != null && (point != _point || _address == null)) {
      _selectPoint(point);
      unawaited(_resolve(point));
    }
  }

  void _selectPoint(LatLng point, {LocationHit? hit}) {
    _cancelReverse();
    setState(() {
      if (_point != point) _placeId = null;
      _point = point;
      _address = null;
      _area = null;
      _locationIssue = null;
      if (hit != null) _applyAddress(hit);
    });
  }

  void _applyAddress(LocationHit hit) {
    final name = hit.name.trim();
    final area = hit.area.trim();
    final combined =
        area.isEmpty || name.toLowerCase().contains(area.toLowerCase())
        ? name
        : '$name, $area';
    _address = combined.isEmpty
        ? null
        : combined.characters.take(500).toString();
    _area = area.isEmpty ? null : area.characters.take(50).toString();
  }

  Future<void> _resolve(LatLng point) async {
    _cancelReverse();
    final request = Completer<void>();
    setState(() => _reverse = request);
    try {
      final lookup = await context
          .read<LocationRepository>()
          .reverseGeocode(
            latitude: point.latitude,
            longitude: point.longitude,
            language: context.l10n.locale.languageCode,
            cancelled: request.future,
          )
          .timeout(const Duration(seconds: 5));
      if (!mounted || !_active || _reverse != request) return;
      if (lookup.hits.firstOrNull case final hit?) _applyAddress(hit);
    } on Object {
      // A confirmed point remains usable when geocoding is unavailable.
    } finally {
      if (mounted && identical(_reverse, request)) {
        setState(_cancelReverse);
      }
    }
  }

  void _clearSearch() {
    _query.clear();
    _search?.search('');
  }

  void _useHit(LocationHit hit) {
    if (!_active) return;
    _clearSearch();
    FocusScope.of(context).unfocus();
    _selectPoint(LatLng(hit.latitude, hit.longitude), hit: hit);
  }

  SavedLocationDraft? _draft() {
    final point = _point;
    final type = _type;
    if (point == null || type == null) return null;
    final existing = widget.existing;
    final name = type == SavedLocationType.custom
        ? _name.text.trim()
        : existing?.type == type
        ? existing!.name
        : type.label(context.l10n);
    return SavedLocationDraft(
      name: name,
      type: type,
      latitude: point.latitude,
      longitude: point.longitude,
      approximateArea: _area,
      address: _address,
      placeId: _placeId,
      preferredTransportationMode: _transportationChanged
          ? _transportation
          : null,
      clearTransportationPreference:
          _transportationChanged && _transportation == null,
      setAsDefault: _setAsDefault,
      clientId: existing == null ? _clientId : null,
      clientEditId: existing == null ? null : _clientId,
      baseUpdatedAt: existing?.updatedAt,
    );
  }

  Future<void> _submit() async {
    final draft = _draft();
    if (_submitting ||
        _choosing ||
        !_active ||
        draft == null ||
        !draft.isValid) {
      return;
    }
    final provider = context.read<SavedLocationsProvider>();
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _saveAttempted = true;
    });
    final saved = await provider.save(draft, id: widget.existing?.id);
    if (!mounted || !_active) return;
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = context.watch<SavedLocationsProvider>();
    final busy = _submitting || _choosing || provider.isBusy;
    final isCurrentDefault =
        widget.existing != null &&
        (provider.defaultLocation?.matches(
              StartingLocationSource.savedLocation,
              widget.existing!.id,
            ) ??
            false);
    return SavedLocationsScaffold(
      title: widget.existing == null ? l.savedLocationAdd : l.savedLocationEdit,
      body: !_active
          ? AppEmptyState(message: l.dataLoadFailed)
          : ListView(
              padding: Responsive.pagePadding(),
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: Responsive.contentMaxWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (provider.readFailure is NetworkFailure)
                          const AppOfflineIndicator(isOffline: true),
                        _locationPanel(busy),
                        const SizedBox(height: 18),
                        Text(
                          l.savedLocationType,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        SavedLocationTypeGrid(
                          selected: _type,
                          onSelect: busy
                              ? null
                              : (type) => setState(() => _type = type),
                        ),
                        if (_type == SavedLocationType.custom) ...[
                          const SizedBox(height: 14),
                          SavedLocationsSurface(
                            feature: true,
                            child: TextField(
                              controller: _name,
                              enabled: !busy,
                              maxLength: 100,
                              textCapitalization: TextCapitalization.words,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: l.savedLocationCustomName,
                                hintText: l.savedLocationCustomHint,
                                prefixIcon: const Icon(Icons.edit_outlined),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        SavedLocationsSurface(
                          padding: EdgeInsets.zero,
                          child: SwitchListTile(
                            secondary: const Icon(Icons.star_border_rounded),
                            title: Text(l.savedLocationDefaultSwitch),
                            value: isCurrentDefault || _setAsDefault,
                            onChanged: busy || isCurrentDefault
                                ? null
                                : (enabled) =>
                                      setState(() => _setAsDefault = enabled),
                          ),
                        ),
                        _transportationOptions(busy),
                        if (_saveAttempted && provider.writeFailure != null)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              FailureMessageMapper.localize(
                                provider.writeFailure!,
                                l,
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        SavedLocationsAction(
                          label: l.savedLocationSave,
                          icon: Icons.check_rounded,
                          loading: _submitting,
                          onPressed:
                              !busy &&
                                  _reverse == null &&
                                  (_draft()?.isValid ?? false)
                              ? _submit
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _locationPanel(bool busy) {
    final l = context.l10n;
    final search = _search!;
    return SavedLocationsSurface(
      feature: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.savedLocationChoose,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: search,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSearchField(
                  controller: _query,
                  hint: l.savedLocationSearch,
                  enabled: !busy,
                  onChanged: search.search,
                  onClear: _query.text.isEmpty || busy ? null : _clearSearch,
                ),
                if (_query.text.trim().length >= 2)
                  if (search.busy)
                    const LinearProgressIndicator()
                  else if (search.failed)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(l.savedLocationSearchUnavailable),
                    )
                  else if (search.hits.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(l.noPlaceResults),
                    )
                  else ...[
                    for (final hit in search.hits.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.place_outlined),
                        title: Text(hit.name),
                        subtitle: hit.area.isEmpty ? null : Text(hit.area),
                        onTap: busy ? null : () => _useHit(hit),
                      ),
                    if (search.attribution case final attribution?)
                      Text(
                        attribution,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          SavedLocationsSurface(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_point != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _reverse != null
                                ? l.savedLocationResolvingAddress
                                : _address ?? _area ?? l.startingPointSelected,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => _choose(LocationSelectionMethod.map),
                        icon: const Icon(Icons.map_outlined),
                        label: Text(l.savedLocationMapAction),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    ],
                  ),
                ),
                if (MediaQuery.textScalerOf(context).scale(16) < 23)
                  const SavedLocationPreviewArt(),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: busy ? null : () => _choose(LocationSelectionMethod.gps),
            icon: const Icon(Icons.my_location_rounded),
            label: Text(l.currentLocation),
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
          if (_choosing) const LinearProgressIndicator(),
          if (_locationIssue case final issue?)
            Semantics(
              liveRegion: true,
              child: Text(switch (issue) {
                MapLocationIssue.disabled => l.locationDisabled,
                MapLocationIssue.denied ||
                MapLocationIssue.deniedForever => l.locationPermissionDenied,
                MapLocationIssue.unavailable => l.couldNotGetLocation,
              }, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }

  Widget _transportationOptions(bool busy) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: busy
              ? null
              : () => setState(
                  () => _transportationExpanded = !_transportationExpanded,
                ),
          icon: Icon(
            _transportationExpanded ? Icons.expand_less : Icons.expand_more,
          ),
          label: Text(l.transportationLocation),
        ),
        if (_transportationExpanded)
          TransportationModeSelector(
            value: _transportation,
            onChanged: busy
                ? null
                : (mode) => setState(() {
                    _transportation = mode;
                    _transportationChanged = true;
                  }),
          ),
      ],
    );
  }
}
