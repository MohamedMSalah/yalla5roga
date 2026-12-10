import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/maps/reachability_map_layer.dart';

import '../../domain/entities/meetup_session.dart';
import 'meetup_search_provider.dart';

class MeetupReachabilityOverlay extends ValueNotifier<ReachabilityMapFrame?> {
  MeetupReachabilityOverlay() : super(null);

  static const _colors = [
    '#9460F2',
    '#168CC5',
    '#00A37A',
    '#DF7740',
    '#E45893',
    '#647BDE',
  ];

  static Map<String, String> colorsFor(
    MeetupSession? session,
    String? account,
  ) {
    final guests =
        session?.standaloneParticipants.where((person) => !person.isOwner) ??
        const [];
    return {
      ?account: _colors.first,
      for (final (index, _) in visibleGroupAreas(session).indexed)
        'group-member-$index': _colors[(index + 1) % _colors.length],
      for (final (index, guest) in guests.indexed)
        guest.id: _colors[(index + 1) % _colors.length],
    };
  }

  static Iterable<MeetupParticipantReadiness> visibleGroupAreas(
    MeetupSession? session,
  ) =>
      (session?.readiness?.participants ?? const <MeetupParticipantReadiness>[])
          .where(
            (member) =>
                !member.isSelf &&
                member.ready &&
                member.visibleOrigin != null &&
                (member.visibility == MeetupOriginVisibility.approximate ||
                    member.visibility == MeetupOriginVisibility.exact),
          );

  void synchronize(MeetupSearchProvider search) {
    final geometry = search.active && search.canUsePlaces && !search.running
        ? search.currentResults?.sharedGeometry
        : null;
    value = geometry == null
        ? null
        : (
            regions: [
              (coordinates: geometry, color: _colors.first, shared: true),
            ],
            roads: const [],
          );
  }
}
