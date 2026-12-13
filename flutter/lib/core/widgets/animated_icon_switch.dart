import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';

/// A controlled switch with a glyph inside its moving thumb.
class AnimatedIconSwitch extends StatelessWidget {
  const AnimatedIconSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.activeIcon,
    this.inactiveIcon,
    this.activeLabel,
    this.inactiveLabel,
    this.semanticValue,
    this.activeTrackColor,
    this.inactiveTrackColor,
    this.activeThumbColor,
    this.inactiveThumbColor,
    this.activeForegroundColor,
    this.inactiveForegroundColor,
    this.mirrorInRtl = true,
  }) : assert((activeIcon == null) != (activeLabel == null)),
       assert((inactiveIcon == null) != (inactiveLabel == null));

  /// Null displays a neutral state while the saved value is being read.
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;
  final String? semanticValue;
  final IconData? activeIcon;
  final IconData? inactiveIcon;
  final String? activeLabel;
  final String? inactiveLabel;
  final Color? activeTrackColor;
  final Color? inactiveTrackColor;
  final Color? activeThumbColor;
  final Color? inactiveThumbColor;
  final Color? activeForegroundColor;
  final Color? inactiveForegroundColor;

  /// Keep the same physical endpoints for a switch that changes directionality.
  final bool mirrorInRtl;

  @override
  Widget build(BuildContext context) {
    final current = value;
    final change = onChanged;
    final onTap = current == null || change == null
        ? null
        : () {
            unawaited(HapticFeedback.selectionClick());
            change(!current);
          };
    final enabled = onTap != null;
    final active = current == true;
    final colors = Theme.of(context).colorScheme;
    final duration = AppMotion.of(context, AppMotion.standard);
    final alignment = switch (current) {
      true => AlignmentDirectional.centerEnd,
      false => AlignmentDirectional.centerStart,
      null => AlignmentDirectional.center,
    };
    final foregroundColor = active
        ? activeForegroundColor ?? colors.primary
        : inactiveForegroundColor ?? colors.onSurfaceVariant;
    final label = active ? activeLabel : inactiveLabel;
    final icon = active ? activeIcon : inactiveIcon;
    final glyph = switch ((current, label)) {
      (null, _) => Icon(
        Icons.more_horiz_rounded,
        color: foregroundColor,
        size: 16,
      ),
      (_, final String label) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 12,
              height: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      _ => Icon(icon, color: foregroundColor, size: 16),
    };
    const pill = BorderRadius.all(Radius.circular(24));
    final track = TweenAnimationBuilder<double>(
      tween: Tween(end: active ? 1.0 : 0.0),
      duration: duration,
      curve: AppMotion.settle,
      child: AnimatedSwitcher(
        duration: duration,
        child: KeyedSubtree(
          key: ValueKey(current),
          child: Center(child: glyph),
        ),
      ),
      builder: (context, progress, thumb) {
        // Tween the selection rather than the colors so an app theme change
        // can update the palette without restarting the switch animation.
        final activeTrack = activeTrackColor ?? colors.primary;
        final trackColor = Color.lerp(
          inactiveTrackColor ?? colors.surfaceContainerHighest,
          activeTrack,
          progress,
        )!;
        final thumbColor = Color.lerp(
          inactiveThumbColor ?? colors.surface,
          activeThumbColor ?? colors.onPrimary,
          progress,
        )!;
        return Container(
          width: 56,
          height: 30,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: trackColor,
            borderRadius: pill,
            border: Border.all(
              color: Color.lerp(colors.outline, activeTrack, progress)!,
            ),
          ),
          child: AnimatedAlign(
            duration: duration,
            curve: AppMotion.settle,
            alignment: alignment.resolve(
              mirrorInRtl ? Directionality.of(context) : TextDirection.ltr,
            ),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: thumbColor,
                shape: BoxShape.circle,
              ),
              child: thumb,
            ),
          ),
        );
      },
    );
    return Semantics(
      container: true,
      label: semanticLabel,
      value: semanticValue,
      toggled: current,
      enabled: enabled,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          excludeFromSemantics: true,
          enableFeedback: false,
          borderRadius: pill,
          focusColor: colors.primary.withValues(alpha: .24),
          child: ExcludeSemantics(
            child: SizedBox(
              width: 64,
              height: 48,
              child: Center(
                child: AnimatedOpacity(
                  opacity: enabled || current == null ? 1 : .60,
                  duration: duration,
                  child: track,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
