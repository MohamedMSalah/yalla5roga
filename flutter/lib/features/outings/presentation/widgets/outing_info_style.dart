import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// Shared visual style and sizing tokens scoped to Outing Details,
/// aligned with Cairo Nightlife [AppPalette], [AppSpacing], [AppRadii], and [AppSizes].
class OutingInfoStyle {
  const OutingInfoStyle(this.context);

  final BuildContext context;

  static const double pageHorizontalPadding = AppSpacing.md;
  static const double cardPadding = AppSpacing.md;
  static const double sectionSpacing = 14.0;
  static const double itemSpacing = AppSpacing.compact;
  static const double compactSpacing = AppSpacing.sm;
  static const double cardRadius = AppRadii.card;
  static const double buttonRadius = AppRadii.control;
  static const double innerRadius = 14.0;

  static const double appBarHeight = 56.0;
  static const double appBarActionVisualSize = 42.0;
  static const double appBarIconSize = 22.0;
  static const double touchTarget = AppSizes.touchTarget;

  static const double iconContainerSize = 40.0;
  static const double sectionIconSize = 22.0;
  static const double buttonIconSize = 20.0;
  static const double buttonMinHeight = AppSizes.touchTarget;

  static const double chatBarHeight = 58.0;
  static const double chatIconSize = 26.0;

  AppPalette get palette => context.palette;
  bool get dark => palette.isDark;

  Color get background => palette.background;
  Color get surface => palette.surface;
  Color get surfaceMuted => palette.surfaceMuted;
  Color get text => palette.textPrimary;
  Color get secondary => palette.textSecondary;
  Color get muted => palette.textMuted;
  Color get icon => palette.brandStrong;
  Color get accent => palette.brand;
  Color get primaryButtonFill => AppColors.electricViolet;
  Color get border => palette.border;
  Color get control => dark ? palette.surfaceMuted : palette.surface;

  Color get success => palette.success;
  Color get successSoft => palette.successSoft;
  Color get warning => palette.warning;
  Color get warningSoft => palette.warningSoft;
  Color get danger => palette.danger;
  Color get dangerSoft => palette.dangerSoft;

  static const purple = AppPalette.actionGradient;

  TextStyle type(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
    double height = 1.3,
  }) => Theme.of(context).textTheme.bodyMedium!.copyWith(
    fontSize: size,
    height: height,
    fontWeight: weight,
    color: color ?? text,
  );
}

class OutingInfoPanel extends StatelessWidget {
  const OutingInfoPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(OutingInfoStyle.cardPadding),
    this.radius = OutingInfoStyle.cardRadius,
    this.outline,
    this.color,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? outline;
  final Color? color;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    final corners = BorderRadius.circular(radius);
    return Material(
      color: Colors.transparent,
      borderRadius: corners,
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          color: gradient == null && !style.dark
              ? (color ?? style.surface)
              : null,
          gradient:
              gradient ??
              (color == null && style.dark
                  ? const LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [Color(0xFF1F193B), Color(0xFF16112B)],
                    )
                  : null),
          borderRadius: corners,
          border: Border.all(
            color:
                outline ??
                (style.dark
                    ? Colors.white.withValues(alpha: 0.11)
                    : style.border),
          ),
        ),
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                onTap: onTap,
                borderRadius: corners,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
  }
}

/// Consistent 40×40 dp rounded icon container for Outing Details sections.
class OutingIconBox extends StatelessWidget {
  const OutingIconBox({
    super.key,
    required this.icon,
    this.size = OutingInfoStyle.sectionIconSize,
    this.containerSize = OutingInfoStyle.iconContainerSize,
    this.background,
    this.foreground,
    this.gradient,
    this.radius = OutingInfoStyle.innerRadius,
  });

  final IconData icon;
  final double size;
  final double containerSize;
  final Color? background;
  final Color? foreground;
  final Gradient? gradient;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    return Container(
      width: containerSize,
      height: containerSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: gradient == null
            ? (background ?? style.palette.brandSoft)
            : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        icon,
        size: size,
        color:
            foreground ??
            (gradient != null ? Colors.white : style.palette.brandStrong),
      ),
    );
  }
}
