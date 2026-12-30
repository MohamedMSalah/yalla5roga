enum RoadBranchTier {
  primary,
  secondary;

  static RoadBranchTier fromWire(Object? value) =>
      value == 'primary' ? primary : secondary;
}

class MeetupRoadOrigin {
  const MeetupRoadOrigin({
    required this.originKey,
    required this.latitude,
    required this.longitude,
    required this.visibility,
  });

  final String originKey;
  final double latitude;
  final double longitude;
  final String visibility;
}

class RoadNetworkSegment {
  const RoadNetworkSegment({
    required this.id,
    required this.originKey,
    required this.parentId,
    required this.tier,
    required this.depth,
    required this.shared,
    required this.startProgress,
    required this.endProgress,
    required this.coordinates,
  });

  final String id;
  final String originKey;
  final String? parentId;
  final RoadBranchTier tier;
  final int depth;
  final bool shared;
  final double startProgress;
  final double endProgress;
  final List<List<double>> coordinates;
}

class MeetupRoadNetwork {
  const MeetupRoadNetwork({
    required this.available,
    required this.inputVersion,
    required this.convergenceCenter,
    required this.origins,
    required this.segments,
  });

  static const empty = MeetupRoadNetwork(
    available: false,
    inputVersion: 0,
    convergenceCenter: null,
    origins: [],
    segments: [],
  );

  final bool available;
  final int inputVersion;
  final ({double latitude, double longitude})? convergenceCenter;
  final List<MeetupRoadOrigin> origins;
  final List<RoadNetworkSegment> segments;
}
