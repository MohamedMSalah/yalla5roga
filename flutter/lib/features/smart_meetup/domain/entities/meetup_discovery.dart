import 'meetup_preferences.dart';
import 'meetup_results.dart';

enum MeetupSearchStatus {
  running,
  completed,
  partial,
  exhausted,
  temporaryRoutingFailure,
  failed,
  cancelled,
  limitReached,
  superseded,
  expired;

  bool get ended => this == expired || this == superseded;
}

enum MeetupDiscoveryStage {
  started('search_started'),
  scanningCities('expansion_started'),
  cityScopeReady('expansion_geometry_ready'),
  candidatesSelected('candidates_selected'),
  routingStarted('routing_started'),
  routingProgress('routing_progress');

  const MeetupDiscoveryStage(this.wireValue);
  final String wireValue;

  static MeetupDiscoveryStage? fromWire(Object? value) =>
      values.where((stage) => stage.wireValue == value).firstOrNull;
}

class MeetupDiscovery {
  const MeetupDiscovery({
    required this.id,
    required this.batchId,
    required this.latestBatchId,
    required this.inputVersion,
    required this.status,
    required this.resultCount,
    required this.maxResults,
    required this.preferences,
    this.batchSequence = 1,
    this.stage,
    this.recommendations = const [],
  });

  static const resultLimit = 50;

  final String id, batchId, latestBatchId;
  final int inputVersion, resultCount, maxResults, batchSequence;
  final MeetupSearchStatus status;
  final MeetupDiscoveryStage? stage;
  final MeetupPreferences preferences;
  final List<MeetupRecommendation> recommendations;

  bool get atLimit =>
      status == MeetupSearchStatus.limitReached || resultCount >= maxResults;
}

sealed class MeetupSearchCommand {
  const MeetupSearchCommand();

  const factory MeetupSearchCommand.start(String key) = StartMeetupSearch;
  const factory MeetupSearchCommand.restart(
    String key,
    MeetupPreferences? preferences,
  ) = RestartMeetupSearch;
  const factory MeetupSearchCommand.more(
    String key,
    String searchId,
    String after,
  ) = MoreMeetupSearch;
  const factory MeetupSearchCommand.cancel(String searchId, String batchId) =
      CancelMeetupSearch;
}

class StartMeetupSearch extends MeetupSearchCommand {
  const StartMeetupSearch(this.key);
  final String key;
}

class RestartMeetupSearch extends MeetupSearchCommand {
  const RestartMeetupSearch(this.key, this.preferences);
  final String key;
  final MeetupPreferences? preferences;
}

class MoreMeetupSearch extends MeetupSearchCommand {
  const MoreMeetupSearch(this.key, this.searchId, this.after);
  final String key, searchId, after;
}

class CancelMeetupSearch extends MeetupSearchCommand {
  const CancelMeetupSearch(this.searchId, this.batchId);
  final String searchId, batchId;
}
