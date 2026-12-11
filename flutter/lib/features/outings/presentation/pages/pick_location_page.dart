import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_camera_manager.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/location_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_map.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_map_center_pin.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_search_overlay.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_picker_dock.dart';

class PickLocationPage extends StatelessWidget {
  const PickLocationPage({
    super.key,
    required this.catalog,
    this.initial,
    this.placeCatalog,
    this.selected = const [],
    this.onConfirm,
    this.maxSelections = 1,
    this.location = const MapLocation(),
    this.includePersonalLocations = true,
    this.includeGeocodingSearch = false,
  });

  final List<Place> catalog;
  final PlaceCatalogProvider? placeCatalog;
  final Place? initial;
  final List<Place> selected;
  final int maxSelections;
  final ValueChanged<List<Place>>? onConfirm;
  final MapLocation location;
  final bool includePersonalLocations;
  final bool includeGeocodingSearch;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => PickLocationProvider(
      geocoding: context.read<LocationRepository>(),
      location: location,
      catalog: catalog,
      language: context.l10n.locale.languageCode == 'ar' ? 'ar' : 'en',
      initial: initial,
      selected: selected,
      maxSelections: maxSelections,
    ),
    child: _Picker(
      placeCatalog: placeCatalog,
      onConfirm: onConfirm,
      includePersonalLocations: includePersonalLocations,
      includeGeocodingSearch: includeGeocodingSearch,
    ),
  );
}

class _Picker extends StatefulWidget {
  const _Picker({
    this.placeCatalog,
    this.onConfirm,
    required this.includePersonalLocations,
    required this.includeGeocodingSearch,
  });
  final ValueChanged<List<Place>>? onConfirm;
  final PlaceCatalogProvider? placeCatalog;
  final bool includePersonalLocations;
  final bool includeGeocodingSearch;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final _map = widget.placeCatalog?.mapController ?? YallaMapController();
  final _sheet = DraggableScrollableController();
  final _sheetInset = ValueNotifier<double>(0);
  final _searchFocus = FocusNode();
  final _query = TextEditingController();
  void _catalogChanged() {
    if (mounted) {
      setState(() {
        final search = widget.placeCatalog?.filters.search ?? '';
        if (_query.text != search) {
          _query.value = TextEditingValue(
            text: search,
            selection: TextSelection.collapsed(offset: search.length),
          );
        }
      });
    }
  }

  var _collapsed = .4;
  var _height = 0.0;

  PickLocationProvider get _picker => context.read<PickLocationProvider>();

  @override
  void initState() {
    super.initState();
    _query.text = widget.placeCatalog?.filters.search ?? '';
    widget.placeCatalog?.addListener(_catalogChanged);
    _searchFocus.addListener(_onSearchFocus);
    _sheet.addListener(_updateInset);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _updateInset();
      if (_picker.multiple) {
        _fit();
      } else if (_picker.candidate case final place?
          when place.hasCoordinates) {
        _map.focusSelection(
          LatLng(place.latitude!, place.longitude!),
          zoom: 15,
        );
      }
    });
  }

  void _updateInset() {
    _sheetInset.value = _sheet.isAttached ? _sheet.pixels : 0;
    _map.attributionInset.value = _sheetInset.value;
  }

  void _onSearchFocus() {
    if (!_searchFocus.hasFocus && widget.placeCatalog == null) {
      _query.clear();
      _picker.search('');
    }
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateInset();
    });
  }

  void _fit() {
    if (!_picker.multiple) return;
    final points = [
      for (final place in _picker.selected)
        if (place.hasCoordinates) LatLng(place.latitude!, place.longitude!),
    ];
    _map.fit(
      points,
      padding: EdgeInsets.fromLTRB(40, 100, 40, _height * _collapsed + 80),
    );
  }

  void _collapse() {
    FocusScope.of(context).unfocus();
    if (_sheet.isAttached) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _sheet.jumpTo(_collapsed);
      } else {
        unawaited(
          _sheet.animateTo(
            _collapsed,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
  }

  void _pin(LatLng point, {bool focus = false}) {
    if (focus) {
      _collapse();
      _map.focusSelection(point);
    }
    unawaited(_picker.pin(point, context.l10n.customPlace));
  }

  void _choose(Place place) {
    if (widget.placeCatalog == null) _query.clear();
    _collapse();
    _picker.choose(
      place.id.startsWith('private:') ? place.copyWith(id: '') : place,
    );
    if (place.hasCoordinates) {
      _map.focusSelection(LatLng(place.latitude!, place.longitude!));
    }
  }

  Future<void> _locate() async {
    final result = await _picker.locate();
    if (!mounted) return;
    if (result.point case final point?) {
      _pin(point, focus: true);
      return;
    }
    final l10n = context.l10n;
    final message = switch (result.issue) {
      MapLocationIssue.disabled => l10n.locationDisabled,
      MapLocationIssue.denied ||
      MapLocationIssue.deniedForever => l10n.locationPermissionDenied,
      MapLocationIssue.unavailable => l10n.couldNotGetLocation,
      null => null,
    };
    if (message == null) return;
    final settings = switch (result.issue) {
      MapLocationIssue.disabled => Geolocator.openLocationSettings,
      MapLocationIssue.deniedForever => Geolocator.openAppSettings,
      _ => null,
    };
    AppSnackBar.showError(
      message,
      actionLabel: settings == null ? null : l10n.openAppSettings,
      onAction: settings == null ? null : () => unawaited(settings()),
    );
  }

  void _confirm() {
    final picker = _picker;
    if (picker.multiple) {
      _finish(picker.selected);
    } else if (picker.canUseCandidate) {
      _finish([picker.candidate!]);
    }
  }

  void _finish(List<Place> places) {
    if (widget.onConfirm case final confirm?) {
      confirm(places);
    } else {
      Navigator.of(context).pop(places);
    }
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_onSearchFocus);
    _searchFocus.dispose();
    widget.placeCatalog?.removeListener(_catalogChanged);
    _query.dispose();
    _sheet.dispose();
    _sheetInset.dispose();
    if (widget.placeCatalog == null) _map.dispose();
    if (widget.onConfirm == null) widget.placeCatalog?.clearBounds();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picker = _picker;
    final initial = picker.candidate ?? picker.selected.firstOrNull;
    // The first map viewport is fixed for the route. Camera changes use the controller.
    final center = _initialCenter ??= initial?.hasCoordinates == true
        ? LatLng(initial!.latitude!, initial.longitude!)
        : cairoMapCenter;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final searching = _searchFocus.hasFocus;
    final embedded = widget.onConfirm != null;
    final mapBody = LayoutBuilder(
      builder: (context, constraints) {
        if (_height != constraints.maxHeight) {
          _height = constraints.maxHeight;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _updateInset();
          });
        }
        _collapsed = (242 / _height).clamp(.34, embedded ? .58 : .69);
        return Stack(
          fit: StackFit.expand,
          children: [
            OutingLocationMap(
              mapController: _map,
              center: center,
              selectionBottom: _height * _collapsed,
              searching: searching,
              catalog: widget.placeCatalog,
              showPersonalLocations: widget.includePersonalLocations,
              onPin: (point) => _pin(point, focus: true),
              onIdle: _pin,
              onChoose: _choose,
            ),
            if (!searching)
              OutingMapCenterPin(
                selectionBottom: _height * _collapsed,
                reducedMotion: reducedMotion,
              ),
            if (!searching)
              OutingLocationPickerDock(
                sheet: _sheet,
                collapsed: _collapsed,
                onConfirm: _confirm,
                embedded: embedded,
                onUseCenter: () => _pin(_map.selectionPoint),
                onAdd: () {
                  if (picker.add()) {
                    _collapse();
                    _fit();
                  }
                },
                onRemove: (index) {
                  picker.remove(index);
                  _collapse();
                  _fit();
                },
                onChoose: _choose,
              ),
            OutingLocationSearchOverlay(
              query: _query,
              searchFocus: _searchFocus,
              onSearch: (value) {
                picker.search(value);
                widget.placeCatalog?.update(
                  widget.placeCatalog!.filters.copyWith(search: value),
                  debounce: true,
                );
              },
              onLocate: _locate,
              onChoose: _choose,
              embedded: embedded,
              searching: searching,
              catalog: widget.placeCatalog,
              includeGeocodingSearch: widget.includeGeocodingSearch,
            ),
          ],
        );
      },
    );
    return embedded ? mapBody : Scaffold(body: mapBody);
  }

  LatLng? _initialCenter;
}
