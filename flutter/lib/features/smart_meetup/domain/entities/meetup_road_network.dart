import 'package:latlong2/latlong.dart';

typedef MeetupRoadEdge = ({int id, List<LatLng> points});
typedef MeetupRoadNetwork = ({int slot, List<List<MeetupRoadEdge>> batches});
