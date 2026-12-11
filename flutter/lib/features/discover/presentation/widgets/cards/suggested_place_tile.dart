import 'package:yalla_5roga/features/discover/presentation/widgets/save_place_button.dart';
import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_badge.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/app_hero.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';

class SuggestedPlaceTile extends StatelessWidget {
  const SuggestedPlaceTile({
    super.key,
    required this.place,
    required this.onTap,
    this.heroTag,
  });

  final SuggestedPlace place;
  final VoidCallback onTap;

  /// Shared-element tag for the thumbnail; pass the same tag to place details.
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final thumb = Responsive.avatarLg * 0.62;
    final distance = place.distanceKm;
    final detail = distance == null
        ? (place.hasKnownPrice
              ? l10n.priceLevelLabel(place.priceLevel!.name)
              : '')
        : l10n.distanceInKm(distance);

    return AppCard(
      onTap: onTap,
      radius: 18,
      child: Row(
        children: [
          AppHero(
            tag: heroTag,
            url: place.coverImageUrl,
            radius: 14.r,
            child: PlaceCoverImage(
              url: place.coverImageUrl,
              vibe: place.vibe,
              categoryId: place.categoryId,
              width: thumb,
              height: thumb,
              fade: false,
            ),
          ),
          12.gapW,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.localizedName(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: Responsive.fontSm,
                  ),
                ),
                RatingsSummaryWidget(
                  placeId: place.id,
                  statistics: place.ratingStatistics,
                  compact: true,
                ),
                Responsive.spaceXs.gapH,
                Text(
                  [
                    place.localizedArea(l10n),
                    detail,
                  ].where((v) => v.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textMuted,
                    fontSize: Responsive.fontCaption,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Responsive.spaceSm.gapW,
          SavePlaceButton(place: place),
          AppBadge(
            label: l10n.vibeLabel(place.vibe.name),
            color: palette.brandSoft,
            textColor: palette.brandStrong,
          ),
          6.gapW,
          Icon(
            context.isRtl ? Icons.chevron_left : Icons.chevron_right,
            color: palette.textMuted,
            size: Responsive.iconMd,
          ),
        ],
      ),
    );
  }
}
