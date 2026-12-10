import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_mode_selector.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import 'saved_locations_design.dart';

class DefaultStartingLocationTile extends StatelessWidget {
  const DefaultStartingLocationTile({
    super.key,
    required this.location,
    required this.onSelect,
    this.personalLocation,
    this.onClear,
    this.onTransportationChanged,
  });

  final DefaultStartingLocation? location;
  final SavedLocation? personalLocation;
  final VoidCallback? onSelect;
  final VoidCallback? onClear;
  final ValueChanged<TransportationMode?>? onTransportationChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final selected = location;
    final palette = context.palette;
    return SavedLocationsSurface(
      feature: true,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.defaultStartingLocation,
                        style: TextStyle(color: palette.textSecondary),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        selected?.name ?? l.startingLocationSetupRequired,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (selected != null)
                        Text(
                          personalLocation?.address ??
                              selected.approximateArea ??
                              l.startingPointSelected,
                          style: TextStyle(color: palette.textSecondary),
                        ),
                    ],
                  ),
                ),
                if (MediaQuery.textScalerOf(context).scale(16) < 23)
                  SavedLocationPreviewArt(
                    icon:
                        personalLocation?.type.icon ??
                        Icons.location_on_rounded,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onSelect,
              icon: const Icon(Icons.edit_location_alt_outlined),
              label: Text(
                selected == null
                    ? l.startingLocationChoose
                    : l.startingLocationChange,
              ),
            ),
          ),
          if (selected?.source == StartingLocationSource.savedPlace)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.transportationLocation,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(l.transportationLocationHint),
                  TransportationModeSelector(
                    value: selected?.preferredTransportationMode,
                    onChanged: onTransportationChanged,
                  ),
                ],
              ),
            ),
          if (selected != null && onClear != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: TextButton(
                  onPressed: onClear,
                  child: Text(l.startingLocationClear),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
