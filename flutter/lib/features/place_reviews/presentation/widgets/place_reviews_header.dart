import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_rating_statistics.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_reviews_provider.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/place_review_filters.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/rating_distribution_widget.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/rating_stars_widget.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';

class PlaceReviewsHeader extends StatelessWidget {
  const PlaceReviewsHeader({
    super.key,
    required this.provider,
    required this.stats,
    required this.acceptsRatings,
    required this.authenticated,
    required this.active,
    required this.onDelete,
    required this.onEdit,
    required this.onManageBlocks,
  });

  final PlaceReviewsProvider provider;
  final PlaceRatingStatistics? stats;
  final bool acceptsRatings;
  final bool authenticated;
  final bool active;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final VoidCallback onManageBlocks;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mine = provider.mine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        RatingsSummaryWidget(placeId: provider.placeId, statistics: stats),
        if (stats case final statistics?)
          RatingDistributionWidget(statistics: statistics),
        if (provider.ratingFailure case final error?)
          Text(FailureMessageMapper.localize(error, l10n)),
        if (mine != null) ...[
          Text(l10n.placeYourRating, style: context.texts.titleMedium),
          RatingStarsWidget(rating: mine.rating),
          if (mine.hidden) Text(l10n.placeHiddenRating),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (acceptsRatings && authenticated)
                OutlinedButton(
                  onPressed: active ? onEdit : null,
                  child: Text(l10n.placeEditRating),
                ),
              TextButton(
                onPressed: active ? onDelete : null,
                child: Text(l10n.placeDeleteRating),
              ),
            ],
          ),
        ] else if (acceptsRatings && authenticated)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: active && provider.ratingFailure == null
                  ? onEdit
                  : null,
              icon: const Icon(Icons.star_outline_rounded),
              label: Text(l10n.placeRateThis),
            ),
          ),
        if (!acceptsRatings) Text(l10n.placeRatingsClosed),
        const Divider(),
        PlaceReviewFilters(provider: provider, active: active),
        Wrap(
          spacing: AppSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.placeWrittenReviews, style: context.texts.titleMedium),
            if (authenticated)
              TextButton(
                onPressed: active ? onManageBlocks : null,
                child: Text(l10n.placeBlockedAuthors),
              ),
          ],
        ),
        if (provider.loading || provider.mutating)
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: CircularProgressIndicator(),
          )
        else if (provider.reviews.isEmpty && provider.reviewsFailure == null)
          Text(l10n.placeBeFirstToReview),
      ],
    );
  }
}
