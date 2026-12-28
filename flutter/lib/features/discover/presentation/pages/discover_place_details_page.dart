import 'dart:async';

import 'package:yalla_5roga/features/discover/presentation/widgets/place_branch_picker.dart';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/pages/reviews_list_page.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_tabs.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_overview.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_skeleton.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_directions_sheet.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_gallery_header.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_summary.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_actions.dart';

class DiscoverPlaceDetailsPage extends StatefulWidget {
  const DiscoverPlaceDetailsPage({
    super.key,
    required this.placeId,
    this.coverHeroTag,
    this.coverUrl,
    this.initialPlace,
    this.originLatitude,
    this.originLongitude,
    this.overviewExtra,
    this.selectDestination = false,
  });

  final String placeId;
  final SuggestedPlace? initialPlace;
  final double? originLatitude, originLongitude;
  final Widget? overviewExtra;
  final bool selectDestination;

  /// Hero tag of the card cover that opened this page. Only the gallery image
  /// that matches the tapped cover takes part in the flight.
  final String? coverHeroTag;

  /// Cover URL from the card (may differ from a live-API gallery[0]).
  final String? coverUrl;

  /// Builds a gallery that always contains the card cover when the URL is
  /// known. Live APIs often send a different first gallery photo than
  /// `coverImageUrl`.
  @visibleForTesting
  static ({List<DiscoverPlaceImage> gallery, int coverIndex}) heroGallery({
    required SuggestedPlace place,
    String? tappedCoverUrl,
  }) {
    final cover = (tappedCoverUrl ?? place.coverImageUrl).trim();
    final images = place.images.isNotEmpty
        ? List<DiscoverPlaceImage>.from(place.images)
        : [DiscoverPlaceImage(imageUrl: place.coverImageUrl)];
    if (cover.isEmpty) {
      return (gallery: images, coverIndex: -1);
    }
    final existing = images.indexWhere((image) => image.imageUrl == cover);
    if (existing >= 0) {
      return (gallery: images, coverIndex: existing);
    }
    return (
      gallery: [
        DiscoverPlaceImage(imageUrl: cover),
        ...images,
      ],
      coverIndex: 0,
    );
  }

  @override
  State<DiscoverPlaceDetailsPage> createState() => _DiscoverPlaceDetailsState();
}

class _DiscoverPlaceDetailsState extends State<DiscoverPlaceDetailsPage>
    with SingleTickerProviderStateMixin {
  SuggestedPlace? _place;
  int _photoIndex = 0;
  int _loadRevision = 0;
  bool _loading = true, _failed = false;
  bool _unavailable = false;
  StreamSubscription<void>? _changes;
  late final PageController _photos = PageController();
  late final TabController _tabs;
  late final PlaceCatalogProvider _taxonomy;
  int _activeTab = 0;
  bool _reviewsStarted = false;

  Future<void> _chooseDirections(SuggestedPlace place) async {
    final latitude = place.latitude;
    final longitude = place.longitude;
    if (latitude == null || longitude == null) return;
    final apps = await AppLauncher.availableNavigationApps(
      latitude: latitude,
      longitude: longitude,
    );
    if (!mounted) return;
    final selected = await showModalBottomSheet<NavigationApp>(
      context: context,
      showDragHandle: true,
      builder: (context) => PlaceDirectionsSheet(apps: apps),
    );
    if (selected == null) return;
    final opened = await AppLauncher.openDirectionsIn(
      app: selected,
      latitude: latitude,
      longitude: longitude,
    );
    if (!opened && mounted) {
      AppSnackBar.showError(context.l10n.couldNotOpenLink);
    }
  }

  void _openInDiscover(SuggestedPlace place, {bool allBranches = false}) {
    context.read<ShellProvider>().revealPlace(
      place,
      brandId: allBranches ? place.brandId : null,
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _onTabChange() {
    if (_activeTab != _tabs.index && mounted) {
      setState(() {
        _activeTab = _tabs.index;
        if (_activeTab == 2) _reviewsStarted = true;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    final provider = context.read<DiscoverProvider>();
    _taxonomy = PlaceCatalogProvider(provider.repository)..loadDefinitions();
    _place = widget.initialPlace ?? provider.findById(widget.placeId);
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(_onTabChange);
    _changes = provider.repository.catalogChanges.listen(
      (_) => _load(forceRefresh: false),
    );
    unawaited(_load());
  }

  Future<void> _load({bool forceRefresh = true}) async {
    final revision = ++_loadRevision;
    final result = await context.read<DiscoverProvider>().repository.getPlace(
      widget.placeId,
      forceRefresh: forceRefresh,
    );
    if (!mounted || revision != _loadRevision) return;
    setState(() {
      _loading = false;
      result.fold(
        (failure) {
          _failed = true;
          _unavailable = failure.statusCode == 404 || failure.statusCode == 410;
          if (_unavailable) _place = null;
        },
        (place) {
          _failed = false;
          _unavailable = false;
          _place = place;
        },
      );
    });
  }

  @override
  void dispose() {
    _changes?.cancel();
    _tabs.dispose();
    _photos.dispose();
    _taxonomy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final place = _place;
    if (place == null) {
      return Scaffold(
        appBar: AppPageBar(title: l10n.allPlaces),
        body: Center(
          child: _loading
              ? const PlaceDetailsSkeleton()
              : _unavailable
              ? Text(l10n.noPlaces)
              : TextButton(onPressed: _load, child: Text(l10n.catalogRetry)),
        ),
      );
    }
    final laidOut = DiscoverPlaceDetailsPage.heroGallery(
      place: place,
      tappedCoverUrl: widget.coverUrl,
    );
    final gallery = laidOut.gallery;
    final coverIndex = laidOut.coverIndex;

    final surface = palette.surface;
    final tabs = TabBar(
      controller: _tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.center,
      labelColor: palette.brandStrong,
      unselectedLabelColor: palette.textSecondary,
      indicatorColor: palette.brand,
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorWeight: 3,
      tabs: [
        Tab(icon: const Icon(Icons.home_outlined), text: l10n.placeOverview),
        Tab(
          icon: const Icon(Icons.location_on_outlined),
          text: l10n.placeBranches,
        ),
        Tab(
          icon: const Icon(Icons.star_outline_rounded),
          text: l10n.placeReviews,
        ),
      ],
    );
    return Scaffold(
      backgroundColor: surface,
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              PlaceGalleryHeader(
                place: place,
                gallery: gallery,
                coverIndex: coverIndex,
                photoIndex: _photoIndex,
                photos: _photos,
                coverHeroTag: widget.coverHeroTag,
                onPhotoChanged: (index) => setState(() => _photoIndex = index),
              ),
              PlaceDetailsSummary(
                place: place,
                gallery: gallery,
                photoIndex: _photoIndex,
                photos: _photos,
                onRetry: _failed ? _load : null,
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: PlaceTabsHeader(
                  tabs: tabs,
                  color: surface,
                  height:
                      72 +
                      (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
                        0,
                        double.infinity,
                      ),
                ),
              ),
            ],
            body: TabBarView(
              controller: _tabs,
              children: [
                KeepAlivePlaceTab(
                  child: PlaceOverview(
                    place: place,
                    taxonomy: _taxonomy,
                    extra: widget.overviewExtra,
                  ),
                ),
                KeepAlivePlaceTab(
                  child: PlaceBranchList(
                    key: ValueKey((place.id, place.brandId)),
                    current: place,
                    latitude: widget.originLatitude,
                    longitude: widget.originLongitude,
                    onMap: place.brandId.isEmpty
                        ? null
                        : () => _openInDiscover(place, allBranches: true),
                    onSelected: (branch) => Get.to(
                      () => DiscoverPlaceDetailsPage(
                        placeId: branch.id,
                        initialPlace: branch,
                        originLatitude: widget.originLatitude,
                        originLongitude: widget.originLongitude,
                      ),
                    ),
                  ),
                ),
                if (_reviewsStarted)
                  KeepAlivePlaceTab(
                    child: ReviewsListPage(
                      placeId: place.id,
                      initialStatistics: place.ratingStatistics,
                      acceptsRatings: place.status == 'active',
                      embedded: true,
                    ),
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: PlaceDetailsActions(
        place: place,
        onDirections: () => _chooseDirections(place),
        selectDestination: widget.selectDestination,
        onPlan: widget.selectDestination
            ? () => Navigator.of(context).pop(place)
            : () => Get.to(() => CreateOutingPage(suggestedPlace: place)),
      ),
    );
  }
}
