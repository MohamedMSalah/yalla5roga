import 'dart:async';

import 'package:share_plus/share_plus.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/core/widgets/full_screen_photo_gallery.dart';

import 'package:yalla_5roga/features/discover/presentation/widgets/place_branch_picker.dart';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/pages/reviews_list_page.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';
import 'package:yalla_5roga/core/widgets/place_catalog_filters.dart'
    show PlaceCatalogAttribution;
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/save_place_button.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_badge.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_cover_image.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/create_outing_page.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

class DiscoverPlaceDetailsPage extends StatefulWidget {
  const DiscoverPlaceDetailsPage({
    super.key,
    required this.placeId,
    this.coverHeroTag,
    this.coverUrl,
    this.initialPlace,
    this.originLatitude,
    this.originLongitude,
  });

  final String placeId;
  final SuggestedPlace? initialPlace;
  final double? originLatitude, originLongitude;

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

class _PlacePhotoCredit extends StatelessWidget {
  const _PlacePhotoCredit({required this.credit});

  final DiscoverPhotoCredit credit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = context.texts.bodySmall;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Text(
          l10n.placePhotoCredit(credit.attribution),
          style: style?.copyWith(color: context.palette.textSecondary),
        ),
        if (credit.sourceUrl case final url?)
          TextButton(
            onPressed: () => AppLauncher.open(url),
            child: Text(l10n.placePhotoSource),
          ),
        if (credit.license case final license?)
          if (credit.licenseUrl case final url?)
            TextButton(
              onPressed: () => AppLauncher.open(url),
              child: Text(license),
            )
          else
            Text(license, style: style),
      ],
    );
  }
}

class _DiscoverPlaceDetailsState extends State<DiscoverPlaceDetailsPage>
    with TickerProviderStateMixin {
  SuggestedPlace? _place;
  int _photoIndex = 0;
  int _loadRevision = 0;
  bool _loading = true, _failed = false;
  bool _unavailable = false;
  StreamSubscription<void>? _changes;
  late final PageController _photos = PageController();
  late TabController _tabs;
  late final PlaceCatalogProvider _taxonomy;
  int _activeTab = 0;
  bool _reviewsStarted = false;
  bool get _hasBranches =>
      _place?.brandId.isNotEmpty == true && (_place?.branchCount ?? 0) > 1;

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
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.placeChooseNavigationApp,
                style: context.texts.titleLarge,
              ),
              for (final app in apps)
                ListTile(
                  leading: Icon(switch (app) {
                    NavigationApp.waze => Icons.navigation_outlined,
                    NavigationApp.browser => Icons.language_outlined,
                    _ => Icons.map_outlined,
                  }),
                  title: Text(switch (app) {
                    NavigationApp.deviceMaps => context.l10n.placeDeviceMaps,
                    NavigationApp.googleMaps => context.l10n.placeGoogleMaps,
                    NavigationApp.appleMaps => context.l10n.placeAppleMaps,
                    NavigationApp.waze => context.l10n.placeWaze,
                    NavigationApp.browser => context.l10n.placeBrowser,
                  }),
                  onTap: () => Navigator.pop(context, app),
                ),
            ],
          ),
        ),
      ),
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
        if (_activeTab == (_hasBranches ? 2 : 1)) _reviewsStarted = true;
      });
    }
  }

  void _setTabLength() {
    final length = _hasBranches ? 3 : 2;
    if (_tabs.length == length) return;
    final old = _tabs;
    old.removeListener(_onTabChange);
    _tabs = TabController(length: length, vsync: this);
    _tabs.addListener(_onTabChange);
    _activeTab = 0;
    old.dispose();
  }

  @override
  void initState() {
    super.initState();
    final provider = context.read<DiscoverProvider>();
    _taxonomy = PlaceCatalogProvider(provider.repository)..loadDefinitions();
    _place = widget.initialPlace ?? provider.findById(widget.placeId);
    _tabs = TabController(length: _hasBranches ? 3 : 2, vsync: this);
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
      _setTabLength();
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
              ? const _PlaceDetailsSkeleton()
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
    final photoCredit =
        gallery[_photoIndex.clamp(0, gallery.length - 1)].credit;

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
        if (_hasBranches)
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
              SliverAppBar(
                pinned: true,
                backgroundColor: surface,
                surfaceTintColor: Colors.transparent,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(AppRadii.card),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                expandedHeight: (MediaQuery.sizeOf(context).height * .38).clamp(
                  240.0,
                  400.0,
                ),
                leading: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: Material(
                    color: surface,
                    shape: const CircleBorder(),
                    child: const BackButton(),
                  ),
                ),
                actions: [
                  Builder(
                    builder: (buttonContext) => IconButton.filledTonal(
                      tooltip: l10n.share,
                      icon: const Icon(Icons.ios_share_outlined),
                      onPressed: () async {
                        final location =
                            place.latitude != null && place.longitude != null
                            ? 'https://www.google.com/maps/search/?api=1&query=${place.latitude},${place.longitude}'
                            : place.address;
                        final box =
                            buttonContext.findRenderObject() as RenderBox?;
                        await SharePlus.instance.share(
                          ShareParams(
                            text: '${place.localizedName(l10n)}\n$location',
                            sharePositionOrigin: box == null
                                ? null
                                : box.localToGlobal(Offset.zero) & box.size,
                          ),
                        );
                      },
                    ),
                  ),
                  Material(
                    color: surface,
                    shape: const CircleBorder(),
                    child: PopupMenuButton<String>(
                      tooltip: l10n.placeMoreOptions,
                      icon: const Icon(Icons.more_horiz_rounded),
                      onSelected: (value) => AppLauncher.open(value),
                      itemBuilder: (context) => [
                        if (place.website.isNotEmpty)
                          PopupMenuItem(
                            value: place.website,
                            child: Text(l10n.placeWebsite),
                          ),
                        if (place.phone.isNotEmpty)
                          PopupMenuItem(
                            value: 'tel:${place.phone}',
                            child: Text(l10n.phone),
                          ),
                      ],
                    ),
                  ),
                ],
                flexibleSpace: LayoutBuilder(
                  builder: (context, constraints) {
                    final collapsed =
                        constraints.maxHeight <=
                        MediaQuery.paddingOf(context).top + kToolbarHeight + 32;
                    return FlexibleSpaceBar(
                      titlePadding: const EdgeInsetsDirectional.only(
                        start: 72,
                        end: 24,
                        bottom: 16,
                      ),
                      title: collapsed
                          ? Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.small,
                                  ),
                                  child: PlaceCoverImage(
                                    url: place.coverImageUrl,
                                    vibe: place.vibe,
                                    width: 36,
                                    height: 36,
                                    fade: false,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.compact),
                                Expanded(
                                  child: Text(
                                    place.localizedName(l10n),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.texts.titleMedium?.copyWith(
                                      color: palette.textPrimary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : null,
                      background: Stack(
                        fit: StackFit.expand,
                        children: [
                          PageView.builder(
                            controller: _photos,
                            itemCount: gallery.length,
                            onPageChanged: (index) =>
                                setState(() => _photoIndex = index),
                            itemBuilder: (context, index) => GestureDetector(
                              onTap: gallery[index].imageUrl.isEmpty
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => FullScreenPhotoGallery(
                                          title: place.localizedName(l10n),
                                          images: gallery
                                              .map((image) => image.imageUrl)
                                              .toList(),
                                          captions: gallery
                                              .map((image) => image.caption)
                                              .toList(),
                                          initialIndex: index,
                                        ),
                                      ),
                                    ),
                              child: AppHero(
                                tag: index == coverIndex
                                    ? widget.coverHeroTag
                                    : null,
                                url: gallery[index].imageUrl,
                                radius: 0,
                                child: PlaceCoverImage(
                                  url: gallery[index].imageUrl,
                                  vibe: place.vibe,
                                  categoryId: place.categoryId,
                                  width: double.infinity,
                                  height: double.infinity,
                                  fade: false,
                                ),
                              ),
                            ),
                          ),
                          if (gallery.length > 1)
                            PositionedDirectional(
                              end: AppSpacing.md,
                              bottom: AppSpacing.xxl,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.pill,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    '${l10n.n((_photoIndex + 1).clamp(1, gallery.length))} / ${l10n.n(gallery.length)}',
                                    style: context.texts.labelMedium,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (gallery
                              .where((image) => image.imageUrl.isNotEmpty)
                              .length >
                          1) ...[
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: gallery.length > 5 ? 5 : gallery.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: AppSpacing.sm),
                            itemBuilder: (context, index) {
                              final remaining = gallery.length - 5;
                              final overflow = remaining > 0 && index == 4;
                              return InkWell(
                                key: ValueKey('place-thumbnail-$index'),
                                onTap: overflow
                                    ? () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              FullScreenPhotoGallery(
                                                title: place.localizedName(
                                                  l10n,
                                                ),
                                                images: gallery
                                                    .map(
                                                      (image) => image.imageUrl,
                                                    )
                                                    .toList(),
                                                captions: gallery
                                                    .map(
                                                      (image) => image.caption,
                                                    )
                                                    .toList(),
                                                initialIndex: index,
                                              ),
                                        ),
                                      )
                                    : () => _photos.animateToPage(
                                        index,
                                        duration: AppMotion.of(
                                          context,
                                          AppMotion.standard,
                                        ),
                                        curve: Curves.easeOutCubic,
                                      ),
                                borderRadius: BorderRadius.circular(
                                  AppRadii.small,
                                ),
                                child: Container(
                                  width: 68,
                                  height: 68,
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.small,
                                    ),
                                    border: Border.all(
                                      color: _photoIndex == index
                                          ? palette.brand
                                          : palette.border,
                                      width: _photoIndex == index ? 2 : 1,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.small,
                                    ),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        PlaceCoverImage(
                                          url: gallery[index].imageUrl,
                                          vibe: place.vibe,
                                          categoryId: place.categoryId,
                                        ),
                                        if (overflow)
                                          ColoredBox(
                                            color: palette.surface.withValues(
                                              alpha: .72,
                                            ),
                                            child: Center(
                                              child: Text(
                                                '+${l10n.n(remaining)}',
                                                style:
                                                    context.texts.titleMedium,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (photoCredit != null)
                        _PlacePhotoCredit(credit: photoCredit),
                      if (_failed)
                        TextButton(
                          onPressed: _load,
                          child: Text(l10n.catalogRetry),
                        ),
                      Row(
                        children: [
                          if (place.brandLogoUrl.isNotEmpty) ...[
                            ClipOval(
                              child: PlaceCoverImage(
                                url: place.brandLogoUrl,
                                vibe: place.vibe,
                                width: 36,
                                height: 36,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Expanded(
                            child: Text(
                              place.localizedName(l10n),
                              style: context.texts.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          if (place.brandVerified)
                            Icon(
                              Icons.verified_rounded,
                              color: palette.brandStrong,
                              semanticLabel: l10n.placeVerifiedBrand,
                            ),
                        ],
                      ),
                      if (place.localizedCategory(l10n).isNotEmpty)
                        Text(
                          place.localizedCategory(l10n),
                          style: context.texts.bodyMedium?.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      if (place.ratingStatistics?.averageRating
                          case final rating?)
                        Text(
                          '★ ${rating.toStringAsFixed(1)}  ·  ${l10n.placeRatingCount(place.ratingStatistics!.ratingCount)}',
                          style: context.texts.bodyMedium,
                        ),
                      if (_hasBranches)
                        Text(
                          l10n.placeBranchCount(place.branchCount),
                          style: context.texts.bodyMedium,
                        ),
                      if (place.localizedSummary(l10n).isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          place.localizedSummary(l10n),
                          style: context.texts.bodyMedium?.copyWith(
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          if (place.priceLevel case final level?)
                            AppBadge(
                              label: l10n.priceLevelLabel(level.name),
                              color: palette.brandSoft,
                              textColor: palette.brandStrong,
                            ),
                          if (place.status != 'active')
                            AppBadge(
                              label: l10n.catalogStatus(place.status),
                              color: palette.surfaceMuted,
                              textColor: palette.textSecondary,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PlaceTabsHeader(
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
                _KeepAlivePlaceTab(
                  child: _PlaceOverview(
                    place: place,
                    taxonomy: _taxonomy,
                    onOpenDiscover: () => _openInDiscover(place),
                    onDirections: () => _chooseDirections(place),
                  ),
                ),
                if (_hasBranches)
                  _KeepAlivePlaceTab(
                    child: PlaceBranchList(
                      current: place.toOutingPlace(),
                      latitude: widget.originLatitude,
                      longitude: widget.originLongitude,
                      onMap: () => _openInDiscover(place, allBranches: true),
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
                  _KeepAlivePlaceTab(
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
      bottomNavigationBar: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final save = SavePlaceButton(
                        key: ValueKey(place.id),
                        place: place,
                        showLabel: true,
                      );
                      final directions = CustomButton(
                        label: l10n.placeDirections,
                        icon: Icons.directions_outlined,
                        onPressed:
                            place.latitude != null && place.longitude != null
                            ? () => _chooseDirections(place)
                            : null,
                      );
                      if (constraints.maxWidth < 320 ||
                          MediaQuery.textScalerOf(context).scale(14) > 20) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            save,
                            const SizedBox(height: AppSpacing.sm),
                            directions,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: save),
                          const SizedBox(width: AppSpacing.compact),
                          Expanded(child: directions),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  GradientActionButton(
                    label: l10n.planOutingHere,
                    icon: Icons.event_available_outlined,
                    onTap: place.status == 'active'
                        ? () => Get.to(
                            () => CreateOutingPage(suggestedPlace: place),
                          )
                        : null,
                    gradient: AppPalette.actionGradient,
                    highlight: LinearGradient(
                      colors: [
                        palette.brandSoft.withValues(alpha: .16),
                        Colors.transparent,
                      ],
                    ),
                    borderColor: palette.brand,
                    textStyle: context.texts.labelLarge?.copyWith(
                      color: AppPalette.gradientText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceTabsHeader extends SliverPersistentHeaderDelegate {
  _PlaceTabsHeader({
    required this.tabs,
    required this.color,
    required this.height,
  });
  final TabBar tabs;
  final Color color;
  final double height;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(color: color, child: tabs);
  @override
  bool shouldRebuild(covariant _PlaceTabsHeader oldDelegate) =>
      oldDelegate.tabs != tabs ||
      oldDelegate.color != color ||
      oldDelegate.height != height;
}

class _KeepAlivePlaceTab extends StatefulWidget {
  const _KeepAlivePlaceTab({required this.child});
  final Widget child;

  @override
  State<_KeepAlivePlaceTab> createState() => _KeepAlivePlaceTabState();
}

class _KeepAlivePlaceTabState extends State<_KeepAlivePlaceTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _PlaceOverview extends StatefulWidget {
  const _PlaceOverview({
    required this.place,
    required this.taxonomy,
    required this.onOpenDiscover,
    required this.onDirections,
  });
  final SuggestedPlace place;
  final PlaceCatalogProvider taxonomy;
  final VoidCallback onOpenDiscover;
  final VoidCallback onDirections;

  @override
  State<_PlaceOverview> createState() => _PlaceOverviewState();
}

class _PlaceOverviewState extends State<_PlaceOverview> {
  final YallaMapController _map = YallaMapController();
  bool _descriptionExpanded = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  IconData _vibeIcon(String id) {
    if (id.contains('group') || id.contains('family')) {
      return Icons.groups_outlined;
    }
    if (id.contains('outdoor') || id.contains('garden')) {
      return Icons.park_outlined;
    }
    if (id.contains('romantic')) return Icons.favorite_outline;
    if (id.contains('quiet')) return Icons.volume_off_outlined;
    if (id.contains('study')) return Icons.menu_book_outlined;
    if (id.contains('coffee')) return Icons.coffee_outlined;
    if (id.contains('entertainment')) return Icons.celebration_outlined;
    return Icons.auto_awesome_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final l10n = context.l10n;
    final palette = context.palette;
    final description = place.localizedDescription(l10n).trim();
    final hasPin = place.latitude != null && place.longitude != null;
    return ListView(
      key: PageStorageKey('place-overview-${place.id}'),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        RatingsSummaryWidget(
          placeId: place.id,
          statistics: place.ratingStatistics,
        ),
        if (place.vibeIds.isNotEmpty)
          ListenableBuilder(
            listenable: widget.taxonomy,
            builder: (context, _) {
              final available = {
                for (final vibe in widget.taxonomy.vibes) vibe.id: vibe,
              };
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final id in place.vibeIds)
                    if (available[id] case final definition?)
                      Chip(
                        avatar: Icon(
                          _vibeIcon(id),
                          size: 18,
                          color: palette.brandStrong,
                        ),
                        label: Text(definition.label(l10n.locale.languageCode)),
                      ),
                ],
              );
            },
          ),
        const SizedBox(height: AppSpacing.lg),
        if (description.isNotEmpty) ...[
          Text(
            description,
            maxLines: _descriptionExpanded ? null : 3,
            overflow: _descriptionExpanded ? null : TextOverflow.ellipsis,
            style: context.texts.bodyLarge?.copyWith(
              height: 1.6,
              color: palette.textSecondary,
            ),
          ),
          if (description.length > 150)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => setState(
                  () => _descriptionExpanded = !_descriptionExpanded,
                ),
                child: Text(
                  _descriptionExpanded
                      ? l10n.placeReadLess
                      : l10n.placeReadMore,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.xl),
        ],
        if (place.address.isNotEmpty || place.area.isNotEmpty)
          _PlaceInfoRow(
            icon: Icons.location_on_outlined,
            text: place.address.isEmpty
                ? [
                    place.localizedArea(l10n),
                    place.localizedGovernorate(l10n),
                  ].where((part) => part.isNotEmpty).join(' · ')
                : place.address,
          ),
        if (place.openingHours.isNotEmpty)
          _PlaceInfoRow(
            icon: Icons.schedule_outlined,
            text: place.openingHours,
          ),
        if (place.distanceKm != null)
          _PlaceInfoRow(
            icon: Icons.near_me_outlined,
            text: l10n.catalogDistanceLabel(place.distanceKm!),
          ),
        if (place.priceMin != null || place.priceMax != null)
          _PlaceInfoRow(
            icon: Icons.payments_outlined,
            text: [
              if (place.priceMin != null)
                l10n.formatPrice(place.priceMin!, place.currency),
              if (place.priceMax != null)
                l10n.formatPrice(place.priceMax!, place.currency),
            ].join(' – '),
          ),
        if (place.phone.isNotEmpty)
          _PlaceInfoRow(icon: Icons.call_outlined, text: place.phone),
        if (place.website.isNotEmpty)
          TextButton.icon(
            onPressed: () => AppLauncher.open(place.website),
            icon: const Icon(Icons.language_outlined),
            label: Text(l10n.placeWebsite),
          ),
        if (place.prices.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            l10n.prices,
            style: context.texts.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final price in place.prices)
            _PlaceValueRow(
              label: l10n.discoverPriceLabel(price.labelKey),
              value: l10n.formatPrice(price.amount, price.currency),
            ),
        ],
        if (place.hours.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            l10n.workingHours,
            style: context.texts.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final hour in place.hours)
            _PlaceValueRow(
              label: l10n.weekdayLabel(hour.day.name),
              value: hour.isClosed
                  ? l10n.closed
                  : '${l10n.formatClock(hour.opensAt ?? '')} – ${l10n.formatClock(hour.closesAt ?? '')}',
            ),
        ],
        if (hasPin) ...[
          const SizedBox(height: AppSpacing.xl),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.card),
            child: SizedBox(
              height: 190,
              child: IgnorePointer(
                child: YallaMapView(
                  controller: _map,
                  center: LatLng(place.latitude!, place.longitude!),
                  zoom: 15,
                  places: [place.toOutingPlace()],
                  selection: YallaMapPlaceSelection(
                    focusedId: place.id,
                    selected: [place.toOutingPlace()],
                  ),
                  customControls: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              TextButton.icon(
                onPressed: widget.onOpenDiscover,
                icon: const Icon(Icons.map_outlined),
                label: Text(l10n.viewOnMap),
              ),
              TextButton.icon(
                onPressed: widget.onDirections,
                icon: const Icon(Icons.directions_outlined),
                label: Text(l10n.placeDirections),
              ),
            ],
          ),
        ],
        if (place.source == 'osm' || place.source == 'overture') ...[
          const SizedBox(height: AppSpacing.xl),
          const PlaceCatalogAttribution(),
        ],
      ],
    );
  }
}

class _PlaceInfoRow extends StatelessWidget {
  const _PlaceInfoRow({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: context.palette.textSecondary),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(text, style: context.texts.bodyMedium)),
      ],
    ),
  );
}

class _PlaceValueRow extends StatelessWidget {
  const _PlaceValueRow({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        Text(label, style: context.texts.bodyMedium),
        Text(
          value,
          style: context.texts.bodyMedium?.copyWith(
            color: context.palette.brandStrong,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _PlaceDetailsSkeleton extends StatelessWidget {
  const _PlaceDetailsSkeleton();

  @override
  Widget build(BuildContext context) => AppShimmer(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBone(
            width: MediaQuery.sizeOf(context).width,
            height: MediaQuery.sizeOf(context).height * .38,
            radius: AppRadii.card,
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 70,
                  child: Row(
                    children: [
                      for (var index = 0; index < 4; index++) ...[
                        const ShimmerBone(width: 62, height: 62),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                const ShimmerLine(width: 220, height: 26),
                const SizedBox(height: AppSpacing.md),
                const ShimmerLine(width: 160),
                const SizedBox(height: AppSpacing.xl),
                const ShimmerBone(height: 54),
                const SizedBox(height: AppSpacing.xl),
                const ShimmerLine(width: 200),
                const SizedBox(height: AppSpacing.md),
                const ShimmerLine(width: 250),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
