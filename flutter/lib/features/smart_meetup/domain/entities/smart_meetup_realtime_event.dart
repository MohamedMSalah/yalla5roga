import 'meetup_discovery.dart';

enum SmartMeetupChange {
  sessionUpdated('SESSION_UPDATED'),
  sessionExpired('SESSION_EXPIRED'),
  readinessChanged('READINESS_CHANGED'),
  preferencesChanged('PREFERENCES_CHANGED'),
  resultsInvalidated('RESULTS_INVALIDATED'),
  calculationCompleted('CALCULATION_COMPLETED'),
  subscriptionRevoked(null),
  discovery(null);

  const SmartMeetupChange(this.wireValue);
  final String? wireValue;

  String get topic =>
      'smart_meetup:${(wireValue ?? 'SUBSCRIPTION_REVOKED').toLowerCase()}';
}

class SmartMeetupRealtimeEvent {
  const SmartMeetupRealtimeEvent({
    required this.sessionId,
    required this.change,
    this.inputVersion,
    this.calculationAttempt,
    this.searchId,
    this.batchId,
    this.discoveryStage,
  });

  final String sessionId;
  final SmartMeetupChange change;
  final int? inputVersion;
  final int? calculationAttempt;
  final String? searchId, batchId;
  final String? discoveryStage;

  static final discoveryStages = List<String>.unmodifiable([
    for (final stage in MeetupDiscoveryStage.values) stage.wireValue,
    'batch_results_ready',
    'search_completed',
    'search_failed',
    'search_deadline_reached',
    'search_cancelled',
    'search_exhausted',
    'search_limit_reached',
  ]);

  static SmartMeetupRealtimeEvent? fromDiscovery(
    String stage,
    Map<String, dynamic> payload,
  ) {
    final session = payload['sessionId'];
    final search = payload['searchId'];
    final batch = payload['batchId'];
    final version = payload['inputVersion'];
    if (payload['stage'] != stage ||
        session is! String ||
        session.isEmpty ||
        search is! String ||
        search.isEmpty ||
        batch is! String ||
        batch.isEmpty ||
        version is! int ||
        version < 1) {
      return null;
    }
    return SmartMeetupRealtimeEvent(
      sessionId: session,
      change: SmartMeetupChange.discovery,
      inputVersion: version,
      searchId: search,
      batchId: batch,
      discoveryStage: stage,
    );
  }

  static SmartMeetupRealtimeEvent? fromMessage(
    SmartMeetupChange change,
    Map<String, dynamic> payload,
  ) {
    final sessionId = payload['sessionId'];
    if (sessionId is! String || sessionId.isEmpty) return null;
    if (change == SmartMeetupChange.subscriptionRevoked) {
      return SmartMeetupRealtimeEvent(sessionId: sessionId, change: change);
    }
    final version = payload['inputVersion'];
    final attempt = payload['calculationAttempt'];
    if (payload['changeType'] != change.wireValue ||
        version is! int ||
        version < 1) {
      return null;
    }
    final calculationEvent =
        change == SmartMeetupChange.resultsInvalidated ||
        change == SmartMeetupChange.calculationCompleted;
    if (calculationEvent && (attempt is! int || attempt < 1)) return null;
    return SmartMeetupRealtimeEvent(
      sessionId: sessionId,
      change: change,
      inputVersion: version,
      calculationAttempt: attempt is int ? attempt : null,
    );
  }
}
