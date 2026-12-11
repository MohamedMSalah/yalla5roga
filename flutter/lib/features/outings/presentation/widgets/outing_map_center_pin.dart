import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/maps/yalla_map_markers.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';

class OutingMapCenterPin extends StatelessWidget {
  const OutingMapCenterPin({
    super.key,
    required this.selectionBottom,
    required this.reducedMotion,
  });

  final double selectionBottom;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) => Align(
    child: IgnorePointer(
      child: Selector<PickLocationProvider, bool>(
        selector: (_, picker) => picker.moving,
        builder: (_, moving, _) => Transform.translate(
          offset: Offset(0, -21 - selectionBottom / 2),
          child: AnimatedSlide(
            offset: moving ? const Offset(0, -.25) : Offset.zero,
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            child: Image.asset(
              '${YallaMapMarkers.assetPath}/temporary.png',
              width: 44,
              height: 44,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    ),
  );
}
