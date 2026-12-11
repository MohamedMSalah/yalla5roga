import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_rating_statistics.dart';
import 'package:yalla_5roga/features/place_reviews/domain/entities/place_review.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_rating_updates.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_reviews_provider.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/blocked_review_authors_dialog.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/place_reviews_header.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/report_review_dialog.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/review_card.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/submit_review_bottom_sheet.dart';

class PlaceReviewsList extends StatelessWidget {
  const PlaceReviewsList({
    super.key,
    required this.acceptsRatings,
    required this.authenticated,
    this.initialStatistics,
    this.readOnly = false,
  });

  final PlaceRatingStatistics? initialStatistics;
  final bool acceptsRatings;
  final bool authenticated;
  final bool readOnly;

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(title),
            ),
          ],
        ),
      ) ??
      false;

  void _feedback(BuildContext context, Failure? failure, {String? success}) {
    if (!context.mounted) return;
    final text = failure == null
        ? success
        : FailureMessageMapper.localize(failure, context.l10n);
    if (text != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _delete(
    BuildContext context,
    PlaceReviewsProvider provider,
  ) async {
    final l10n = context.l10n;
    if (await _confirm(
          context,
          l10n.placeDeleteRating,
          l10n.placeDeleteRatingPrompt,
        ) &&
        context.mounted) {
      final result = await provider.remove();
      if (context.mounted) _feedback(context, result);
    }
  }

  Future<void> _act(
    BuildContext context,
    PlaceReviewsProvider provider,
    PlaceReview review,
    ReviewAction action,
  ) async {
    final l10n = context.l10n;
    switch (action) {
      case ReviewAction.report:
        final sent = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) =>
              ReportReviewDialog(provider: provider, review: review),
        );
        if (context.mounted && sent == true) {
          _feedback(context, null, success: l10n.placeReportSent);
        }
      case ReviewAction.block:
        if (await _confirm(
              context,
              l10n.placeBlockAuthor,
              l10n.placeBlockAuthorPrompt,
            ) &&
            context.mounted) {
          final result = await provider.block(review);
          if (context.mounted) _feedback(context, result);
        }
    }
  }

  void _manageBlocks(BuildContext context, PlaceReviewsProvider provider) {
    provider.loadBlocks();
    showDialog<void>(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: provider,
        child: const BlockedReviewAuthorsDialog(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PlaceReviewsProvider>();
    final l10n = context.l10n;
    final active = !provider.loading && !provider.mutating;
    final stats = context.select<PlaceRatingUpdates, PlaceRatingStatistics?>(
      (updates) => updates.forPlace(
        provider.placeId,
        provider.statistics ?? initialStatistics,
      ),
    );
    final offline =
        provider.reviewsFailure is NetworkFailure ||
        context.select(
          (AppSyncProvider? sync) => sync?.status == SyncStatus.offline,
        );
    final header = readOnly
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (offline)
                AppEmptyState(
                  icon: Icons.cloud_off_outlined,
                  message: provider.reviews.isEmpty
                      ? l10n.placeReviewsOffline
                      : l10n.offlineStatus,
                  compact: true,
                )
              else if (provider.loading && provider.reviews.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (provider.reviews.isEmpty &&
                  provider.reviewsFailure == null)
                AppEmptyState(
                  icon: Icons.chat_bubble_outline,
                  message: l10n.placeNoReviews,
                  compact: true,
                ),
            ],
          )
        : PlaceReviewsHeader(
            provider: provider,
            stats: stats,
            acceptsRatings: acceptsRatings,
            authenticated: authenticated,
            active: active,
            onDelete: () => _delete(context, provider),
            onEdit: () => SubmitReviewBottomSheet.show(context, provider),
            onManageBlocks: () => _manageBlocks(context, provider),
          );

    final itemCount = provider.reviews.length;
    return RefreshIndicator(
      onRefresh: provider.load,
      child: ListView.builder(
        key: PageStorageKey('place-reviews-${provider.placeId}'),
        padding: const EdgeInsets.all(AppSpacing.xl),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: itemCount + 2,
        itemBuilder: (context, index) {
          if (index == 0) return header;
          if (index <= itemCount) {
            final review = provider.reviews[index - 1];
            return Column(
              children: [
                ReviewCard(
                  key: ValueKey(review.id),
                  review: review,
                  onAction: !readOnly && active && authenticated
                      ? (action) => _act(context, provider, review, action)
                      : null,
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (provider.reviewsFailure case final error?
                  when !readOnly || !offline)
                Text(FailureMessageMapper.localize(error, l10n)),
              if ((!readOnly || !offline) &&
                  (provider.reviewsFailure != null ||
                      (!readOnly && provider.ratingFailure != null)))
                TextButton(
                  onPressed: active ? provider.load : null,
                  child: Text(l10n.catalogRetry),
                )
              else if (provider.hasMore && !offline)
                TextButton(
                  onPressed: active && !provider.loadingPage
                      ? provider.loadMore
                      : null,
                  child: Text(
                    provider.loadingPage
                        ? l10n.placeLoadingReviews
                        : l10n.placeMoreReviews,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
