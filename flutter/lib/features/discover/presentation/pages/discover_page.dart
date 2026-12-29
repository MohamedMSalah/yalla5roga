import 'package:yalla_5roga/features/discover/presentation/pages/landmark_details.dart';

import 'dart:async';

import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:geolocator/geolocator.dart' show Geolocator, ServiceStatus;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/landmark_sheet.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_surface.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/private_place_sheet.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

class DiscoverPage extends StatelessWidget {
  const DiscoverPage({
    super.key,
    this.location = const MapLocation(),
    this.takePlaceToReveal,
  });
  final MapLocation location;
  final SuggestedPlace? Function()? takePlaceToReveal;
  @override
  Widget build(BuildContext context) {
    final owner = context.select((AuthProvider? p) => p?.user?.id);
    return _AccountDiscover(
      key: ValueKey(owner),
      owner: owner,
      location: location,
      takePlaceToReveal: takePlaceToReveal,
    );
  }
}

class _AccountDiscover extends StatefulWidget {
  const _AccountDiscover({
    super.key,
    required this.owner,
    required this.location,
    required this.takePlaceToReveal,
  });
  final String? owner;
  final MapLocation location;
  final SuggestedPlace? Function()? takePlaceToReveal;
  @override
  State<_AccountDiscover> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<_AccountDiscover>
    with WidgetsBindingObserver {
  late final DiscoverMapProvider _catalog;
  late final AppSyncProvider? _sync = context.read<AppSyncProvider?>();
  ({double header, double bottom}) _mapInsets = (header: 122, bottom: 0);
  bool _tabVisible = false;
  bool _routeVisible = false;
  bool _foreground = true;
  bool _active = false;
  StreamSubscription<ServiceStatus>? _services;
  bool _retained = false;
  DiscoverBasemap _basemap = DiscoverBasemap.automatic;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    final config = context.read<AppConfig?>();
    _catalog = DiscoverMapProvider(
      context.read<DiscoverProvider>().repository,
      location: widget.location,
      preferences: config == null ? null : context.read<SharedPreferences?>(),
      preferenceKey:
          'discover.map.${config?.apiBaseUrl}.${widget.owner ?? 'guest'}',
    );
    _catalog.privateOwner = widget.owner;
    _catalog.restore();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DiscoverProvider>().loadSavedPlaces();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabVisible = TickerMode.valuesOf(context).enabled;
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateVisibility();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updateVisibility();
  }

  void _updateVisibility() {
    final active = _tabVisible && _foreground;
    if (active && !_active) {
      final pending = context.read<ShellProvider?>()?.takeDiscoverReveal();
      final place = pending?.place ?? widget.takePlaceToReveal?.call();
      if (place != null) _catalog.revealHomePlace(place);
      unawaited(_catalog.activate());
      if (pending?.brandId case final brandId?) {
        unawaited(_catalog.update(PlaceFilters(brandId: brandId)));
      }
      unawaited(
        _catalog.refreshLocationAccess(
          recenter: place == null && !_catalog.hasSavedCamera,
        ),
      );
      _services = Geolocator.getServiceStatusStream().listen(
        (status) {
          if (!mounted || !_active) return;
          if (status == ServiceStatus.disabled) {
            _catalog.locationDisabled();
          } else {
            unawaited(_catalog.refreshLocationAccess());
          }
        },
        onError: (Object _) {
          // Resume and tab activation also recheck access.
        },
      );
    } else if (!active && _active) {
      _landmarkRequest++;
      unawaited(_services?.cancel());
      _services = null;
      _catalog.deactivate();
    }
    _active = active;
    final retain = active && _routeVisible;
    if (retain == _retained) return;
    _retained = retain;
    if (retain) {
      _sync?.retainRealtime(this, revalidate: false);
    } else {
      _sync?.releaseRealtime(this);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_services?.cancel());
    if (_retained) _sync?.releaseRealtime(this);
    _catalog.dispose();
    super.dispose();
  }

  Place? _pending;
  bool _sheetOpen = false;
  int _landmarkRequest = 0;
  Future<void> _point(LatLng point, {SuggestedPlace? existing}) async {
    final owner = widget.owner;
    if (owner == null ||
        _sheetOpen ||
        !point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude.abs() > 90 ||
        point.longitude.abs() > 180) {
      return;
    }
    _sheetOpen = true;
    _catalog.clearSelection();
    setState(
      () => _pending = Place(
        name: existing?.name ?? context.l10n.customPlace,
        area: '',
        latitude: point.latitude,
        longitude: point.longitude,
      ),
    );
    final selected = await showModalBottomSheet<SuggestedPlace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PrivatePlaceSheet(
        catalog: _catalog,
        owner: owner,
        point: point,
        existing: existing,
      ),
    );
    _sheetOpen = false;
    if (!mounted || context.read<AuthProvider>().user?.id != owner) return;
    setState(() => _pending = null);
    if (selected != null) _create(selected);
  }

  void _create(SuggestedPlace place) {
    FocusScope.of(context).unfocus();
    Get.to(
      () => CreateOutingPage(
        suggestedPlace: place,
        suggestionOwner: place.id.startsWith('private:') ? widget.owner : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _catalog,
      child: Theme(
        data: AppPalette.discoverTheme(Theme.of(context)),
        child: Consumer<DiscoverMapProvider>(builder: _buildMap),
      ),
    );
  }

  void _recordInsets(double header, double bottom) {
    final insets = (header: header, bottom: bottom);
    if (insets == _mapInsets) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && insets != _mapInsets) setState(() => _mapInsets = insets);
    });
  }

  Future<void> _landmark(DiscoveryAtlas atlas, Landmark site) async {
    FocusScope.of(context).unfocus();
    final request = ++_landmarkRequest;
    final id = site.placeId;
    if (id == null) {
      final point = landmarkPoint(context, atlas, site);
      await showLandmark(
        context,
        atlas,
        site,
        origin: _catalog.userLocation,
        directions: true,
        onCreateOuting: () =>
            Get.to(() => CreateOutingPage(initialPlaces: [point])),
      );
      return;
    }

    final selection = _catalog.selectionRequest;
    final discover = context.read<DiscoverProvider>();
    final existing =
        _catalog.markerPlaces.where((place) => place.id == id).firstOrNull ??
        discover.findById(id);
    final place =
        existing ??
        (await discover.repository.getPlace(
          id,
          forceRefresh: true,
        )).fold((_) => null, (place) => place);
    if (!mounted ||
        !_tabVisible ||
        !_foreground ||
        request != _landmarkRequest ||
        selection != _catalog.selectionRequest ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    if (place != null && place.id == id && place.status == 'active') {
      _catalog.revealPlace(place);
      return;
    }
    await openLandmarkDetails(
      context,
      atlas,
      site,
      origin: _catalog.userLocation,
      initialPlace: place,
    );
  }

  void _openDetails(SuggestedPlace place) {
    FocusScope.of(context).unfocus();
    if (place.id.startsWith('private:')) {
      _point(LatLng(place.latitude!, place.longitude!), existing: place);
      return;
    }
    Get.to(
      () => DiscoverPlaceDetailsPage(
        placeId: place.id,
        initialPlace: place,
        originLatitude: _catalog.userLocation?.latitude,
        originLongitude: _catalog.userLocation?.longitude,
      ),
    );
  }

  Widget _buildMap(
    BuildContext context,
    DiscoverMapProvider catalog,
    Widget? child,
  ) {
    return DiscoverMapSurface(
      catalog: catalog,
      basemap: _basemap,
      topInset: _mapInsets.header,
      bottomInset: _mapInsets.bottom,
      pending: _pending,
      onPoint: _point,
      onLandmark: _landmark,
      onInsets: _recordInsets,
      onBasemapChanged: (value) => setState(() => _basemap = value),
      onCreate: _create,
      onDetails: _openDetails,
    );
  }
}
