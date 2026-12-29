import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_pressable.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.onTap,
    this.color,
    this.borderColor,
    this.radius,
    this.showBorder = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double? radius;

  /// Opt in to an outline for emphasis on light surfaces.
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final outlined = showBorder || palette.isDark;
    final card = AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.standard),
      curve: AppMotion.settle,
      margin: margin,
      padding: padding ?? EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: color ?? palette.surface,
        gradient: color == null && palette.isDark
            ? const LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [Color(0xFF1E1838), Color(0xFF16112B)],
              )
            : null,
        borderRadius: BorderRadius.circular((radius ?? 22).r),
        border: outlined
            ? Border.all(
                color:
                    borderColor ??
                    (palette.isDark
                        ? Colors.white.withValues(alpha: 0.11)
                        : context.palette.border),
              )
            : null,
        boxShadow: outlined ? null : AppShadows.card(context.palette.shadow),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular((radius ?? 22).r),
        child: child,
      ),
    );

    if (onTap == null) return card;
    return AppPressable(onTap: onTap, child: card);
  }
}

class ListCard extends StatelessWidget {
  const ListCard({
    super.key,
    required this.children,
    this.spacing,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final double? spacing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final gap = spacing ?? 10.h;
    return Padding(
      padding: padding,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      ),
    );
  }
}
