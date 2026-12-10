import 'package:yalla_5roga/features/discover/data/models/suggested_place_model.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_results.dart';
import 'meetup_preferences_model.dart';

abstract final class MeetupRecommendationModel {
  static MeetupRecommendation fromJson(Map<String, dynamic> json) {
    final placeJson = json['place'] as Map<String, dynamic>;
    final place = SuggestedPlaceModel.fromJson(placeJson);
    final rank = json['rank'] as int;
    if (place.id.isEmpty ||
        place.id != json['placeId'] ||
        rank < 1 ||
        rank > MeetupDiscovery.resultLimit) {
      throw const FormatException('Invalid ranked meetup place');
    }
    final match = ((json['geographicMetrics'] as Map?)?['matchScore'] as num?)
        ?.toDouble();
    final city = placeJson['city'] as Map<String, dynamic>?;
    return MeetupRecommendation(
      city: city == null
          ? null
          : MeetupCityOption(
              city['id'] as String,
              city['name_en'] as String,
              city['name_ar'] as String,
            ),
      discoveryBatchId: json['discoveryBatchId'] as String?,
      place: place,
      rank: rank,
      ratingCount: json['ratingCount'] as int,
      averageRating: (json['averageRating'] as num?)?.toDouble(),
      budgetLevel: BudgetLevel.values.firstWhere(
        (level) =>
            MeetupPreferencesModel.enumToApi(level) == json['budgetLevel'],
      ),
      explanationCodes: List.unmodifiable(
        (json['explanationCodes'] as List).cast<String>(),
      ),
      matchScore: match != null && match.isFinite && match >= 0 && match <= 1
          ? match
          : null,
    );
  }
}
