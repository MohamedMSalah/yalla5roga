import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';

enum DiscoverBasemap { automatic, day, night }

class DiscoverMapControls extends StatelessWidget {
  const DiscoverMapControls({
    super.key,
    required this.basemap,
    required this.onBasemapChanged,
    required this.onResetNorth,
  });

  final DiscoverBasemap basemap;
  final ValueChanged<DiscoverBasemap> onBasemapChanged;
  final VoidCallback onResetNorth;
  static const extent = AppSizes.touchTarget;
  static const _dividerHeight = 1.0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final reduceMotion = AppMotion.reduce(context);
    final style = IconButton.styleFrom(
      fixedSize: const Size.square(extent),
      minimumSize: const Size.square(extent),
      maximumSize: const Size.square(extent),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      iconSize: 24,
      foregroundColor: palette.textSecondary,
      overlayColor: palette.brandStrong,
      splashFactory: reduceMotion ? NoSplash.splashFactory : null,
      animationDuration: AppMotion.of(context, AppMotion.press),
    );

    void resetNorth() {
      unawaited(HapticFeedback.selectionClick());
      onResetNorth();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < extent) return const SizedBox.shrink();
        final showBoth = constraints.maxHeight >= 2 * extent + _dividerHeight;
        return Material(
          color: palette.surface,
          shape: StadiumBorder(side: BorderSide(color: palette.border)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: extent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<DiscoverBasemap>(
                  tooltip: l10n.mapAppearance,
                  iconSize: 24,
                  icon: const Icon(Icons.layers_outlined),
                  style: style,
                  initialValue: basemap,
                  enableFeedback: false,
                  onOpened: () => unawaited(HapticFeedback.selectionClick()),
                  onSelected: onBasemapChanged,
                  popUpAnimationStyle: reduceMotion
                      ? AnimationStyle.noAnimation
                      : AnimationStyle(
                          duration: AppMotion.standard,
                          curve: AppMotion.enter,
                        ),
                  itemBuilder: (_) => [
                    for (final (value, label) in [
                      (DiscoverBasemap.automatic, l10n.mapFollowTheme),
                      (DiscoverBasemap.day, l10n.mapDay),
                      (DiscoverBasemap.night, l10n.mapNight),
                    ])
                      CheckedPopupMenuItem(
                        value: value,
                        checked: value == basemap,
                        child: Text(label),
                      ),
                    if (!showBoth) ...[
                      const PopupMenuDivider(),
                      PopupMenuItem<DiscoverBasemap>(
                        onTap: resetNorth,
                        child: Text(l10n.mapResetNorth),
                      ),
                    ],
                  ],
                ),
                if (showBoth) ...[
                  Divider(
                    height: _dividerHeight,
                    thickness: _dividerHeight,
                    indent: AppSpacing.sm,
                    endIndent: AppSpacing.sm,
                    color: palette.border,
                  ),
                  IconButton(
                    tooltip: l10n.mapResetNorth,
                    style: style,
                    enableFeedback: false,
                    onPressed: resetNorth,
                    icon: const Icon(Icons.near_me_outlined, size: 24),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class DiscoverMyLocationButton extends StatelessWidget {
  const DiscoverMyLocationButton({
    super.key,
    required this.onLocate,
    required this.busy,
  });

  final VoidCallback onLocate;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return MapCurrentLocationButton(
      onPressed: () {
        unawaited(HapticFeedback.selectionClick());
        onLocate();
      },
      busy: busy,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppSizes.touchTarget),
        enableFeedback: false,
        overlayColor: palette.groupAction,
        splashFactory: AppMotion.reduce(context)
            ? NoSplash.splashFactory
            : null,
        animationDuration: AppMotion.of(context, AppMotion.press),
        backgroundColor: palette.surface,
        foregroundColor: palette.groupAction,
        disabledBackgroundColor: palette.surfaceMuted,
        side: BorderSide(color: palette.groupAction.withValues(alpha: .65)),
      ),
    );
  }
}
