import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/utils/client_uuid.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../providers/first_location_selection.dart';
import '../providers/saved_locations_provider.dart';
import '../widgets/first_location_content.dart';
import '../widgets/first_location_fields.dart';
import '../widgets/first_location_search.dart';
import '../widgets/saved_location_gps_feedback.dart';

class FirstLocationPage extends StatefulWidget {
  const FirstLocationPage({
    super.key,
    required String this.setupClientId,
    required VoidCallback this.onSignOut,
  }) : expectedSession = null,
       initialPoint = null,
       initialType = null,
       startGps = false,
       makeDefault = false,
       existing = null;

  const FirstLocationPage.add({
    super.key,
    this.expectedSession,
    this.initialPoint,
    this.initialType,
    this.startGps = false,
    this.makeDefault = false,
  }) : setupClientId = null,
       onSignOut = null,
       existing = null;

  const FirstLocationPage.edit({
    super.key,
    required SavedLocation this.existing,
    this.expectedSession,
  }) : setupClientId = null,
       onSignOut = null,
       initialPoint = null,
       initialType = null,
       startGps = false,
       makeDefault = false;

  final String? setupClientId;
  final VoidCallback? onSignOut;
  final int? expectedSession;
  final LatLng? initialPoint;
  final SavedLocationType? initialType;
  final bool startGps;
  final bool makeDefault;
  final SavedLocation? existing;
  bool get onboarding => setupClientId != null;
  bool get isEditing => existing != null;

  @override
  State<FirstLocationPage> createState() => _FirstLocationPageState();
}

class _FirstLocationPageState extends State<FirstLocationPage> {
  final _map = YallaMapController();
  final _name = TextEditingController();
  late final FirstLocationSelection _selection;
  late final int _session;
  SavedLocationType _type = SavedLocationType.home;
  bool _manual = false, _edited = false, _saving = false, _deleting = false;
  String? _language;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _type = existing?.type ?? widget.initialType ?? SavedLocationType.home;
    _session =
        widget.expectedSession ??
        context.read<SavedLocationsProvider>().session;
    _selection = FirstLocationSelection(context.read<LocationRepository>());
    if (existing != null) {
      _name.text = existing.name;
      _manual = true;
      _selection.seed(
        point: LatLng(existing.latitude, existing.longitude),
        address: existing.address,
        area: existing.approximateArea,
        placeId: existing.placeId,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_active) return;
      if (existing != null) {
        _map.focus(LatLng(existing.latitude, existing.longitude), zoom: 16);
      } else if (widget.initialPoint case final point?) {
        _tap(point);
      } else if (widget.startGps) {
        unawaited(_gps());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = context.l10n;
    if (_language == l.locale.languageCode) return;
    _language = _selection.language = l.locale.languageCode;
    if (!_manual) _name.text = _type.setupLabel(l);
  }

  @override
  void dispose() {
    _selection.dispose();
    _map.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _active =>
      mounted &&
      context.read<SavedLocationsProvider>().matchesSession(_session);

  void _choose(SavedLocationType type) {
    setState(() {
      _type = type;
      if (!_manual || _name.text.trim().isEmpty) {
        _manual = false;
        _name.text = type.setupLabel(context.l10n);
      }
    });
  }

  void _tap(LatLng target) {
    FocusScope.of(context).unfocus();
    _selection.select(target);
    if (_selection.point case final point?) {
      _map.focus(point, zoom: _map.camera.position?.zoom ?? 16);
    }
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    final hit = await FirstLocationSearch.show(context);
    if (!_active || hit == null || _saving) return;
    if (hit.regionBounds case final bounds?) {
      _map.fit(bounds, padding: const EdgeInsets.all(32));
      return;
    }
    _selection.select(LatLng(hit.latitude, hit.longitude), hit: hit);
    if (_selection.point case final point?) _map.focus(point);
  }

  Future<void> _gps() async {
    FocusScope.of(context).unfocus();
    final target = await _selection.locate();
    if (!mounted || !_active) return;
    if (target != null) {
      _map.focus(target);
    } else if (_selection.issue case final issue?) {
      await AppBottomSheet.show<void>(
        context: context,
        builder: (_) => SavedLocationGpsFeedback(issue: issue),
      );
    } else if (_selection.timedOut) {
      _error(context.l10n.setupGpsTimeout);
    }
  }

  void _error(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  late final _clientId = widget.setupClientId ?? newClientUuid();
  SavedLocationDraft? _draft() {
    final existing = widget.existing;
    return _selection.draft(
      _name.text,
      _type,
      _clientId,
      onboarding: widget.onboarding,
      makeDefault: widget.makeDefault,
      isEditing: widget.isEditing,
      privacyMode: existing?.privacyMode,
      groupPermissions: existing?.groupPermissions,
      baseUpdatedAt: existing?.updatedAt,
    );
  }

  bool _confirming = false;
  Future<void> _close() async {
    if (widget.onboarding || _saving || _deleting || _confirming) return;
    final hasDirtyChange =
        _edited || (!widget.isEditing && _selection.point != null);
    if (hasDirtyChange) {
      final l = context.l10n;
      _confirming = true;
      final confirmed = await AppAlert.confirm(
        title: l.creationDiscardTitle,
        message: l.savedLocationDiscardPrompt,
        confirmText: l.creationDiscard,
        cancelText: l.cancel,
        destructive: true,
      );
      _confirming = false;
      if (!mounted || !confirmed) return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null || _saving || _deleting || !_active) return;
    final provider = context.read<SavedLocationsProvider>();
    final l = context.l10n;
    final isCurrentDefault =
        provider.defaultLocation?.matches(
          StartingLocationSource.savedLocation,
          existing.id,
        ) ??
        false;
    final confirmed = await AppAlert.confirm(
      title: l.savedLocationDelete,
      message: !isCurrentDefault
          ? l.savedLocationDeletePrompt
          : provider.locations.length > 1
          ? l.savedLocationDeleteWithReplacement
          : l.savedLocationDeleteLast,
      confirmText: l.savedLocationDelete,
      cancelText: l.cancel,
      destructive: true,
    );
    if (!mounted || !confirmed || !_active || _saving || _deleting) return;
    setState(() => _deleting = true);
    final deleted = await provider.delete(existing.id);
    if (!mounted || !_active) return;
    if (deleted) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _deleting = false);
    if (provider.writeFailure case final failure?) {
      _error(FailureMessageMapper.localize(failure, context.l10n));
    }
  }

  Future<void> _save() async {
    final provider = context.read<SavedLocationsProvider>();
    final draft = _draft();
    if (!_active ||
        provider.isBusy ||
        _saving ||
        _deleting ||
        draft == null ||
        !draft.isValid) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    // The account gate alone advances to MainShell after a confirmed default.
    final saved = await provider.save(
      draft,
      id: widget.existing?.id,
      queueOffline:
          !widget.onboarding && !widget.makeDefault && !widget.isEditing,
    );
    if (!mounted || !_active) return;
    if (saved && !widget.onboarding) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _saving = false);
    if (provider.writeFailure case final failure? when !saved) {
      _error(FailureMessageMapper.localize(failure, context.l10n));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked =
        context.select(
          (SavedLocationsProvider p) => p.isBusy || !p.matchesSession(_session),
        ) ||
        _saving ||
        _deleting;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: Theme(
        data: AppPalette.discoverTheme(Theme.of(context)),
        child: ListenableBuilder(
          listenable: _selection,
          builder: (context, _) => Scaffold(
            backgroundColor: context.palette.background,
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1050),
                  child: LayoutBuilder(
                    builder: (context, size) => FirstLocationContent(
                      size: size,
                      onboarding: widget.onboarding,
                      makeDefault: widget.makeDefault,
                      isEditing: widget.isEditing,
                      locked: locked,
                      saving: _saving,
                      deleting: _deleting,
                      canSave: !locked && (_draft()?.isValid ?? false),
                      edited: _edited,
                      type: _type,
                      nameController: _name,
                      mapController: _map,
                      selection: _selection,
                      onClose: _close,
                      onSelectType: (type) {
                        _edited = true;
                        _choose(type);
                      },
                      onNameChanged: (_) => setState(() {
                        _manual = _edited = true;
                      }),
                      onClearName: () => setState(() {
                        _name.clear();
                        _manual = _edited = true;
                      }),
                      onSearch: _search,
                      onMapTap: (point) {
                        _edited = true;
                        _tap(point);
                      },
                      onGps: () {
                        _edited = true;
                        unawaited(_gps());
                      },
                      onSave: _save,
                      onDelete: widget.isEditing ? _delete : null,
                      onSignOut: widget.onSignOut,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
