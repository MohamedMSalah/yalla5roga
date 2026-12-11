import '../../domain/entities/meetup_discovery.dart';
import '../../domain/entities/meetup_results.dart';
import 'meetup_preferences_model.dart';
import 'meetup_reachability_model.dart';
import 'meetup_recommendation_model.dart';

abstract final class MeetupDiscoveryModel {
  static MeetupDiscovery fromJson(Map<String, dynamic> json) {
    final batch = json['batch'] as Map<String, dynamic>;
    final preferences = json['preferences'] as Map<String, dynamic>?;
    final limit = (json['maxResults'] as int).clamp(
      1,
      MeetupDiscovery.resultLimit,
    );
    final rows = <String, MeetupRecommendation>{};
    for (final raw in (json['recommendations'] as List? ?? const [])) {
      if (rows.length == limit) break;
      final row = MeetupRecommendationModel.fromJson(
        raw as Map<String, dynamic>,
      );
      if (row.discoveryBatchId == null) {
        throw const FormatException('Incomplete discovery recommendation');
      }
      rows.putIfAbsent(row.place.id, () => row);
    }
    return MeetupDiscovery(
      id: json['searchId'] as String,
      batchId: batch['batchId'] as String,
      latestBatchId: json['latestBatchId'] as String,
      inputVersion: (json['inputVersion'] ?? batch['inputVersion']) as int,
      batchInputVersion: batch['inputVersion'] as int?,
      batchSequence: batch['sequence'] as int,
      stage: MeetupDiscoveryStage.fromWire(batch['stage']),
      failureCode: batch['failureCode'] as String?,
      areaIds: Set.unmodifiable(
        (json['areaIds'] as List? ?? const []).cast<String>(),
      ),
      locationParticipantCount: json['locationParticipantCount'] as int?,
      excludedParticipantCount: json['excludedParticipantCount'] as int?,
      sharedGeometry: MeetupReachabilityModel.readGeometry(
        json['sharedGeometry'],
      ),
      status: MeetupSearchStatus.values.firstWhere(
        (status) => MeetupPreferencesModel.enumToApi(status) == json['status'],
      ),
      resultCount: (json['resultCount'] as int).clamp(0, limit),
      maxResults: limit,
      preferences: preferences == null
          ? null
          : MeetupPreferencesModel.fromJson(preferences),
      canManage: json['canManage'] as bool? ?? true,
      recommendations: List.unmodifiable(rows.values),
    );
  }
}
