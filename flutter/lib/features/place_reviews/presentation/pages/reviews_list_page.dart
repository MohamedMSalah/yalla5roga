import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

import '../../domain/entities/place_rating_statistics.dart';
import '../../domain/repositories/place_reviews_repository.dart';
import '../providers/place_rating_updates.dart';
import '../providers/place_reviews_provider.dart';

import 'package:yalla_5roga/features/place_reviews/presentation/widgets/place_reviews_list.dart';

class ReviewsListPage extends StatelessWidget {
  const ReviewsListPage({
    super.key,
    required this.placeId,
    required this.acceptsRatings,
    this.initialStatistics,
    this.embedded = false,
  });

  final String placeId;
  final PlaceRatingStatistics? initialStatistics;
  final bool acceptsRatings, embedded;

  @override
  Widget build(BuildContext context) {
    final owner = context.select((AuthProvider auth) => auth.user?.id);
    final canLoad = placeId.isNotEmpty && !placeId.startsWith('private:');
    final body = !canLoad
        ? ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [Text(context.l10n.placeReviewsUnavailable)],
          )
        : ChangeNotifierProvider(
            key: ValueKey((owner, placeId)),
            create: (context) => PlaceReviewsProvider(
              context.read<PlaceReviewsRepository>(),
              context.read<PlaceRatingUpdates>(),
              placeId: placeId,
              authenticated: owner != null,
              mediaUploads: context.read<MediaUploadService>(),
            )..load(),
            child: PlaceReviewsList(
              readOnly: embedded,
              acceptsRatings: acceptsRatings,
              authenticated: owner != null,
              initialStatistics: initialStatistics,
            ),
          );
    if (embedded) return body;
    return Scaffold(
      appBar: AppPageBar(title: context.l10n.placeReviews),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: body,
        ),
      ),
    );
  }
}
