import 'package:yalla_5roga/features/discover/presentation/pages/landmark_details.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_place_selection.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';

import '../../domain/entities/meetup_results.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_reachability_overlay.dart';
import '../providers/meetup_search_provider.dart';

class SmartMeetupMapCanvas extends StatelessWidget {
  const SmartMeetupMapCanvas({
    super.key,
    this.compact = false,
    this.groupMap = false,
  });

  final bool compact;
  final bool groupMap;

  @override
  Widget build(BuildContext context) {
    if (!compact &&
        !groupMap &&
        !context.select(
          (MeetupSearchProvider? search) => search?.session != null,
        )) {
      return ColoredBox(color: context.palette.surface);
    }
    final pins = context.watch<MeetupPinEntrance>();
    final selection = context.watch<MeetupMapSelection>().value;
    final interaction = context.read<MeetupMapInteraction>();
    final origins = context.select(
      (MeetupMapInteraction state) => state.origins,
    );
    final colors = context.select(
      (MeetupMapInteraction state) => state.originColors,
    );
    final picked = pins.visible
        .where((place) => place.id == selection?.placeId)
        .firstOrNull;
    final map = YallaMapView(
      controller: interaction.controller,
      onLandmark: (atlas, site) => openLandmarkDetails(context, atlas, site),
      zoom: 8,
      controlsTop: compact ? 80 : 0,
      showLocationButton: !compact && !groupMap,
      showOfflineResourcesMessage: !compact && !groupMap,
      customControls: groupMap,
      attributionTop: groupMap ? 130 : null,
      places: pins.visible,
      recentPlaces: pins.highlighted,
      personalLocations: origins,
      personalLocationColors: colors,
      participantPins: groupMap,
      pinEntrance: groupMap ? pins.entranceFrames : null,
      reachability: context.read<MeetupReachabilityOverlay>(),
      selection: YallaMapPlaceSelection(
        mode: YallaMapSelectionMode.single,
        selected: picked == null ? const [] : [picked],
        focusedId: picked?.id,
      ),
      onUserMove: interaction.gestureStarted,
      onMapTouchChanged: groupMap ? interaction.mapTouchChanged : null,
      onPlaceTap: (place) => _select(context, place.id),
      onTap: compact || groupMap
          ? (_) => context.read<MeetupMapSelection>().value = null
          : null,
      onPersonalLocationTap: (_, place) {
        if (place != null) _select(context, place.id);
      },
    );
    if (!groupMap) return map;
    return LayoutBuilder(
      builder: (context, constraints) {
        interaction.viewport = constraints.biggest;
        return map;
      },
    );
  }

  void _select(BuildContext context, String id) {
    final rows =
        context.read<MeetupSearchProvider?>()?.recommendations.value ??
        const <MeetupRecommendation>[];
    final MeetupRecommendation? row = rows
        .where((item) => item.place.id == id)
        .firstOrNull;
    if (row != null) context.read<MeetupMapSelection>().select(row);
  }
}
