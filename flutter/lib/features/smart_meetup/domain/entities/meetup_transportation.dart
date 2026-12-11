enum MeetupTransportMode {
  car('CAR'),
  motorcycle('MOTORCYCLE'),
  bicycle('BICYCLE'),
  walking('WALKING'),
  metro('METRO'),
  publicTransportation('PUBLIC_TRANSPORTATION');

  const MeetupTransportMode(this.code);
  final String code;
}

enum MeetupTransportAvailability {
  available('AVAILABLE'),
  noRoute('NO_ROUTE'),
  unsupported('UNSUPPORTED'),
  temporarilyUnavailable('TEMPORARILY_UNAVAILABLE'),
  startingLocationRequired('STARTING_LOCATION_REQUIRED'),
  consentRequired('CONSENT_REQUIRED');

  const MeetupTransportAvailability(this.code);
  final String code;
}

typedef MeetupTransportationRequest = ({
  String sessionId,
  String calculationId,
  String placeId,
  int inputVersion,
});

class MeetupTransportationOption {
  const MeetupTransportationOption({
    required this.mode,
    required this.availability,
    required this.durationSeconds,
    required this.distanceMeters,
    required this.isBest,
  });

  final MeetupTransportMode mode;
  final MeetupTransportAvailability availability;
  final double? durationSeconds, distanceMeters;
  final bool isBest;

  bool get isAvailable => availability == MeetupTransportAvailability.available;
}
