import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:yalla_5roga/core/maps/location_repository.dart';
import 'package:yalla_5roga/core/maps/location_search_provider.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_search_field.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_location_editor_map.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

class SavedLocationAddressPicker extends StatelessWidget {
  const SavedLocationAddressPicker({
    super.key,
    required this.busy,
    required this.search,
    required this.mapKey,
    required this.mapController,
    required this.initialCenter,
    required this.point,
    required this.pinIcon,
    required this.query,
    required this.onSelected,
    required this.onMapMoved,
    required this.onGps,
    required this.onClear,
    required this.onHit,
  });

  final bool busy;
  final LocationSearchProvider search;
  final GlobalKey mapKey;
  final YallaMapController mapController;
  final LatLng initialCenter;
  final LatLng? point;
  final IconData pinIcon;
  final TextEditingController query;
  final ValueChanged<LatLng> onSelected;
  final VoidCallback onMapMoved;
  final VoidCallback onGps;
  final VoidCallback onClear;
  final ValueChanged<LocationHit> onHit;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final height = (MediaQuery.sizeOf(context).height * .38)
        .clamp(250.0, 360.0)
        .toDouble();
    final map = SizedBox(
      key: mapKey,
      height: height,
      child: SavedLocationEditorMap(
        controller: mapController,
        initialCenter: initialCenter,
        point: point,
        icon: pinIcon,
        enabled: !busy,
        onSelected: onSelected,
        onMapMoved: onMapMoved,
        onGps: busy ? null : onGps,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: search,
          builder: (context, _) => AppSearchField(
            controller: query,
            hint: l.savedLocationSearch,
            enabled: !busy,
            onChanged: search.search,
            onClear: query.text.isEmpty || busy ? null : onClear,
          ),
        ),
        const SizedBox(height: 8),
        Stack(
          children: [
            map,
            ListenableBuilder(
              listenable: search,
              builder: (context, _) {
                if (query.text.trim().length < 2) {
                  return const SizedBox.shrink();
                }
                return PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  child: SavedLocationsSurface(
                    padding: EdgeInsets.zero,
                    child: search.busy
                        ? const LinearProgressIndicator()
                        : search.failed || search.hits.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              search.failed
                                  ? l.savedLocationSearchUnavailable
                                  : l.noPlaceResults,
                            ),
                          )
                        : ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: height * .82,
                            ),
                            child: ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              shrinkWrap: true,
                              children: [
                                for (final hit in search.hits.take(5))
                                  ListTile(
                                    leading: const Icon(Icons.place_outlined),
                                    title: Text(hit.name),
                                    subtitle: _searchSubtitle(hit),
                                    onTap: busy ? null : () => onHit(hit),
                                  ),
                                if (search.attribution case final attribution?)
                                  Padding(
                                    padding:
                                        const EdgeInsetsDirectional.fromSTEB(
                                          16,
                                          0,
                                          16,
                                          8,
                                        ),
                                    child: Text(
                                      attribution,
                                      style: context.texts.labelSmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(l.savedLocationSelectionHint, style: context.texts.bodySmall),
      ],
    );
  }

  Widget? _searchSubtitle(LocationHit hit) {
    final details = {
      hit.address ?? hit.area,
      ?hit.governorate,
    }.where((value) => value.isNotEmpty);
    return details.isEmpty ? null : Text(details.join(', '));
  }
}
