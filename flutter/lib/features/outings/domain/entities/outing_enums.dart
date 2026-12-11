export 'package:yalla_5roga/core/places/outing_vibe.dart';

enum OutingOccasion { none, birthday, wedding, celebration, other }

/// Server-stored outing kind (`outings.type`).
enum OutingType { group, specialEvent }

/// Product lifecycle + post-event terminal.
enum OutingStatus { draft, voting, confirmed, cancelled, past }

/// Attendance is independent of place voting.
/// [unset] represents the read-only no_response default (no RSVP row yet).
/// It is never submitted as an attendance write.
enum AttendanceStatus { going, notGoing, maybe, unset }
