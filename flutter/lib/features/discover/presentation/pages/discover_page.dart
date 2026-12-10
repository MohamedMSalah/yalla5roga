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
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/map_location.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/features/discover/domain/entities/place_catalog.dart';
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
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_results_status.dart';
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
      if (_catalog.userLocation == null) {
        unawaited(
          _catalog.locate(
            requestPermission: false,
            recenter: place == null && !_catalog.hasSavedCamera,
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

  Widget _buildMap(
    BuildContext context,
    DiscoverMapProvider catalog,
    Widget? child,
  ) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final offline = context.select(
      (AppSyncProvider? provider) => provider?.status == SyncStatus.offline,
    );
    final status = _resultsStatus(catalog, offline: offline);
    final safeBottom = keyboard ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final darkBasemap = switch (_basemap) {
      DiscoverBasemap.automatic => null,
      DiscoverBasemap.day => false,
      DiscoverBasemap.night => true,
    };
    return DiscoverMapView(
      catalog: catalog,
      pending: _pending,
      onPoint: _point,
      topInset: _mapInsets.header,
      bottomInset: _mapInsets.bottom,
      darkBasemap: darkBasemap,
      layoutBuilder: (map, locationsToggle) => Stack(
        fit: StackFit.expand,
        children: [
          map,
          SafeArea(
            bottom: !keyboard,
            child: CustomMultiChildLayout(
              delegate: _DiscoverChromeLayout(
                direction: Directionality.of(context),
                safeBottom: safeBottom,
                onInsets: _recordInsets,
              ),
              children: [
                LayoutId(
                  id: _DiscoverOverlay.header,
                  child: _DiscoverHeader(catalog: catalog),
                ),
                if (!keyboard)
                  LayoutId(
                    id: _DiscoverOverlay.controls,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: _DiscoverChromeLayout.mapControlMargin,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        spacing: AppSpacing.sm,
                        children: [
                          if (locationsToggle != null)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end:
                                      DiscoverMapControls.extent +
                                      AppSpacing.sm,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  heightFactor: 1,
                                  child: locationsToggle,
                                ),
                              ),
                            ),
                          MapCurrentLocationButton(
                            onPressed: () => catalog.locate(),
                            busy: catalog.locating,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (!keyboard)
                  LayoutId(
                    id: _DiscoverOverlay.mapToolbar,
                    child: DiscoverMapControls(
                      basemap: _basemap,
                      onBasemapChanged: (value) =>
                          setState(() => _basemap = value),
                      onResetNorth: catalog.mapController.resetOrientation,
                    ),
                  ),
                if (status != null)
                  LayoutId(
                    id: _DiscoverOverlay.status,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Material(
                        color: context.palette.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            Responsive.radiusMd,
                          ),
                          side: BorderSide(color: context.palette.border),
                        ),
                        child: _CatalogResultsStatus(
                          status: status,
                          catalog: catalog,
                        ),
                      ),
                    ),
                  ),
                if (catalog.cardPlaces.isNotEmpty)
                  LayoutId(
                    id: _DiscoverOverlay.cards,
                    child: DiscoverPlaceCarousel(
                      catalog: catalog,
                      onCreate: _create,
                      onDetails: (place) {
                        FocusScope.of(context).unfocus();
                        if (place.id.startsWith('private:')) {
                          _point(
                            LatLng(place.latitude!, place.longitude!),
                            existing: place,
                          );
                        } else {
                          Get.to(
                            () => DiscoverPlaceDetailsPage(
                              placeId: place.id,
                              initialPlace: place,
                              originLatitude: catalog.userLocation?.latitude,
                              originLongitude: catalog.userLocation?.longitude,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                if (!keyboard && catalog.locationIssue != null)
                  LayoutId(
                    id: _DiscoverOverlay.locationMessage,
                    child: _DiscoverLocationMessage(
                      issue: catalog.locationIssue,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverHeader extends StatelessWidget {
  const _DiscoverHeader({required this.catalog});

  final DiscoverMapProvider catalog;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
      final search = Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 6),
        child: DiscoverFloatingSearchBar(
          controller: catalog.searchController,
          onChanged: catalog.search,
        ),
      );
      final filters = DiscoverFilterChips(catalog: catalog);
      if (!keyboardOpen &&
          constraints.maxWidth >= 660 &&
          constraints.maxHeight < 440) {
        return Row(
          children: [
            Expanded(child: search),
            Expanded(child: filters),
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          search,
          Offstage(offstage: keyboardOpen, child: filters),
        ],
      );
    },
  );
}

enum _DiscoverOverlay {
  header,
  controls,
  mapToolbar,
  cards,
  status,
  locationMessage,
}

/// The map fills the screen independently of the measured floating controls.
/// Reserve space above the cards before giving the carousel its height budget.
class _DiscoverChromeLayout extends MultiChildLayoutDelegate {
  _DiscoverChromeLayout({
    required this.direction,
    required this.safeBottom,
    required this.onInsets,
  });

  static const mapControlMargin = AppSpacing.compact;

  final TextDirection direction;
  final double safeBottom;
  final void Function(double header, double bottom) onInsets;

  @override
  void performLayout(Size size) {
    const gap = 6.0;
    final width = math.min(size.width, Responsive.contentMaxWidth);
    final start = (size.width - width) / 2;
    final split =
        size.width >= 620 &&
        size.height < 390 &&
        hasChild(_DiscoverOverlay.cards) &&
        hasChild(_DiscoverOverlay.controls);
    final panelWidth = split ? (width - 16) / 2 : width;
    final rtl = direction == TextDirection.rtl;
    double leftOf(_DiscoverOverlay slot) {
      final cards = slot == _DiscoverOverlay.cards;
      return split && cards != rtl ? start + width - panelWidth : start;
    }

    Size measure(_DiscoverOverlay slot, double height) => hasChild(slot)
        ? layoutChild(
            slot,
            BoxConstraints(
              maxHeight: height,
              minWidth: panelWidth,
              maxWidth: panelWidth,
            ),
          )
        : Size.zero;
    void position(_DiscoverOverlay slot, double top) {
      if (hasChild(slot)) positionChild(slot, Offset(leftOf(slot), top));
    }

    final header = measure(_DiscoverOverlay.header, size.height);
    position(_DiscoverOverlay.header, 0);

    final available = math.max(0.0, size.height - header.height - gap);
    final controls = measure(_DiscoverOverlay.controls, available);
    final controlsGap = controls.height > 0 ? gap : 0.0;
    const toolbarExtent = DiscoverMapControls.extent;
    final toolbarRoom = math.max(
      0.0,
      available - controls.height - controlsGap - gap,
    );
    // Tight windows keep both actions in one menu next to the location button.
    final toolbarByLocation =
        toolbarRoom < toolbarExtent &&
        controls.height >= toolbarExtent &&
        panelWidth >= 2 * (toolbarExtent + mapControlMargin) + AppSpacing.sm;
    final toolbar = hasChild(_DiscoverOverlay.mapToolbar)
        ? layoutChild(
            _DiscoverOverlay.mapToolbar,
            BoxConstraints(
              maxWidth: toolbarExtent,
              maxHeight: toolbarByLocation ? toolbarExtent : toolbarRoom,
            ),
          )
        : Size.zero;
    final toolbarSpace = toolbar.height > 0 && !toolbarByLocation
        ? toolbar.height + gap
        : 0.0;
    final spaceBelowToolbar = available - toolbarSpace - controls.height;
    final status = measure(
      _DiscoverOverlay.status,
      math.max(
        0.0,
        spaceBelowToolbar - (toolbarSpace > 0 ? 2 * gap + controlsGap : 0),
      ),
    );
    final statusGap = status.height > 0 ? gap : 0.0;
    final cardBudget = math.max(
      0.0,
      spaceBelowToolbar - controlsGap - status.height - statusGap - gap,
    );
    final cards = measure(
      _DiscoverOverlay.cards,
      split ? math.max(0.0, size.height - 2 * gap) : cardBudget,
    );
    final cardsTop = size.height - cards.height - (cards.height > 0 ? gap : 0);
    final statusTop =
        (split ? size.height - gap : cardsTop) - status.height - statusGap;
    final controlsTop = statusTop - controls.height - controlsGap;
    position(_DiscoverOverlay.cards, cardsTop);
    position(_DiscoverOverlay.status, statusTop);
    position(_DiscoverOverlay.controls, controlsTop);

    if (hasChild(_DiscoverOverlay.mapToolbar)) {
      final endInset =
          mapControlMargin +
          (toolbarByLocation ? toolbarExtent + AppSpacing.sm : 0);
      final left =
          leftOf(_DiscoverOverlay.controls) +
          (rtl ? endInset : panelWidth - endInset - toolbar.width);
      final top = toolbarByLocation
          ? controlsTop + (controls.height - toolbar.height) / 2
          : header.height + gap;
      positionChild(_DiscoverOverlay.mapToolbar, Offset(left, top));
    }

    if (hasChild(_DiscoverOverlay.locationMessage)) {
      final messageTop = header.height + 36;
      final messageWidth = math.min(
        panelWidth - 24 - (toolbarSpace > 0 ? toolbar.width + gap : 0),
        380.0,
      );
      layoutChild(
        _DiscoverOverlay.locationMessage,
        BoxConstraints(
          maxWidth: math.max(0.0, messageWidth),
          maxHeight: math.max(0.0, controlsTop - messageTop - gap),
        ),
      );
      final left =
          leftOf(_DiscoverOverlay.header) +
          (rtl ? panelWidth - 12 - messageWidth : 12);
      positionChild(_DiscoverOverlay.locationMessage, Offset(left, messageTop));
    }
    onInsets(
      split ? 0 : header.height,
      safeBottom +
          size.height -
          (split ? math.max(cardsTop, statusTop) : statusTop),
    );
  }

  @override
  bool shouldRelayout(_DiscoverChromeLayout oldDelegate) =>
      direction != oldDelegate.direction ||
      safeBottom != oldDelegate.safeBottom;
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
  final empty = catalog.cardPlaces.isEmpty;
  final progress = catalog.catalogInstallation;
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
  if (!catalog.privateOnly &&
      !catalog.catalogComplete &&
      progress?.initial == true &&
      progress?.phase != CatalogInstallationPhase.ready) {
    return DiscoverResultsStatus.updating;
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
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 48) return const SizedBox.shrink();
        return Material(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(Responsive.radiusMd),
          child: ListTile(
            dense: true,
            title: Semantics(liveRegion: true, child: Text(message)),
            onTap: issue == MapLocationIssue.deniedForever
                ? Geolocator.openAppSettings
                : null,
            subtitle: issue == MapLocationIssue.deniedForever
                ? Text(l10n.openAppSettings)
                : null,
          ),
        );
      },
    );
  }
}
