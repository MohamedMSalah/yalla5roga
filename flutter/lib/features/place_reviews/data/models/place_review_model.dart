import '../../domain/entities/place_review.dart';

abstract final class PlaceReviewModel {
  static PlaceReview fromJson(Map<String, dynamic> json) => PlaceReview(
    id: json['id'] as String,
    placeId: json['placeId'] as String,
    rating: json['rating'] as int,
    text: json['reviewText'] as String?,
    reviewerName: (json['reviewer'] as Map<String, dynamic>)['name'] as String,
    avatarUrl:
        (json['reviewer'] as Map<String, dynamic>)['avatarUrl'] as String?,
    images: [
      for (final row in (json['images'] as List? ?? const []).whereType<Map>())
        if (row['mediaId'] is String && row['url'] is String)
          ReviewPhoto(
            mediaId: row['mediaId'] as String,
            url: row['url'] as String,
          ),
    ],
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    isMine: json['isMine'] as bool,
    hidden: json['moderationStatus'] == 'hidden',
  );
}
