import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_branch_picker.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_actions.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_skeleton.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_summary.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_details_tabs.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_gallery_header.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_overview.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/pages/reviews_list_page.dart';

/// Modular scaffold composition for DiscoverPlaceDetailsPage.
class PlaceDetailsScaffoldBody extends StatelessWidget {
  const PlaceDetailsScaffoldBody({
    super.key,
    required this.place,
    required this.loading,
    required this.unavailable,
    required this.failed,
    required this.gallery,
    required this.coverIndex,
    required this.photoIndex,
    required this.photos,
    required this.tabs,
    required this.taxonomy,
    required this.reviewsStarted,
    required this.selectDestination,
    this.coverHeroTag,
    this.overviewExtra,
    this.originLatitude,
    this.originLongitude,
    required this.onRetry,
    required this.onPhotoChanged,
    required this.onOpenBranchMap,
    required this.onBranchSelected,
    required this.onDirections,
    required this.onPlan,
  });

  final SuggestedPlace? place;
  final bool loading;
  final bool unavailable;
  final bool failed;
  final List<DiscoverPlaceImage> gallery;
  final int coverIndex;
  final int photoIndex;
  final PageController photos;
  final TabController tabs;
  final PlaceCatalogProvider taxonomy;
  final bool reviewsStarted;
  final bool selectDestination;
  final String? coverHeroTag;
  final Widget? overviewExtra;
  final double? originLatitude;
  final double? originLongitude;
  final VoidCallback onRetry;
  final ValueChanged<int> onPhotoChanged;
  final VoidCallback? onOpenBranchMap;
  final ValueChanged<SuggestedPlace> onBranchSelected;
  final VoidCallback onDirections;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final current = place;
    if (current == null) {
      return Scaffold(
        appBar: AppPageBar(title: l10n.allPlaces),
        body: Center(
          child: loading
              ? const PlaceDetailsSkeleton()
              : unavailable
              ? Text(l10n.noPlaces)
              : TextButton(onPressed: onRetry, child: Text(l10n.catalogRetry)),
        ),
      );
    }

    final surface = palette.surface;
    final tabBar = TabBar(
      controller: tabs,
      isScrollable: true,
      tabAlignment: TabAlignment.center,
      labelColor: palette.textPrimary,
      unselectedLabelColor: palette.textSecondary,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: Color(0xFFEC4899), width: 3),
        borderRadius: BorderRadius.all(Radius.circular(2)),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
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
            headerSliverBuilder: (context, _) => [
              PlaceGalleryHeader(
                place: current,
                gallery: gallery,
                coverIndex: coverIndex,
                photoIndex: photoIndex,
                photos: photos,
                coverHeroTag: coverHeroTag,
                onPhotoChanged: onPhotoChanged,
              ),
              PlaceDetailsSummary(
                place: current,
                gallery: gallery,
                photoIndex: photoIndex,
                photos: photos,
                onRetry: failed ? onRetry : null,
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: PlaceTabsHeader(
                  tabs: tabBar,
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
              controller: tabs,
              children: [
                KeepAlivePlaceTab(
                  child: PlaceOverview(
                    place: current,
                    taxonomy: taxonomy,
                    extra: overviewExtra,
                  ),
                ),
                KeepAlivePlaceTab(
                  child: PlaceBranchList(
                    key: ValueKey((current.id, current.brandId)),
                    current: current,
                    latitude: originLatitude,
                    longitude: originLongitude,
                    onMap: onOpenBranchMap,
                    onSelected: onBranchSelected,
                  ),
                ),
                if (reviewsStarted)
                  KeepAlivePlaceTab(
                    child: ReviewsListPage(
                      placeId: current.id,
                      initialStatistics: current.ratingStatistics,
                      acceptsRatings: current.status == 'active',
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
        place: current,
        onDirections: onDirections,
        selectDestination: selectDestination,
        onPlan: onPlan,
      ),
    );
  }
}
