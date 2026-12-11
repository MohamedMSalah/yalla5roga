import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/core/widgets/transportation_mode_selector.dart';

class SavedLocationTransportationOptions extends StatelessWidget {
  const SavedLocationTransportationOptions({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  final TransportationMode? mode;
  final ValueChanged<TransportationMode?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SavedLocationsSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_car_outlined,
                color: context.palette.brandStrong,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.transportationLocation,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TransportationModeSelector(value: mode, onChanged: onChanged),
          const SizedBox(height: 6),
          Text(
            l.transportationLocationHint,
            style: TextStyle(
              color: context.palette.textMuted,
              fontSize: Responsive.fontSm,
            ),
          ),
        ],
      ),
    );
  }
}
