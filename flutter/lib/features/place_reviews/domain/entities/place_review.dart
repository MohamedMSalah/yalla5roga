import 'place_rating_statistics.dart';

enum ReviewReportReason { spam, harassment, inappropriate, offTopic, other }

enum PlaceReviewSort { recent, highest, lowest }

class PlaceReview {
  const PlaceReview({
    required this.id,
    required this.placeId,
    required this.rating,
    required this.reviewerName,
    required this.createdAt,
    required this.updatedAt,
    required this.isMine,
    this.text,
    this.avatarUrl,
    this.images = const [],
    this.hidden = false,
  });

  final String id, placeId, reviewerName;
  final int rating;
  final DateTime createdAt, updatedAt;
  final String? text;
  final String? avatarUrl;
  final List<ReviewPhoto> images;
  final bool isMine, hidden;
}

class ReviewPhoto {
  const ReviewPhoto({required this.mediaId, required this.url});
  final String mediaId, url;
}

class ReviewPage<T> {
  const ReviewPage(this.items, this.nextCursor);

  final List<T> items;
  final String? nextCursor;
}

class PlaceReviewMutation {
  const PlaceReviewMutation(this.review, this.statistics);

  final PlaceReview? review;
  final PlaceRatingStatistics statistics;
}

class BlockedReviewAuthor {
  const BlockedReviewAuthor(this.id, this.name);

  final String id, name;
}
