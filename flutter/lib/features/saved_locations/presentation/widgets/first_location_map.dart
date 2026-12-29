import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_map.dart';

import '../providers/first_location_selection.dart';

class FirstLocationMap extends StatelessWidget {
  const FirstLocationMap({
    super.key,
    required this.controller,
    required this.selection,
    required this.icon,
    required this.enabled,
    required this.onTap,
    required this.onGps,
  });

  final YallaMapController controller;
  final FirstLocationSelection selection;
  final IconData icon;
  final bool enabled;
  final ValueChanged<LatLng> onTap;
  final VoidCallback onGps;

  LatLng? get _cameraCenter {
    final target = controller.camera.position?.target;
    return target == null ? null : LatLng(target.latitude, target.longitude);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final scaled = MediaQuery.textScalerOf(context).scale(12);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LayoutBuilder(
        builder: (context, size) {
          final compact =
              size.maxHeight < 185 || scaled > 16 || size.maxWidth < 325;
          final selected = selection.point != null;
          final short = size.maxHeight < 184;
          final inset = short ? 2.0 : 8.0;
          return Stack(
            fit: StackFit.expand,
            children: [
              AppMap(
                controller: controller,
                config: MapConfig.locationPicker(
                  layout: MapLayout.fullScreen(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  interactive: enabled,
                  customControls: true,
                  locationButton: false,
                  initialCenter: selection.point ?? cairoMapCenter,
                  initialZoom: selected ? 16 : 12,
                  idleDebounce: const Duration(milliseconds: 140),
                ),
                attributionTop: 8,
                onMapTouchChanged: (down) {
                  if (enabled && down) selection.touchStarted(_cameraCenter);
                },
                onSelectionSettled: (_) {
                  if (enabled) selection.cameraSettled(_cameraCenter);
                },
                onUserMove: () {
                  if (!enabled) return;
                  FocusScope.of(context).unfocus();
                  controller.clearPendingCamera();
                  selection.beginMovement();
                },
                onUserIdle: enabled ? selection.settle : null,
                onTap: enabled ? onTap : null,
                onReferencePoint: enabled ? onTap : null,
              ),
              if (selected || selection.moving)
                IgnorePointer(
                  child: Center(
                    child: Transform.translate(
                      offset: Offset(0, short ? -16 : -25),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.location_on,
                            size: short ? 46 : 68,
                            color: Colors.white,
                            shadows: const [
                              Shadow(blurRadius: 6, color: Colors.black38),
                            ],
                          ),
                          Icon(
                            Icons.location_on,
                            size: short ? 40 : 60,
                            color: AppPalette.actionGradient.colors.first,
                          ),
                          Padding(
                            padding: EdgeInsets.only(bottom: short ? 7 : 11),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppPalette.actionGradient.colors.first,
                              ),
                              child: Icon(
                                icon,
                                size: short ? 16 : 22,
                                color: AppPalette.gradientText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                IgnorePointer(
                  child: Center(
                    child: Icon(
                      Icons.gps_not_fixed_rounded,
                      size: 30,
                      color: p.brandStrong,
                      shadows: [Shadow(color: p.surface, blurRadius: 5)],
                    ),
                  ),
                ),
              if (selected)
                PositionedDirectional(
                  start: inset,
                  bottom: inset,
                  child: Material(
                    color: p.surface,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: l.setupClear,
                      color: p.brandStrong,
                      onPressed: enabled ? selection.clear : null,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              PositionedDirectional(
                top: inset,
                start: inset,
                child: Material(
                  elevation: 2,
                  shadowColor: p.shadow,
                  color: p.surface,
                  borderRadius: BorderRadius.circular(24),
                  child: Flex(
                    direction: short ? Axis.horizontal : Axis.vertical,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final delta in [1.0, -1.0])
                        IconButton(
                          constraints: const BoxConstraints.tightFor(
                            width: 48,
                            height: 48,
                          ),
                          tooltip: delta > 0 ? l.setupZoomIn : l.setupZoomOut,
                          color: p.brandStrong,
                          onPressed: enabled
                              ? () => controller.zoomBy(delta)
                              : null,
                          icon: Icon(delta > 0 ? Icons.add : Icons.remove),
                        ),
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                start: 58,
                end: 52,
                top: short ? null : 6,
                bottom: short ? 6 : null,
                child: IgnorePointer(
                  child: Center(
                    child: Material(
                      color: p.surface,
                      elevation: 1,
                      shadowColor: p.shadow,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          compact ? l.savedLocationMapAction : l.setupMoveMap,
                          textAlign: TextAlign.center,
                          maxLines: compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.labelMedium?.copyWith(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                bottom: inset,
                end: inset,
                child: Material(
                  elevation: 2,
                  shadowColor: p.shadow,
                  color: p.surface,
                  borderRadius: BorderRadius.circular(25),
                  child: Tooltip(
                    message: l.savedLocationUseGps,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: p.brandStrong,
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 0 : 12,
                        ),
                        minimumSize: const Size.square(48),
                      ),
                      onPressed: enabled && !selection.locating ? onGps : null,
                      icon: selection.locating
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded),
                      label: compact
                          ? const SizedBox.shrink()
                          : Text(l.savedLocationUseGps),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
