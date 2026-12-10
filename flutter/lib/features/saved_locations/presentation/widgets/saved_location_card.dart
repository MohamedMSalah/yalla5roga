import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_mode_chip.dart';

import '../../domain/entities/saved_location.dart';
import 'saved_locations_design.dart';
export 'saved_locations_design.dart' show SavedLocationTypePresentation;

class SavedLocationCard extends StatelessWidget {
  const SavedLocationCard({
    super.key,
    required this.location,
    required this.isDefault,
    this.inheritedTransportation,
    this.onTap,
    this.onRemove,
    this.pending = false,
  });

  final SavedLocationDraft location;
  final bool isDefault;
  final TransportationMode? inheritedTransportation;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final palette = context.palette;
    final detail =
        location.address ?? location.approximateArea ?? l.startingPointSelected;
    final transportation =
        location.preferredTransportationMode ??
        inheritedTransportation ??
        TransportationMode.car;
    return SavedLocationsSurface(
      selected: isDefault,
      onTap: onTap,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 10, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SavedLocationGlyph(location.type.icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(location.name, style: context.texts.titleMedium),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: context.texts.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (isDefault) _badge(context, l.startingDefaultIndicator),
                    _metaChip(
                      context,
                      icon: TransportationModeChip.icon(transportation),
                      label: TransportationModeChip.label(l, transportation),
                    ),
                    _metaChip(
                      context,
                      icon: location.privacyMode.icon,
                      label: location.privacyMode.label(l),
                    ),
                    if (pending) _badge(context, l.savedLocationPending),
                  ],
                ),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: l.savedLocationDiscardPending,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded),
            )
          else if (onTap != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6, top: 11),
              child: Icon(context.chevronForward, size: 18),
            ),
        ],
      ),
    );
  }

  Widget _badge(BuildContext context, String label) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      color: context.palette.brandSoft,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        label,
        style: context.texts.labelSmall?.copyWith(
          color: context.palette.brandStrong,
        ),
      ),
    ),
  );

  Widget _metaChip(
    BuildContext context, {
    required IconData icon,
    required String label,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      color: context.palette.surfaceMuted,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: context.palette.textSecondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: context.texts.labelSmall?.copyWith(
                color: context.palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
