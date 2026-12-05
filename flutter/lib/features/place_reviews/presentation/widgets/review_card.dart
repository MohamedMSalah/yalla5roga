import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/core/widgets/full_screen_photo_gallery.dart';

import '../../domain/entities/place_review.dart';
import 'rating_stars_widget.dart';

enum ReviewAction { report, block }

class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review, this.onAction});

  final PlaceReview review;
  final ValueChanged<ReviewAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipOval(
                  child: AppNetworkImage.avatar(
                    url: review.avatarUrl ?? '',
                    width: 42,
                    height: 42,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        review.reviewerName,
                        style: context.texts.titleSmall,
                      ),
                      Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(review.createdAt.toLocal()),
                        style: context.texts.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (!review.isMine && onAction != null)
                  PopupMenuButton<ReviewAction>(
                    tooltip: l10n.placeReviewActions,
                    onSelected: onAction,
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: ReviewAction.report,
                        child: Text(l10n.placeReportReview),
                      ),
                      PopupMenuItem(
                        value: ReviewAction.block,
                        child: Text(l10n.placeBlockAuthor),
                      ),
                    ],
                  ),
              ],
            ),
            RatingStarsWidget(rating: review.rating),
            if (review.text case final text?) Text(text),
            if (review.images.isNotEmpty)
              SizedBox(
                height: 84,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: review.images.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (context, index) => InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FullScreenPhotoGallery(
                          title: l10n.placeReviews,
                          images: review.images
                              .map((photo) => photo.url)
                              .toList(),
                          initialIndex: index,
                        ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.small),
                      child: AppNetworkImage(
                        url: review.images[index].url,
                        width: 84,
                        height: 84,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
