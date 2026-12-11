import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

class SavedLocationSelectedAddress extends StatelessWidget {
  const SavedLocationSelectedAddress({
    super.key,
    required this.hasPoint,
    required this.resolving,
    required this.address,
  });

  final bool hasPoint;
  final bool resolving;
  final String? address;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SavedLocationsSurface(
      feature: true,
      padding: EdgeInsets.zero,
      child: Semantics(
        liveRegion: true,
        child: ListTile(
          leading: const SavedLocationGlyph(Icons.place_outlined),
          title: Text(
            !hasPoint
                ? l.savedLocationNoSelection
                : l.savedLocationLocationSelected,
          ),
          subtitle: !hasPoint
              ? null
              : Text(
                  resolving
                      ? l.savedLocationResolvingAddress
                      : address ?? l.savedLocationAddressUnavailable,
                ),
        ),
      ),
    );
  }
}
