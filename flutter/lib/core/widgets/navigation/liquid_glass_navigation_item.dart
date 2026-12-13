import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'liquid_glass_selection_indicator.dart';

@immutable
class AppBottomNavItem {
  const AppBottomNavItem({
    required this.icon,
    this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

/// A tab button with a stable hit target and an animated selection treatment.
class LiquidGlassNavigationItem extends StatefulWidget {
  const LiquidGlassNavigationItem({
    super.key,
    required this.item,
    required this.selected,
    required this.progress,
    required this.labelStyle,
    required this.onTap,
  });

  static const iconSlot = 26.0;
  static const labelGap = AppSpacing.xs;
  static const contentInset = AppSpacing.xs;

  final AppBottomNavItem item;
  final bool selected;
  final double progress;
  final TextStyle labelStyle;
  final VoidCallback onTap;

  @override
  State<LiquidGlassNavigationItem> createState() =>
      _LiquidGlassNavigationItemState();
}

class _LiquidGlassNavigationItemState extends State<LiquidGlassNavigationItem> {
  var _pressed = false;

  void _activate() {
    unawaited(HapticFeedback.selectionClick());
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final motionReduced = AppMotion.reduce(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final palette = context.palette;
    final colors = context.colors;
    final progress = widget.progress;
    final inactiveColor = highContrast
        ? palette.textPrimary
        : palette.textSecondary;
    final activeColor = highContrast ? colors.onPrimary : palette.brandStrong;
    final color = Color.lerp(inactiveColor, activeColor, progress)!;
    final outlinedIcon = widget.item.icon;
    final filledIcon = widget.item.selectedIcon ?? outlinedIcon;

    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.item.label,
      onTap: _activate,
      excludeSemantics: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedScale(
            scale: _pressed && !motionReduced ? .96 : 1,
            duration: AppMotion.of(context, AppMotion.press),
            curve: AppMotion.enter,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (progress > 0)
                  LiquidGlassSelectionIndicator(progress: progress),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LiquidGlassNavigationItem.contentInset,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.square(
                          dimension: LiquidGlassNavigationItem.iconSlot,
                          child: Transform.scale(
                            scale: lerpDouble(.96, 1.08, progress)!,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (progress < 1 || outlinedIcon == filledIcon)
                                  Icon(
                                    outlinedIcon,
                                    size: AppSizes.navIcon,
                                    color: outlinedIcon == filledIcon
                                        ? color
                                        : color.withValues(alpha: 1 - progress),
                                  ),
                                if (progress > 0 && outlinedIcon != filledIcon)
                                  Icon(
                                    filledIcon,
                                    size: AppSizes.navIcon,
                                    color: color.withValues(alpha: progress),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (progress > 0)
                          ClipRect(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: progress,
                              heightFactor: 1,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: LiquidGlassNavigationItem.labelGap,
                                ),
                                child: Text(
                                  widget.item.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.clip,
                                  style: widget.labelStyle.copyWith(
                                    color: color.withValues(alpha: progress),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              enableFeedback: false,
              excludeFromSemantics: true,
              onTap: _activate,
              onHighlightChanged: (pressed) =>
                  setState(() => _pressed = pressed),
            ),
          ),
        ],
      ),
    );
  }
}
