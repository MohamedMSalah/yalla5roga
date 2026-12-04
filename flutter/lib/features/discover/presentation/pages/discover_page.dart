import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_filter_chips.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_floating_search_bar.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_map_view.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_carousel.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_places_bottom_panel.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_results_status.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/private_place_sheet.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';

class DiscoverPage extends StatelessWidget {
  const DiscoverPage({super.key, this.location = const MapLocation()});
  final MapLocation location;
  @override
  Widget build(BuildContext context) {
    final owner = context.select((AuthProvider? p) => p?.user?.id);
    return _AccountDiscover(
      key: ValueKey(owner),
      owner: owner,
      location: location,
    );
  }
}

class _AccountDiscover extends StatefulWidget {
  const _AccountDiscover({
    super.key,
    required this.owner,
    required this.location,
  });
  final String? owner;
  final MapLocation location;
  @override
  State<_AccountDiscover> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<_AccountDiscover>
    with WidgetsBindingObserver {
  late final DiscoverMapProvider _catalog;
  late final AppSyncProvider? _sync = context.read<AppSyncProvider?>();
  bool _panelExpanded = false;
  bool _tabVisible = false;
  bool _routeVisible = false;
  bool _foreground = true;
  bool _active = false;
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
      unawaited(_catalog.activate());
      if (_catalog.userLocation == null) {
        unawaited(
          _catalog.locate(
            requestPermission: false,
            recenter: !_catalog.hasSavedCamera,
          ),
        );
      }
    } else if (!active && _active) {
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
    if (_retained) _sync?.releaseRealtime(this);
    _catalog.dispose();
    super.dispose();
  }

  Place? _pending;
  bool _sheetOpen = false;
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
    final theme = Theme.of(context);
    return ChangeNotifierProvider.value(
      value: _catalog,
      child: Theme(
        data: AppPalette.discoverTheme(theme),
        child: Consumer<DiscoverMapProvider>(
          builder: (context, catalog, _) {
            final palette = context.palette;
            return ColoredBox(
              color: palette.background,
              child: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.topEnd,
                        end: AlignmentDirectional.bottomStart,
                        colors: [palette.surface, palette.background],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: Responsive.contentMaxWidth,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  16,
                                  10,
                                  16,
                                  8,
                                ),
                                child: DiscoverFloatingSearchBar(
                                  controller: catalog.searchController,
                                  onChanged: catalog.search,
                                ),
                              ),
                              DiscoverFilterChips(catalog: catalog),
                              const SizedBox(height: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: _buildMap(context, catalog)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMap(BuildContext context, DiscoverMapProvider catalog) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final offline = context.select(
      (AppSyncProvider? provider) => provider?.status == SyncStatus.offline,
    );
    final status = _resultsStatus(catalog, offline: offline);
    // Scaffold.extendBody exposes the measured navigation bar and safe inset.
    final navInset = keyboard ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final darkBasemap = switch (_basemap) {
      DiscoverBasemap.automatic => null,
      DiscoverBasemap.day => false,
      DiscoverBasemap.night => true,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final space = math.max(0.0, constraints.maxHeight - navInset);
        final textScale = MediaQuery.textScalerOf(context);
        final collapsed = math.min(
          156 + textScale.scale(36),
          math.max(128.0, space * (keyboard ? .68 : .52)),
        );
        final expanded = math.min(collapsed + 72, space * .66);
        final statusHeight = status == null
            ? 0.0
            : math.min(space, math.max(48.0, textScale.scale(28) + 12));
        final showCards =
            catalog.places.isNotEmpty &&
            space - statusHeight >= (keyboard ? 108 : 164);
        final canExpand = !keyboard && expanded > collapsed + 16;
        final desiredCardHeight = _panelExpanded && canExpand
            ? expanded
            : collapsed;
        final cardHeight = showCards
            ? math.min(
                math.max(108.0, desiredCardHeight - statusHeight),
                space - statusHeight,
              )
            : 0.0;
        final height = cardHeight + statusHeight;
        final bottom = navInset + height;
        final availableMap = math.max(0.0, constraints.maxHeight - bottom);
        return Stack(
          fit: StackFit.expand,
          children: [
            MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: DiscoverMapView(
                catalog: catalog,
                pending: _pending,
                onPoint: _point,
                bottomInset: bottom,
                darkBasemap: darkBasemap,
                showLocationToggle: !keyboard && availableMap >= 60,
              ),
            ),
            if (availableMap > 52)
              PositionedDirectional(
                top: 12,
                start: 12,
                end: keyboard ? 12 : (availableMap < 178 ? 124 : 76),
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 440,
                        maxHeight: availableMap - 24,
                      ),
                      child: _DiscoverLocationMessage(
                        issue: catalog.locationIssue,
                      ),
                    ),
                  ),
                ),
              ),
            if (!keyboard && availableMap >= 116)
              PositionedDirectional(
                end: 12,
                top: 12,
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: DiscoverMapControls(
                    basemap: _basemap,
                    compact: availableMap < 178,
                    onBasemapChanged: (value) =>
                        setState(() => _basemap = value),
                    onResetNorth: catalog.mapController.resetOrientation,
                  ),
                ),
              ),
            if (!keyboard && availableMap >= 60)
              AnimatedPositionedDirectional(
                duration: AppMotion.of(context, AppMotion.standard),
                curve: AppMotion.settle,
                end: 12,
                bottom: bottom + 10,
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: DiscoverMyLocationButton(
                    onLocate: () => catalog.locate(),
                    busy: catalog.locating,
                  ),
                ),
              ),
            if (height > 0)
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: Responsive.contentMaxWidth,
                        ),
                        child: SizedBox(
                          height: height,
                          child: DiscoverPlacesBottomPanel(
                            expanded: _panelExpanded && canExpand,
                            expandable: canExpand,
                            showHandle: showCards && !keyboard,
                            onExpanded: (value) =>
                                setState(() => _panelExpanded = value),
                            child: Column(
                              children: [
                                if (status != null)
                                  SizedBox(
                                    height: statusHeight,
                                    child: _CatalogResultsStatus(
                                      status: status,
                                      catalog: catalog,
                                    ),
                                  ),
                                if (showCards)
                                  Expanded(
                                    child: DiscoverPlaceCarousel(
                                      catalog: catalog,
                                      onCreate: _create,
                                      onDetails: (place) =>
                                          place.id.startsWith('private:')
                                          ? _point(
                                              LatLng(
                                                place.latitude!,
                                                place.longitude!,
                                              ),
                                              existing: place,
                                            )
                                          : Get.to(
                                              () => DiscoverPlaceDetailsPage(
                                                placeId: place.id,
                                                initialPlace: place,
                                              ),
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: navInset,
                      width: double.infinity,
                      child: ColoredBox(color: context.palette.background),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CatalogResultsStatus extends StatelessWidget {
  const _CatalogResultsStatus({required this.status, required this.catalog});

  final DiscoverResultsStatus status;
  final DiscoverMapProvider catalog;

  @override
  Widget build(BuildContext context) {
    final control = catalog.installationControl;
    if (status != DiscoverResultsStatus.updating || control == null) {
      return DiscoverResultsStatusRow(
        status: status,
        installation: status == DiscoverResultsStatus.updating
            ? catalog.catalogInstallation
            : null,
        onRetry: () => catalog.load(force: true),
      );
    }
    return StreamBuilder<CatalogInstallationProgress?>(
      stream: control.catalogInstallation,
      initialData: control.currentCatalogInstallation,
      builder: (context, snapshot) => DiscoverResultsStatusRow(
        status: status,
        installation: snapshot.data,
        onPause: control.pauseCatalog,
        onRetry: control.retryCatalog,
      ),
    );
  }
}

DiscoverResultsStatus? _resultsStatus(
  DiscoverMapProvider catalog, {
  required bool offline,
}) {
  final empty = catalog.places.isEmpty;
  final progress = catalog.catalogInstallation;
  if (!catalog.privateOnly &&
      !catalog.catalogComplete &&
      progress?.initial == true &&
      progress?.phase != CatalogInstallationPhase.ready) {
    return DiscoverResultsStatus.updating;
  }
  if (offline) {
    if (!catalog.hasLocalCatalog && !catalog.privateOnly && empty) {
      return DiscoverResultsStatus.offlineUnavailable;
    }
    if (!catalog.catalogComplete && !catalog.privateOnly) {
      return DiscoverResultsStatus.offlinePartial;
    }
    if (catalog.error != null && empty) return DiscoverResultsStatus.failed;
    if (!catalog.loading && catalog.ratingRankingAvailable == false) {
      return DiscoverResultsStatus.offlineRatingUnavailable;
    }
    if (empty && catalog.hasQueried && !catalog.loading) {
      return DiscoverResultsStatus.offlineEmpty;
    }
    return DiscoverResultsStatus.offline;
  }
  if (catalog.catalogSynchronizing && !catalog.privateOnly) {
    return DiscoverResultsStatus.updating;
  }
  if (catalog.error != null && empty) return DiscoverResultsStatus.failed;
  if (empty && (catalog.loading || !catalog.hasQueried)) {
    return DiscoverResultsStatus.loading;
  }
  if (!catalog.catalogComplete && !catalog.privateOnly) {
    return DiscoverResultsStatus.partial;
  }
  if (!catalog.loading && catalog.ratingRankingAvailable == false) {
    return DiscoverResultsStatus.ratingUnavailable;
  }
  if (empty) {
    return catalog.filters.minRating == null
        ? DiscoverResultsStatus.empty
        : DiscoverResultsStatus.ratingEmpty;
  }
  return null;
}

class _DiscoverLocationMessage extends StatelessWidget {
  const _DiscoverLocationMessage({required this.issue});

  final MapLocationIssue? issue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final message = switch (issue) {
      MapLocationIssue.disabled => l10n.locationDisabled,
      MapLocationIssue.denied ||
      MapLocationIssue.deniedForever => l10n.locationPermissionDenied,
      MapLocationIssue.unavailable => l10n.couldNotGetLocation,
      null => null,
    };
    if (message == null) return const SizedBox.shrink();
    return Material(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(Responsive.radiusMd),
      child: SingleChildScrollView(
        child: ListTile(
          dense: true,
          title: Semantics(liveRegion: true, child: Text(message)),
          trailing: issue == MapLocationIssue.deniedForever
              ? TextButton(
                  onPressed: Geolocator.openAppSettings,
                  child: Text(l10n.openAppSettings),
                )
              : null,
        ),
      ),
    );
  }
}
