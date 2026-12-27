import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/saved_location.dart';
import '../providers/first_location_selection.dart';
import 'saved_locations_design.dart';

extension SetupLocationLabel on SavedLocationType {
  String setupLabel(L10n l) => switch (this) {
    SavedLocationType.parentsHouse => l.setupFamilyHome,
    SavedLocationType.custom => l.setupCustom,
    _ => label(l),
  };
}

class FirstLocationTypes extends StatelessWidget {
  const FirstLocationTypes({
    super.key,
    required this.availableWidth,
    required this.selected,
    required this.onSelect,
  });
  final double availableWidth;
  final SavedLocationType selected;
  final ValueChanged<SavedLocationType>? onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final style = context.texts.labelLarge?.copyWith(
      fontSize: 13,
      height: 1.2,
      fontWeight: FontWeight.w700,
    );
    // Allow every tile to wrap to the height of the longest translation.
    const gap = 6.0;
    const iconWidth = 19.0;
    const iconGap = 4.0;
    const padding = 3.0;
    final textWidth =
        (availableWidth - 2 * gap) / 3 - iconWidth - iconGap - 2 * padding;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    var height = 48.0;
    for (final type in SavedLocationType.values) {
      painter.text = TextSpan(text: type.setupLabel(l), style: style);
      painter.layout(maxWidth: math.max(1, textWidth.floorToDouble()));
      height = math.max(height, painter.height.ceilToDouble() + 6);
    }
    painter.dispose();
    return Column(
      children: [
        for (final row in [0, 3]) ...[
          if (row != 0) const SizedBox(height: 6),
          Row(
            spacing: gap,
            children: [
              for (final type in SavedLocationType.values.skip(row).take(3))
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected == type,
                    enabled: onSelect != null,
                    child: Material(
                      color: onSelect == null
                          ? p.surfaceMuted
                          : selected == type
                          ? p.brandSoft
                          : p.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: selected == type ? p.brand : p.brandSoftBorder,
                          width: selected == type ? 1.6 : 1.2,
                        ),
                      ),
                      child: InkWell(
                        onTap: onSelect == null ? null : () => onSelect!(type),
                        borderRadius: BorderRadius.circular(12),
                        highlightColor: p.brand.withValues(alpha: .18),
                        child: SizedBox(
                          height: height,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: padding,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  type.icon,
                                  size: iconWidth,
                                  color: onSelect == null
                                      ? p.textMuted
                                      : selected == type
                                      ? p.brandStrong
                                      : p.textSecondary,
                                ),
                                const SizedBox(width: iconGap),
                                Flexible(
                                  child: Text(
                                    type.setupLabel(l),
                                    textAlign: TextAlign.center,
                                    style: style?.copyWith(
                                      color: onSelect == null
                                          ? p.textMuted
                                          : selected == type
                                          ? p.brandStrong
                                          : p.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class FirstLocationSummary extends StatelessWidget {
  const FirstLocationSummary({super.key, required this.selection});
  final FirstLocationSelection selection;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final selected = selection.point != null;
    final detail = selection.resolving
        ? l.savedLocationResolvingAddress
        : selection.address ??
              (selection.failed
                  ? l.setupAddressFailed
                  : l.savedLocationAddressUnavailable);
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.brandSoftBorder),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Icon(
              selected ? Icons.location_on : Icons.location_on_outlined,
              color: p.brandStrong,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected
                          ? l.savedLocationLocationSelected
                          : l.savedLocationNoSelection,
                      style: context.texts.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    if (selected)
                      Tooltip(
                        message: detail,
                        child: Text(
                          detail,
                          style: context.texts.bodySmall?.copyWith(
                            color: p.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (selection.approximate)
                      Text(
                        l.setupApproximateGps,
                        style: context.texts.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
