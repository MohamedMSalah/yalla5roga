typedef ReachableGeometry = List<List<List<List<double>>>>;

typedef MeetupParticipantRegion = ({
  String participantId,
  ReachableGeometry geometry,
});

typedef MeetupRoadEdge = ({int id, List<List<double>> coordinates});
typedef MeetupRoadNetwork = ({int slot, List<List<MeetupRoadEdge>> batches});

class MeetupExpansion {
  const MeetupExpansion({this.contours = const [], this.networks = const []});

  final List<MeetupReachableContour> contours;
  final List<MeetupRoadNetwork> networks;
}

class MeetupReachableContour {
  const MeetupReachableContour({
    required this.step,
    required this.contourMinutes,
    required this.participantRegions,
    required this.sharedGeometry,
  });

  final int step, contourMinutes;
  final List<MeetupParticipantRegion> participantRegions;
  final ReachableGeometry? sharedGeometry;
}
