import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/maps/location_search_provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/client_uuid.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/core/widgets/app_search_field.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_mode_selector.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/location_source_selector.dart';
import '../widgets/saved_location_editor_map.dart';
import '../widgets/saved_locations_design.dart';

class AddEditLocationPage extends StatefulWidget {
  const AddEditLocationPage({
    super.key,
    this.existing,
    this.makeDefault = false,
    this.initialMethod,
    this.initialPoint,
    this.initialType,
    this.expectedSession,
    this.onSetupComplete,
    this.onSignOut,
  });

  final SavedLocation? existing;
  final bool makeDefault;
  final LocationSelectionMethod? initialMethod;
  final LatLng? initialPoint;
  final SavedLocationType? initialType;
  final int? expectedSession;
  final VoidCallback? onSetupComplete;
  final VoidCallback? onSignOut;

  @override
  State<AddEditLocationPage> createState() => _AddEditLocationPageState();
}

class _AddEditLocationPageState extends State<AddEditLocationPage> {
  final _query = TextEditingController();
  final _name = TextEditingController();
  final _map = YallaMapController();
  final _mapKey = GlobalKey();
  final _addressCache = <(LatLng, String), (LocationHit, DateTime)>{};
  late final _clientId = newClientUuid();
  late final int _session;
  late final LatLng _initialCenter;
  LocationSearchProvider? _search;
  Completer<void>? _reverse;
  Timer? _reverseDebounce;
  SavedLocationType? _type;
  TransportationMode? _transportation;
  bool _transportationChanged = false;
  late SavedLocationPrivacy _privacy;
  late final Set<String> _exactGroups;
  LatLng? _point;
  String? _address;
  String? _area;
  String? _placeId;
  MapLocationIssue? _locationIssue;
  late bool _setAsDefault = widget.makeDefault;
  bool _choosing = false;
  bool _submitting = false;
  bool _deleting = false;
  bool _confirmingDiscard = false;
  bool _started = false;
  bool _edited = false;
  bool _mapInteracted = false;
  bool _manuallyNamed = false;
  bool _nameEdited = false;
  bool _saveAttempted = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _session =
        widget.expectedSession ??
        context.read<SavedLocationsProvider>().session;
    _type = existing?.type ?? widget.initialType;
    _name.text = existing?.name ?? '';
    _manuallyNamed = existing != null;
    _transportation = existing?.preferredTransportationMode;
    _privacy = existing?.privacyMode ?? SavedLocationPrivacy.approximate;
    _exactGroups = {
      for (final permission in existing?.groupPermissions ?? const [])
        if (permission.privacyMode == SavedLocationPrivacy.authorizedExact)
          permission.groupId,
    };
    _placeId = existing?.placeId;
    _address = existing?.address;
    _area = existing?.approximateArea;
    _point = existing == null
        ? widget.initialPoint
        : LatLng(existing.latitude, existing.longitude);
    _initialCenter = _point ?? cairoMapCenter;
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
      if (!_manuallyNamed) _name.text = _automaticName(_type);
    }
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_active) return;
      final provider = context.read<SavedLocationsProvider>();
      if (!provider.hasLoaded && !provider.isLoading)
        unawaited(provider.refresh());
      if (_privacy == SavedLocationPrivacy.authorizedExact) _loadGroups();
      if (widget.initialMethod == LocationSelectionMethod.gps) {
        unawaited(_chooseGps());
      } else {
        if (_mapKey.currentContext case final mapContext?
            when widget.initialMethod == LocationSelectionMethod.map) {
          unawaited(Scrollable.ensureVisible(mapContext));
        }
        if (widget.initialPoint case final point?
            when widget.existing == null) {
          _resolve(point);
        } else if (_point == null) {
          unawaited(_focusAuthorizedPosition());
        }
      }
    });
  }

  bool get _active =>
      context.read<SavedLocationsProvider>().matchesSession(_session);
  bool get _requiredSetup => widget.onSetupComplete != null;
  bool get _locked => _submitting || _deleting;
  String _automaticName(SavedLocationType? type) =>
      type == null || type == SavedLocationType.custom
      ? ''
      : type.label(context.l10n);

  bool _isFirst(SavedLocationsProvider provider) =>
      widget.existing == null &&
      provider.hasLoaded &&
      provider.locations.isEmpty &&
      provider.pending.isEmpty;

  bool _isCurrentDefault(SavedLocationsProvider provider) =>
      widget.existing != null &&
      (provider.defaultLocation?.matches(
            StartingLocationSource.savedLocation,
            widget.existing!.id,
          ) ??
          false);

  void _selectType(SavedLocationType type) {
    if (_type == type) return;
    setState(() {
      _edited = true;
      _type = type;
      if (!_manuallyNamed) _name.text = _automaticName(type);
    });
  }

  void _loadGroups() {
    final groups = context.read<GroupsProvider?>();
    if (groups != null && !groups.hasLoaded && !groups.isLoading) {
      unawaited(groups.loadGroups());
    }
  }

  void _cancelReverse() {
    _reverseDebounce?.cancel();
    _reverse?.complete();
    _reverse = null;
  }

  @override
  void dispose() {
    _cancelReverse();
    _search?.dispose();
    _map.dispose();
    _query.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _focusAuthorizedPosition() async {
    const location = MapLocation();
    final result = await location.locate(requestPermission: false);
    final point = result.point ?? (await location.previous())?.point;
    if (!mounted || !_active || _edited || _choosing || _point != null) return;
    if (point != null && !_mapInteracted) _map.focus(point);
  }

  Future<void> _chooseGps() async {
    if (_choosing || _locked || !_active) return;
    _clearSearch();
    FocusScope.of(context).unfocus();
    setState(() {
      _choosing = true;
      _locationIssue = null;
    });
    final result = await const MapLocation().locate(requestPermission: true);
    if (!mounted || !_active) return;
    setState(() {
      _choosing = false;
      _locationIssue = result.issue;
    });
    if (result.point case final point?) {
      _map.focus(point);
      _selectPoint(point);
    }
  }

  void _selectPoint(LatLng input, {LocationHit? hit}) {
    if (!_active || _locked || _choosing) return;
    final point = input.longitude.abs() <= 180
        ? input
        : LatLng(input.latitude, (input.longitude + 180) % 360 - 180);
    if (point == _point && hit == null && _address != null) return;
    _cancelReverse();
    setState(() {
      _edited = true;
      if (_point != point) _placeId = null;
      _point = point;
      _address = null;
      _area = null;
      _locationIssue = null;
      if (hit != null) {
        _placeId = hit.catalogPlaceId ?? _placeId;
        _applyAddress(hit);
      }
    });
    if (hit == null) _resolve(point);
  }

  void _applyAddress(LocationHit hit) {
    final name = hit.name.trim();
    final area = hit.area.trim();
    final combined =
        area.isEmpty || name.toLowerCase().contains(area.toLowerCase())
        ? name
        : '$name, $area';
    _address =
        hit.address ??
        (combined.isEmpty ? null : combined.characters.take(500).toString());
    _area = area.isEmpty ? null : area.characters.take(50).toString();
  }

  void _resolve(LatLng point) {
    _cancelReverse();
    final language = context.l10n.locale.languageCode;
    final key = (point, language);
    if (_addressCache[key] case (final hit, final expiration)
        when expiration.isAfter(DateTime.now())) {
      setState(() => _applyAddress(hit));
      return;
    }
    final repository = context.read<LocationRepository>();
    final request = Completer<void>();
    setState(() => _reverse = request);
    _reverseDebounce = Timer(const Duration(milliseconds: 325), () async {
      try {
        final lookup = await repository
            .reverseGeocode(
              latitude: point.latitude,
              longitude: point.longitude,
              language: language,
              cancelled: request.future,
            )
            .timeout(const Duration(seconds: 5));
        if (!mounted || !_active || _reverse != request) return;
        if (lookup.hits.firstOrNull case final hit?) {
          _applyAddress(hit);
          if (lookup.cacheSeconds > 0) {
            if (_addressCache.length >= 24)
              _addressCache.remove(_addressCache.keys.first);
            _addressCache[key] = (
              hit,
              DateTime.now().add(Duration(seconds: lookup.cacheSeconds)),
            );
          }
        }
      } on Object {
        // Valid coordinates remain usable when address lookup is unavailable.
      } finally {
        if (mounted && identical(_reverse, request)) setState(_cancelReverse);
      }
    });
  }

  void _clearSearch() {
    _query.clear();
    _search?.search('');
  }

  void _useHit(LocationHit hit) {
    if (!_active) return;
    _clearSearch();
    FocusScope.of(context).unfocus();
    final point = LatLng(hit.latitude, hit.longitude);
    _map.focus(point);
    _selectPoint(point, hit: hit);
  }

  SavedLocationDraft? _draft(SavedLocationsProvider provider) {
    final point = _point;
    final type = _type;
    if (point == null || type == null) return null;
    final existing = widget.existing;
    return SavedLocationDraft(
      name: _name.text.trim(),
      type: type,
      latitude: point.latitude,
      longitude: point.longitude,
      approximateArea: _area,
      address: _address,
      placeId: _placeId,
      preferredTransportationMode: _transportationChanged
          ? _transportation
          : existing?.preferredTransportationMode,
      clearTransportationPreference:
          _transportationChanged && _transportation == null,
      privacyMode: _privacy,
      groupPermissions: [
        if (_privacy == SavedLocationPrivacy.authorizedExact)
          for (final groupId in _exactGroups)
            SavedLocationGroupPermission(
              groupId: groupId,
              privacyMode: SavedLocationPrivacy.authorizedExact,
            ),
      ],
      setAsDefault: _requiredSetup || _setAsDefault || _isFirst(provider),
      clientId: existing == null ? _clientId : null,
      clientEditId: existing == null ? null : _clientId,
      baseUpdatedAt: existing?.updatedAt,
    );
  }

  Future<void> _submit() async {
    final provider = context.read<SavedLocationsProvider>();
    final draft = _draft(provider);
    if (_locked || _choosing || !_active || draft == null || !draft.isValid)
      return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _saveAttempted = true;
    });
    final saved = await provider.save(
      draft,
      id: widget.existing?.id,
      queueOffline: !_requiredSetup,
    );
    if (!mounted || !_active) return;
    if (saved && widget.onSetupComplete != null) {
      widget.onSetupComplete!();
    } else if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _submitting = false);
    }
  }

  Future<void> _delete(SavedLocationsProvider provider) async {
    final existing = widget.existing;
    if (existing == null || _locked || !_active) return;
    final l = context.l10n;
    final confirmed = await AppAlert.confirm(
      title: l.savedLocationDelete,
      message: !_isCurrentDefault(provider)
          ? l.savedLocationDeletePrompt
          : provider.locations.length > 1
          ? l.savedLocationDeleteWithReplacement
          : l.savedLocationDeleteLast,
      confirmText: l.savedLocationDelete,
      cancelText: l.cancel,
      destructive: true,
    );
    if (!mounted || !confirmed || !_active || _locked) return;
    setState(() {
      _deleting = true;
      _saveAttempted = true;
    });
    final deleted = await provider.delete(existing.id);
    if (!mounted || !_active) return;
    if (deleted) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _deleting = false);
    }
  }

  Future<void> _discard() async {
    if (_confirmingDiscard || _locked) return;
    _confirmingDiscard = true;
    final l = context.l10n;
    final confirmed = await AppAlert.confirm(
      title: l.creationDiscardTitle,
      message: l.savedLocationDiscardPrompt,
      confirmText: l.creationDiscard,
      cancelText: l.cancel,
      destructive: true,
    );
    if (!mounted) return;
    _confirmingDiscard = false;
    if (confirmed) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = context.watch<SavedLocationsProvider>();
    final groups = _privacy == SavedLocationPrivacy.authorizedExact
        ? context.watch<GroupsProvider?>()
        : null;
    final busy = _locked || _choosing || provider.isBusy;
    final first = _requiredSetup || _isFirst(provider);
    final currentDefault = _isCurrentDefault(provider);
    final isEditing = widget.existing != null;
    final canSave = !busy && (_draft(provider)?.isValid ?? false);
    return PopScope<bool>(
      canPop: !_requiredSetup && !_locked && (!_edited || !_active),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_requiredSetup && _edited && !_locked)
          unawaited(_discard());
      },
      child: SavedLocationsScaffold(
        title: _requiredSetup
            ? l.savedLocationSetUpFirst
            : isEditing
            ? l.savedLocationEdit
            : l.savedLocationAdd,
        body: !_active
            ? AppEmptyState(message: l.dataLoadFailed)
            : ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: Responsive.pagePadding(),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: Responsive.contentMaxWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (provider.readFailure is NetworkFailure)
                            const AppOfflineIndicator(isOffline: true),
                          Text(
                            l.savedLocationQuickTypes,
                            style: context.texts.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          SavedLocationTypeGrid(
                            selected: _type,
                            onSelect: busy ? null : _selectType,
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _name,
                            enabled: !busy,
                            maxLength: 100,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => setState(() {
                              _edited = true;
                              _manuallyNamed = true;
                              _nameEdited = true;
                            }),
                            decoration: InputDecoration(
                              labelText: l.savedLocationName,
                              hintText: l.savedLocationNameHint,
                              prefixIcon: const Icon(Icons.edit_outlined),
                              counterText: '',
                              errorText:
                                  _nameEdited && _name.text.trim().isEmpty
                                  ? l.savedLocationNameRequired
                                  : null,
                              suffixIcon: _name.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: MaterialLocalizations.of(context)
                                          .deleteButtonTooltip,
                                      onPressed: busy
                                          ? null
                                          : () => setState(() {
                                              _name.clear();
                                              _edited = true;
                                              _manuallyNamed = true;
                                              _nameEdited = true;
                                            }),
                                      icon: const Icon(Icons.close_rounded),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _mapAndSearch(busy),
                          const SizedBox(height: 10),
                          _selectedLocation(),
                          const SizedBox(height: 4),
                          OutlinedButton.icon(
                            onPressed: busy ? null : _chooseGps,
                            icon: const Icon(Icons.my_location_rounded),
                            label: Text(l.savedLocationUseGps),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                          ),
                          if (_choosing) const LinearProgressIndicator(),
                          if (_locationIssue case final issue?)
                            _gpsFeedback(issue),
                          const SizedBox(height: 14),
                          SavedLocationsSurface(
                            padding: EdgeInsets.zero,
                            child: SwitchListTile(
                              secondary: const SavedLocationGlyph(
                                Icons.star_border_rounded,
                              ),
                              title: Text(l.savedLocationDefaultSwitch),
                              subtitle: Text(
                                first
                                    ? l.savedLocationFirstDefault
                                    : l.savedLocationAutomaticallyUsed,
                              ),
                              value: first || currentDefault || _setAsDefault,
                              onChanged: busy || first || currentDefault
                                  ? null
                                  : (enabled) {
                                      setState(() {
                                        _edited = true;
                                        _setAsDefault = enabled;
                                      });
                                    },
                            ),
                          ),
                          const SizedBox(height: 12),
                          SavedLocationsSurface(
                            padding: EdgeInsets.zero,
                            child: ExpansionTile(
                              leading: const SavedLocationGlyph(
                                Icons.tune_rounded,
                              ),
                              title: Text(l.savedLocationAdvanced),
                              childrenPadding:
                                  const EdgeInsetsDirectional.fromSTEB(
                                    12,
                                    0,
                                    12,
                                    12,
                                  ),
                              children: [
                                _transportationOptions(busy),
                                const SizedBox(height: 10),
                                _privacyOptions(busy, groups),
                              ],
                            ),
                          ),
                          if (provider.writeFailure case final failure?
                              when _saveAttempted)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  FailureMessageMapper.localize(failure, l),
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          SavedLocationsAction(
                            label: isEditing
                                ? l.saveChanges
                                : l.savedLocationSave,
                            icon: Icons.check_rounded,
                            loading: _submitting,
                            onPressed: canSave ? _submit : null,
                          ),
                          if (widget.onSignOut != null)
                            TextButton(
                              onPressed: busy ? null : widget.onSignOut,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              child: Text(l.logOut),
                            ),
                          if (isEditing)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(context)
                                    .colorScheme
                                    .error,
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: busy ? null : () => _delete(provider),
                              icon: const Icon(Icons.delete_outline_rounded),
                              label: Text(l.savedLocationDelete),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _mapAndSearch(bool busy) {
    final l = context.l10n;
    final search = _search!;
    final height = (MediaQuery.sizeOf(context).height * .38)
        .clamp(250.0, 360.0)
        .toDouble();
    final map = SizedBox(
      key: _mapKey,
      height: height,
      child: SavedLocationEditorMap(
        controller: _map,
        initialCenter: _initialCenter,
        point: _point,
        icon: _type?.icon ?? Icons.place_rounded,
        enabled: !busy,
        onSelected: _selectPoint,
        onMapMoved: () => _mapInteracted = true,
        onGps: busy ? null : _chooseGps,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: search,
          builder: (context, _) => AppSearchField(
            controller: _query,
            hint: l.savedLocationSearch,
            enabled: !busy,
            onChanged: search.search,
            onClear: _query.text.isEmpty || busy ? null : _clearSearch,
          ),
        ),
        const SizedBox(height: 8),
        Stack(
          children: [
            map,
            ListenableBuilder(
              listenable: search,
              builder: (context, _) {
                if (_query.text.trim().length < 2)
                  return const SizedBox.shrink();
                return PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  child: SavedLocationsSurface(
                    padding: EdgeInsets.zero,
                    child: search.busy
                        ? const LinearProgressIndicator()
                        : search.failed || search.hits.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              search.failed
                                  ? l.savedLocationSearchUnavailable
                                  : l.noPlaceResults,
                            ),
                          )
                        : ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: height * .82,
                            ),
                            child: ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              shrinkWrap: true,
                              children: [
                                for (final hit in search.hits.take(5))
                                  ListTile(
                                    leading: const Icon(Icons.place_outlined),
                                    title: Text(hit.name),
                                    subtitle: hit.area.isEmpty
                                        ? null
                                        : Text(hit.area),
                                    onTap: busy ? null : () => _useHit(hit),
                                  ),
                                if (search.attribution case final attribution?)
                                  Padding(
                                    padding:
                                        const EdgeInsetsDirectional.fromSTEB(
                                          16,
                                          0,
                                          16,
                                          8,
                                        ),
                                    child: Text(
                                      attribution,
                                      style: context.texts.labelSmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(l.savedLocationSelectionHint, style: context.texts.bodySmall),
      ],
    );
  }

  Widget? _searchSubtitle(LocationHit hit) {
    final details = {
      hit.address ?? hit.area,
      if (hit.governorate case final governorate?) governorate,
    }.where((value) => value.isNotEmpty);
    return details.isEmpty ? null : Text(details.join(', '));
  }

  Widget _selectedLocation() {
    final l = context.l10n;
    return SavedLocationsSurface(
      feature: true,
      padding: EdgeInsets.zero,
      child: Semantics(
        liveRegion: true,
        child: ListTile(
          leading: const SavedLocationGlyph(Icons.place_outlined),
          title: Text(
            _point == null
                ? l.savedLocationNoSelection
                : l.savedLocationLocationSelected,
          ),
          subtitle: _point == null
              ? null
              : Text(
                  _reverse != null
                      ? l.savedLocationResolvingAddress
                      : _address ?? _area ?? l.savedLocationAddressUnavailable,
                ),
        ),
      ),
    );
  }

  Widget _gpsFeedback(MapLocationIssue issue) {
    final l = context.l10n;
    final message = switch (issue) {
      MapLocationIssue.disabled => l.locationDisabled,
      MapLocationIssue.denied => l.locationPermissionDenied,
      MapLocationIssue.deniedForever => l.savedLocationPermissionSettings,
      MapLocationIssue.unavailable => l.couldNotGetLocation,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (issue == MapLocationIssue.deniedForever)
            TextButton(
              onPressed: Geolocator.openAppSettings,
              child: Text(l.openAppSettings),
            ),
          if (issue == MapLocationIssue.disabled)
            TextButton(
              onPressed: Geolocator.openLocationSettings,
              child: Text(l.openAppSettings),
            ),
        ],
      ),
    );
  }

  Widget _transportationOptions(bool busy) {
    final l = context.l10n;
    return SavedLocationsSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_car_outlined,
                color: context.palette.brandStrong,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.transportationLocation,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TransportationModeSelector(
            value: _transportation,
            onChanged: busy
                ? null
                : (mode) => setState(() {
                    _transportation = mode;
                    _transportationChanged = true;
                    _edited = true;
                  }),
          ),
          const SizedBox(height: 6),
          Text(
            l.transportationLocationHint,
            style: TextStyle(
              color: context.palette.textMuted,
              fontSize: Responsive.fontSm,
            ),
          ),
        ],
      ),
    );
  }

  Widget _privacyOptions(bool busy, GroupsProvider? groups) {
    final l = context.l10n;
    return SavedLocationsSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                color: context.palette.brandStrong,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.savedLocationPrivacyTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final mode in SavedLocationPrivacy.values)
                ChoiceChip(
                  avatar: Icon(mode.icon, size: 18),
                  label: Text(mode.label(l)),
                  selected: _privacy == mode,
                  onSelected: busy
                      ? null
                      : (_) {
                          setState(() {
                            _edited = true;
                            _privacy = mode;
                          });
                          if (mode == SavedLocationPrivacy.authorizedExact)
                            _loadGroups();
                        },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _privacy.description(l),
            style: TextStyle(
              color: context.palette.textSecondary,
              fontSize: Responsive.fontSm,
            ),
          ),
          if (_privacy == SavedLocationPrivacy.authorizedExact) ...[
            const SizedBox(height: 10),
            Text(
              l.savedLocationPrivacyGroups,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            if (groups?.isLoading == true && groups!.groups.isEmpty)
              const LinearProgressIndicator()
            else if ((groups?.groups.isEmpty ?? true))
              Text(
                l.savedLocationPrivacyNoGroups,
                style: TextStyle(color: context.palette.textMuted),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final group in groups!.groups)
                    FilterChip(
                      label: Text(group.name),
                      selected: _exactGroups.contains(group.id),
                      onSelected: busy
                          ? null
                          : (selected) => setState(() {
                              _edited = true;
                              if (selected) {
                                _exactGroups.add(group.id);
                              } else {
                                _exactGroups.remove(group.id);
                              }
                            }),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
