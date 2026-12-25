import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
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
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/location_source_selector.dart';
import '../widgets/saved_locations_design.dart';

import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_address_picker.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_selected_address.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_gps_feedback.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_transportation_options.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_privacy_options.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_name_field.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_default_option.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_editor_actions.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_location_address_provider.dart';

class AddEditLocationPage extends StatefulWidget {
  const AddEditLocationPage({
    super.key,
    this.existing,
    this.makeDefault = false,
    this.initialMethod,
    this.initialPoint,
    this.initialType,
    this.expectedSession,
    this.setupClientId,
    this.onSetupComplete,
    this.onSignOut,
  });

  final SavedLocation? existing;
  final bool makeDefault;
  final LocationSelectionMethod? initialMethod;
  final LatLng? initialPoint;
  final SavedLocationType? initialType;
  final int? expectedSession;
  final String? setupClientId;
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
  late final SavedLocationAddressProvider _addressLookup;
  late final _clientId = widget.setupClientId ?? newClientUuid();
  late final int _session;
  late final LatLng _initialCenter;
  LocationSearchProvider? _search;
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
    _addressLookup = SavedLocationAddressProvider(
      context.read<LocationRepository>(),
    );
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
      if (!_requiredSetup && !provider.hasLoaded && !provider.isLoading) {
        unawaited(provider.refresh());
      }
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

  @override
  void dispose() {
    _addressLookup.cancel();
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
    _addressLookup.cancel();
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
    _addressLookup.resolve(
      point,
      language: context.l10n.locale.languageCode,
      isActive: () => mounted && _active,
      onHit: (hit) {
        if (mounted) setState(() => _applyAddress(hit));
      },
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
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

  SavedLocationDraft? _draft() {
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
      setAsDefault: !_requiredSetup && _setAsDefault,
      clientId: existing == null ? _clientId : null,
      clientEditId: existing == null ? null : _clientId,
      baseUpdatedAt: existing?.updatedAt,
    );
  }

  Future<void> _submit() async {
    final provider = context.read<SavedLocationsProvider>();
    final draft = _draft();
    if (_locked || _choosing || !_active || draft == null || !draft.isValid) {
      return;
    }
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
    final canSave = !busy && (_draft()?.isValid ?? false);
    return PopScope<bool>(
      canPop: !_requiredSetup && !_locked && (!_edited || !_active),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_requiredSetup && _edited && !_locked) {
          unawaited(_discard());
        }
      },
      child: SavedLocationsScaffold(
        automaticallyImplyLeading: !_requiredSetup,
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
                          SavedLocationNameField(
                            controller: _name,
                            busy: busy,
                            edited: _nameEdited,
                            onChanged: (_) => setState(() {
                              _edited = true;
                              _manuallyNamed = true;
                              _nameEdited = true;
                            }),
                            onClear: () => setState(() {
                              _name.clear();
                              _edited = true;
                              _manuallyNamed = true;
                              _nameEdited = true;
                            }),
                          ),
                          const SizedBox(height: 12),
                          SavedLocationAddressPicker(
                            busy: busy,
                            search: _search!,
                            mapKey: _mapKey,
                            mapController: _map,
                            initialCenter: _initialCenter,
                            point: _point,
                            pinIcon: _type?.icon ?? Icons.place_rounded,
                            query: _query,
                            onSelected: _selectPoint,
                            onMapMoved: () => _mapInteracted = true,
                            onGps: _chooseGps,
                            onClear: _clearSearch,
                            onHit: _useHit,
                          ),
                          const SizedBox(height: 10),
                          SavedLocationSelectedAddress(
                            hasPoint: _point != null,
                            resolving: _addressLookup.resolving,
                            address: _address ?? _area,
                          ),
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
                            SavedLocationGpsFeedback(issue: issue),
                          const SizedBox(height: 14),
                          SavedLocationDefaultOption(
                            first: first,
                            currentDefault: currentDefault,
                            selected: _setAsDefault,
                            onChanged: busy
                                ? null
                                : (enabled) => setState(() {
                                    _edited = true;
                                    _setAsDefault = enabled;
                                  }),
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
                                SavedLocationTransportationOptions(
                                  mode: _transportation,
                                  onChanged: busy
                                      ? null
                                      : (mode) => setState(() {
                                          _transportation = mode;
                                          _transportationChanged = true;
                                          _edited = true;
                                        }),
                                ),
                                const SizedBox(height: 10),
                                SavedLocationPrivacyOptions(
                                  busy: busy,
                                  groups: groups,
                                  privacy: _privacy,
                                  exactGroups: _exactGroups,
                                  onPrivacyChanged: (mode) {
                                    setState(() {
                                      _edited = true;
                                      _privacy = mode;
                                    });
                                    if (mode ==
                                        SavedLocationPrivacy.authorizedExact) {
                                      _loadGroups();
                                    }
                                  },
                                  onGroupChanged: (id, selected) =>
                                      setState(() {
                                        _edited = true;
                                        if (selected) {
                                          _exactGroups.add(id);
                                        } else {
                                          _exactGroups.remove(id);
                                        }
                                      }),
                                ),
                              ],
                            ),
                          ),
                          SavedLocationEditorActions(
                            failure: provider.writeFailure,
                            showFailure: _saveAttempted,
                            isEditing: isEditing,
                            completingSetup: _requiredSetup,
                            saving: _submitting,
                            onSave: canSave ? _submit : null,
                            onDelete: busy ? null : () => _delete(provider),
                            onSignOut: busy ? null : widget.onSignOut,
                            showSignOut: widget.onSignOut != null,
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
}
