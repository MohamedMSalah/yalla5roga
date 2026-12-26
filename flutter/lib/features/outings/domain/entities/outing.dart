import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_result_handoff_model.dart';

/// Core outing entity (UI historically called this [HeroSlide]).
class Outing {
  const Outing({
    required this.id,
    required this.image,
    required this.title,
    required this.meta,
    required this.date,
    this.time = '',
    this.going = 0,
    this.groupId,
    this.location,
    this.occasion = OutingOccasion.none,
    this.type = OutingType.group,
    this.guestIds = const [],
    this.guestPhones = const [],
    this.createRequestKey,
    this.meetupSelection,
    this.status = OutingStatus.draft,
    this.statusKnown = true,
    this.votePlaces = const [],
    this.voteDeadlineHours,
    this.voteEndsAt,
    this.suggestedBy,
    this.scheduledAt,
    this.endsAt,
    this.createdById,
  });

  final String id;
  final String image;
  final String title;

  /// Display meta line (derived from location/time when possible).
  final String meta;

  /// Display date string (sourced from [scheduledAt] when possible).
  final String date;
  final String time;
  final int going;
  final String? groupId;
  final PlaceLocation? location;
  final OutingOccasion occasion;
  final OutingType type;
  final List<String> guestIds;
  final List<String> guestPhones;
  final String? createRequestKey;
  final MeetupResultHandoffModel? meetupSelection;
  final OutingStatus status;

  /// Presentation only. An unknown wire value still uses the existing domain fallback.
  final bool statusKnown;

  /// Places the group can vote on (2+ when status is voting).
  final List<Place> votePlaces;

  /// Hours the creator set for the vote countdown.
  final int? voteDeadlineHours;
  final DateTime? voteEndsAt;

  /// Display name of who suggested the places (group suggest flow).
  final String? suggestedBy;

  /// When the outing is scheduled (source of truth for past / chat closed).
  final DateTime? scheduledAt;
  final DateTime? endsAt;

  /// Chat stays open this long after [scheduledAt].
  static const Duration chatOpenAfterStart = Duration(hours: 2);

  /// Member/user id of the creator (auto attendance = going).
  final String? createdById;

  String get coverUrl => image;

  int get goingCount => going;

  bool get hasVotePlaces => votePlaces.length >= 2;

  /// Primary vibe from the first vote place (food fallback).
  OutingVibe get primaryVibe =>
      votePlaces.isNotEmpty ? votePlaces.first.vibe : OutingVibe.food;

  /// Localized date · time line for cards (empty when both are blank).
  String dateTimeLine(String Function(String) digits) {
    final dateText = date.trim();
    final timeText = time.trim();
    if (dateText.isEmpty && timeText.isEmpty) return '';
    if (timeText.isEmpty) return digits(dateText);
    if (dateText.isEmpty) return digits(timeText);
    return digits('$dateText · $timeText');
  }

  /// True when status is past or [scheduledAt] has passed.
  bool get isPastOuting => isPastAt(DateTime.now());

  bool isPastAt(DateTime now) =>
      status == OutingStatus.past || (scheduledAt?.isAfter(now) == false);

  /// Chat unlocks once at least one place has been suggested.
  bool get hasSuggestedPlaces => votePlaces.isNotEmpty || location != null;

  /// Outing chat can be opened (read or write) after a suggestion exists.
  bool get canOpenChat => hasSuggestedPlaces;

  /// When sending closes: [scheduledAt] + [chatOpenAfterStart].
  DateTime? get chatClosesAt {
    final at = scheduledAt;
    if (at == null) return null;
    return at.add(chatOpenAfterStart);
  }

  /// True when the composer should lock (read-only history remains).
  bool get isChatClosed {
    if (status == OutingStatus.cancelled || status == OutingStatus.past) {
      return true;
    }
    if (chatClosesAt?.isAfter(DateTime.now()) == false) return true;
    // Chat is available from creation (draft/voting/confirmed).
    if (status == OutingStatus.draft ||
        status == OutingStatus.voting ||
        status == OutingStatus.confirmed) {
      return false;
    }
    return isPastOuting;
  }

  /// Final location is hidden while place voting is still open.
  bool get isLocationHidden =>
      status == OutingStatus.voting && location == null;

  List<String> get _dateParts {
    return date
        .replaceAll(',', ' ')
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
  }

  String get calendarDay => _dateParts.length >= 2 ? _dateParts[1] : date;

  String get calendarMonth => _dateParts.length >= 3 ? _dateParts.last : '';

  Outing copyWith({
    String? id,
    String? image,
    String? title,
    String? meta,
    String? date,
    String? time,
    int? going,
    String? groupId,
    PlaceLocation? location,
    bool clearLocation = false,
    OutingOccasion? occasion,
    OutingType? type,
    List<String>? guestIds,
    OutingStatus? status,
    List<Place>? votePlaces,
    int? voteDeadlineHours,
    DateTime? voteEndsAt,
    String? suggestedBy,
    DateTime? scheduledAt,
    String? createdById,
  }) {
    return Outing(
      id: id ?? this.id,
      image: image ?? this.image,
      title: title ?? this.title,
      meta: meta ?? this.meta,
      date: date ?? this.date,
      time: time ?? this.time,
      going: going ?? this.going,
      groupId: groupId ?? this.groupId,
      location: clearLocation ? null : (location ?? this.location),
      occasion: occasion ?? this.occasion,
      type: type ?? this.type,
      guestIds: guestIds ?? this.guestIds,
      guestPhones: guestPhones,
      createRequestKey: createRequestKey,
      meetupSelection: meetupSelection,
      status: status ?? this.status,
      statusKnown: status != null || statusKnown,
      votePlaces: votePlaces ?? this.votePlaces,
      voteDeadlineHours: voteDeadlineHours ?? this.voteDeadlineHours,
      voteEndsAt: voteEndsAt ?? this.voteEndsAt,
      suggestedBy: suggestedBy ?? this.suggestedBy,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      endsAt: endsAt,
      createdById: createdById ?? this.createdById,
    );
  }
}

/// Backward-compatible alias used across existing UI.
typedef HeroSlide = Outing;
