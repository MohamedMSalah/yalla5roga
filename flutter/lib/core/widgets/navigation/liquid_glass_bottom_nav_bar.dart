import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'liquid_glass_navigation_item.dart';
import 'liquid_glass_surface.dart';

export 'liquid_glass_navigation_item.dart' show AppBottomNavItem;

/// Floating tab navigation. Use an extending scaffold so the glass can sample
/// page content and the scaffold can report the bottom inset to its body.
class LiquidGlassBottomNavBar extends StatelessWidget {
  const LiquidGlassBottomNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onChanged,
    this.blurEnabled = true,
  }) : assert(items.length >= 2),
       assert(currentIndex >= 0 && currentIndex < items.length);

  final List<AppBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onChanged;

  /// Turn off backdrop sampling for native views or rendering constraints.
  final bool blurEnabled;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: Responsive.foldContentMaxWidth,
            ),
            child: SizedBox(
              height: 66,
              width: double.infinity,
              child: LiquidGlassSurface(
                borderRadius: BorderRadius.circular(36),
                blurEnabled: blurEnabled,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  child: Center(
                    child: _SelectionRow(
                      items: items,
                      currentIndex: currentIndex,
                      onChanged: onChanged,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionRow extends StatefulWidget {
  const _SelectionRow({
    required this.items,
    required this.currentIndex,
    required this.onChanged,
  });

  final List<AppBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onChanged;

  @override
  State<_SelectionRow> createState() => _SelectionRowState();
}

typedef _ScrollLayout = ({
  int index,
  double viewport,
  double active,
  double inactive,
  TextDirection direction,
});

class _SelectionRowState extends State<_SelectionRow>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 380);
  static final _curve = _SelectionSpring();

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
    value: 1,
  );
  final _scrollController = ScrollController();
  late var _target = widget.currentIndex;
  late var _startingWeights = List<double>.filled(widget.items.length, 0);
  var _reduceMotion = false;
  _ScrollLayout? _scrollLayout;

  double _weight(int index, double progress) =>
      lerpDouble(_startingWeights[index], index == _target ? 1 : 0, progress)!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = AppMotion.reduce(context);
    if (_reduceMotion) _controller.value = 1;
  }

  @override
  void didUpdateWidget(covariant _SelectionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _startingWeights = List<double>.filled(widget.items.length, 0);
      _target = widget.currentIndex;
      _controller.value = 1;
      return;
    }
    if (_target == widget.currentIndex) return;

    final progress = _curve.transform(_controller.value);
    // Retarget from the current widths when taps interrupt the spring.
    _startingWeights = List.generate(
      widget.items.length,
      (index) => _weight(index, progress),
    );
    _target = widget.currentIndex;
    if (_reduceMotion) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final labelStyle = (context.texts.labelSmall ?? const TextStyle()).copyWith(
      inherit: false,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      height: 1.15,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.maxWidth;
        final style = labelStyle.copyWith(
          fontSize: viewport < 310
              ? AppTypography.compactNavigationLabel
              : AppTypography.navigationLabel,
        );
        final painter = TextPainter(
          textDirection: textDirection,
          textScaler: textScaler,
          locale: locale,
          maxLines: 1,
        );
        var labelWidth = 0.0;
        for (final item in widget.items) {
          painter.text = TextSpan(text: item.label, style: style);
          painter.layout();
          labelWidth = math.max(labelWidth, painter.width.ceilToDouble());
        }
        painter.dispose();

        final inactiveCount = widget.items.length - 1;
        final minimumActive = math.max(
          AppSizes.touchTarget,
          labelWidth +
              LiquidGlassNavigationItem.iconSlot +
              LiquidGlassNavigationItem.labelGap +
              2 * LiquidGlassNavigationItem.contentInset,
        );
        final minimumInactive = AppSizes.touchTarget * inactiveCount;
        final trackWidth = math.max(viewport, minimumActive + minimumInactive);
        final active = math.min(
          trackWidth - minimumInactive,
          math.max(minimumActive, math.min(trackWidth * .33, 148.0)),
        );
        final inactive = (trackWidth - active) / inactiveCount;
        final row = SizedBox(
          width: trackWidth,
          height: AppSizes.navItem,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final progress = _curve.transform(_controller.value);
              return Row(
                children: [
                  for (var index = 0; index < widget.items.length; index++)
                    _buildItem(
                      index,
                      _weight(index, progress),
                      active,
                      inactive,
                      style,
                    ),
                ],
              );
            },
          ),
        );

        if (trackWidth <= viewport) {
          _scrollLayout = null;
          return row;
        }
        // Keep the minimum touch targets and full localized label at unusually
        // narrow widths or large text sizes, with the selected tab in view.
        _revealSelected((
          index: widget.currentIndex,
          viewport: viewport,
          active: active,
          inactive: inactive,
          direction: textDirection,
        ));
        return SingleChildScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          child: row,
        );
      },
    );
  }

  Widget _buildItem(
    int index,
    double weight,
    double active,
    double inactive,
    TextStyle style,
  ) => SizedBox(
    width: lerpDouble(inactive, active, weight),
    height: AppSizes.navItem,
    child: LiquidGlassNavigationItem(
      item: widget.items[index],
      selected: index == widget.currentIndex,
      progress: weight,
      labelStyle: style,
      onTap: () => widget.onChanged(index),
    ),
  );

  void _revealSelected(_ScrollLayout layout) {
    if (_scrollLayout == layout) return;
    _scrollLayout = layout;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _scrollLayout != layout ||
          !_scrollController.hasClients) {
        return;
      }
      final start = layout.index * layout.inactive;
      final end = start + layout.active;
      final position = _scrollController.position;
      final offset = position.pixels
          .clamp(math.min(start, end - layout.viewport), start)
          .clamp(0.0, position.maxScrollExtent)
          .toDouble();
      if (position.pixels == offset) return;
      if (_controller.isAnimating) {
        position.animateTo(offset, duration: _duration, curve: _curve);
      } else {
        position.jumpTo(offset);
      }
    });
  }
}

/// A nearly critically damped spring normalized to the selection duration.
class _SelectionSpring extends Curve {
  final _spring = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 430, damping: 42),
    0,
    1,
    0,
  );

  @override
  double transformInternal(double t) => _spring.x(.38 * t) / _spring.x(.38);
}
