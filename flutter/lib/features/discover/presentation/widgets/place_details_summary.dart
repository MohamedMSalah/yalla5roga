import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_badge.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_gallery_thumbnails.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_photo_credit.dart';

class PlaceDetailsSummary extends StatelessWidget {
  const PlaceDetailsSummary({
    super.key,
    required this.place,
    required this.gallery,
    required this.photoIndex,
    required this.photos,
    required this.onRetry,
  });

  final SuggestedPlace place;
  final List<DiscoverPlaceImage> gallery;
  final int photoIndex;
  final PageController photos;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final photoCredit = gallery[photoIndex.clamp(0, gallery.length - 1)].credit;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (gallery.where((image) => image.imageUrl.isNotEmpty).length >
                1) ...[
              PlaceGalleryThumbnails(
                place: place,
                gallery: gallery,
                photoIndex: photoIndex,
                photos: photos,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (photoCredit != null) PlacePhotoCredit(credit: photoCredit),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: Text(l10n.catalogRetry)),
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
            if (place.ratingStatistics?.averageRating case final rating?)
              Text(
                '★ ${rating.toStringAsFixed(1)}  ·  ${l10n.placeRatingCount(place.ratingStatistics!.ratingCount)}',
                style: context.texts.bodyMedium,
              ),
            if (place.ratingStatistics?.ratingCount == 0)
              Text(l10n.placeNotRatedYet, style: context.texts.bodyMedium),
            if (place.branchCount > 1)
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
    );
  }
}
