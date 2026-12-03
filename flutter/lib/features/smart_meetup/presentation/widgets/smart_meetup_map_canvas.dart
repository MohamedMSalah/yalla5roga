import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';

import '../../domain/entities/meetup_results.dart';
import '../providers/meetup_map_route_provider.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_reachability_overlay.dart';
import '../providers/meetup_search_provider.dart';

class SmartMeetupMapCanvas extends StatelessWidget {
  const SmartMeetupMapCanvas({super.key});

  @override
  Widget build(BuildContext context) {
    final visible = context.select(
      (MeetupSearchProvider search) => search.session != null,
    );
    if (!visible) return ColoredBox(color: context.palette.surface);
    final pins = context.watch<MeetupPinEntrance>();
    final selection = context.watch<MeetupMapSelection>().value;
    final interaction = context.read<MeetupMapInteraction>();
    final origins = context.select(
      (MeetupMapInteraction state) => state.origins,
    );
    final colors = context.select(
      (MeetupMapInteraction state) => state.originColors,
    );
    final route = context.select(
      (MeetupMapRouteProvider state) => state.overlay,
    );
    final picked = pins.visible
        .where((place) => place.id == selection?.placeId)
        .firstOrNull;
    return YallaMapView(
      controller: interaction.controller,
      zoom: 8,
      controlsTop: 0,
      places: pins.visible,
      recentPlaces: pins.highlighted,
      personalLocations: origins,
      personalLocationColors: colors,
      personalRoute: route,
      reachability: context.read<MeetupReachabilityOverlay>(),
      selection: YallaMapPlaceSelection(
        mode: YallaMapSelectionMode.single,
        selected: picked == null ? const [] : [picked],
        focusedId: picked?.id,
      ),
      onUserMove: interaction.gestureStarted,
      onPlaceTap: (place) => _select(context, place.id),
      onPersonalLocationTap: (_, place) {
        if (place != null) _select(context, place.id);
      },
    );
  }

  void _select(BuildContext context, String id) {
    final rows = context.read<MeetupSearchProvider>().recommendations.value;
    final MeetupRecommendation? row = rows
        .where((item) => item.place.id == id)
        .firstOrNull;
    if (row != null) context.read<MeetupMapSelection>().select(row);
  }
}
