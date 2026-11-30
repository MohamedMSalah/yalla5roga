import 'package:yalla_5roga/features/discover/data/models/suggested_place_model.dart';

import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';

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
        rank > 10) {
      throw const FormatException('Invalid ranked meetup place');
    }
    // A later privacy policy may explicitly release these public fields.
    final statistics = json['travelStatistics'] as Map<String, dynamic>?;
    final minutes = statistics?['averageDurationMinutes'] as int?;
    final match = (json['matchScore'] as num?)?.toDouble();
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
      travelEstimates: List.unmodifiable([
        for (final estimate
            in (json['travelEstimates'] as List? ?? const [])
                .whereType<Map<String, dynamic>>())
          if (estimate['place_id'] == place.id &&
              estimate['participant_id'] is String)
            (
              participantId: estimate['participant_id'] as String,
              mode: TransportationMode.values
                  .where((mode) => mode.code == estimate['transportation_mode'])
                  .firstOrNull,
              seconds: estimate['status'] == 'REACHABLE'
                  ? _measurement(
                      estimate['duration_seconds'] ??
                          json['myTravelTimeSeconds'],
                    )
                  : null,
              meters: estimate['status'] == 'REACHABLE'
                  ? _measurement(
                      estimate['distance_meters'] ??
                          json['myRoadDistanceMeters'],
                    )
                  : null,
            ),
      ]),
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
      averageDurationMinutes: minutes != null && minutes > 0 ? minutes : null,
      matchScore: match != null && match.isFinite && match >= 0 && match <= 100
          ? match
          : null,
    );
  }

  static double? _measurement(Object? value) =>
      value is num && value.isFinite && value >= 0 ? value.toDouble() : null;
}
