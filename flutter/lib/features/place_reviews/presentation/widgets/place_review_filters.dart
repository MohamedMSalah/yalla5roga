import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_review.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_reviews_provider.dart';

class PlaceReviewFilters extends StatelessWidget {
  const PlaceReviewFilters({
    super.key,
    required this.provider,
    required this.active,
  });

  final PlaceReviewsProvider provider;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ChoiceChip(
            label: Text(l10n.discoverAllPlaces),
            selected: provider.allFilter,
            onSelected: active ? (_) => provider.changeFilter(all: true) : null,
          ),
          const SizedBox(width: AppSpacing.sm),
          ChoiceChip(
            label: Text(l10n.placeMostRecent),
            selected:
                !provider.allFilter &&
                provider.sort == PlaceReviewSort.recent &&
                provider.rating == null,
            onSelected: active ? (_) => provider.changeFilter() : null,
          ),
          const SizedBox(width: AppSpacing.sm),
          ChoiceChip(
            label: Text(l10n.placeHighestRated),
            selected:
                provider.sort == PlaceReviewSort.highest &&
                provider.rating == null,
            onSelected: active
                ? (_) => provider.changeFilter(sort: PlaceReviewSort.highest)
                : null,
          ),
          const SizedBox(width: AppSpacing.sm),
          ChoiceChip(
            label: Text(l10n.placeLowestRated),
            selected:
                provider.sort == PlaceReviewSort.lowest &&
                provider.rating == null,
            onSelected: active
                ? (_) => provider.changeFilter(sort: PlaceReviewSort.lowest)
                : null,
          ),
          const SizedBox(width: AppSpacing.sm),
          ChoiceChip(
            label: Text(l10n.placeWithPhotos),
            selected: provider.withPhotos,
            onSelected: active
                ? (_) => provider.changeFilter(withPhotos: true)
                : null,
          ),
          for (var stars = 5; stars >= 1; stars--) ...[
            const SizedBox(width: AppSpacing.sm),
            ChoiceChip(
              label: Text('${l10n.n(stars)} ★'),
              selected: provider.rating == stars,
              onSelected: active
                  ? (_) => provider.changeFilter(rating: stars)
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}
