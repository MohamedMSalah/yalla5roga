import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/saved_location.dart';
import 'saved_locations_design.dart';
export 'saved_locations_design.dart' show SavedLocationTypePresentation;

class SavedLocationCard extends StatelessWidget {
  const SavedLocationCard({
    super.key,
    required this.location,
    required this.isDefault,
    this.onTap,
    this.onRemove,
    this.onDefaultChanged,
    this.pending = false,
  });

  final SavedLocationDraft location;
  final bool isDefault;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final VoidCallback? onDefaultChanged;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final palette = context.palette;
    final detail =
        location.address ?? location.approximateArea ?? l.startingPointSelected;
    return SavedLocationsSurface(
      selected: isDefault,
      onTap: onTap,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
      child: Row(
        children: [
          SavedLocationGlyph(location.type.icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  location.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(detail, style: TextStyle(color: palette.textSecondary)),
                if (isDefault || pending) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (isDefault)
                        _badge(context, l.startingDefaultIndicator),
                      if (pending) _badge(context, l.savedLocationPending),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (onRemove != null || onDefaultChanged != null)
            PopupMenuButton<VoidCallback>(
              onSelected: (action) => action(),
              itemBuilder: (context) => [
                if (onTap != null)
                  PopupMenuItem(value: onTap, child: Text(l.savedLocationEdit)),
                if (onDefaultChanged != null)
                  PopupMenuItem(
                    value: onDefaultChanged,
                    child: Text(
                      isDefault
                          ? l.startingLocationClear
                          : l.savedLocationDefaultSwitch,
                    ),
                  ),
                if (onRemove != null)
                  PopupMenuItem(
                    value: onRemove,
                    child: Text(
                      pending
                          ? l.savedLocationDiscardPending
                          : l.savedLocationDelete,
                    ),
                  ),
              ],
            )
          else if (onTap != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Icon(
                Icons.chevron_right,
                textDirection: Directionality.of(context),
              ),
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
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: context.palette.brandStrong),
      ),
    ),
  );
}
