import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';

import '../../domain/entities/saved_location.dart';

extension SavedLocationTypePresentation on SavedLocationType {
  String label(L10n l) => switch (this) {
    SavedLocationType.home => l.savedLocationHome,
    SavedLocationType.work => l.savedLocationWork,
    SavedLocationType.gym => l.savedLocationGym,
    SavedLocationType.university => l.savedLocationUniversity,
    SavedLocationType.parentsHouse => l.savedLocationParents,
    SavedLocationType.custom => l.savedLocationCustom,
  };

  IconData get icon => switch (this) {
    SavedLocationType.home => Icons.home_rounded,
    SavedLocationType.work => Icons.work_rounded,
    SavedLocationType.gym => Icons.fitness_center_rounded,
    SavedLocationType.university => Icons.school_rounded,
    SavedLocationType.parentsHouse => Icons.people_rounded,
    SavedLocationType.custom => Icons.place_rounded,
  };
}

extension SavedLocationPrivacyPresentation on SavedLocationPrivacy {
  String label(L10n l) => switch (this) {
    SavedLocationPrivacy.private => l.savedLocationPrivacyPrivate,
    SavedLocationPrivacy.approximate => l.savedLocationPrivacyApproximate,
    SavedLocationPrivacy.authorizedExact => l.savedLocationPrivacyExact,
  };

  String description(L10n l) => switch (this) {
    SavedLocationPrivacy.private => l.savedLocationPrivacyPrivateHint,
    SavedLocationPrivacy.approximate => l.savedLocationPrivacyApproximateHint,
    SavedLocationPrivacy.authorizedExact => l.savedLocationPrivacyExactHint,
  };

  IconData get icon => switch (this) {
    SavedLocationPrivacy.private => Icons.lock_outline,
    SavedLocationPrivacy.approximate => Icons.blur_on_outlined,
    SavedLocationPrivacy.authorizedExact => Icons.verified_user_outlined,
  };
}

class SavedLocationsScaffold extends StatelessWidget {
  const SavedLocationsScaffold({
    super.key,
    required this.title,
    required this.body,
    this.automaticallyImplyLeading = true,
  });

  final String title;
  final Widget body;
  final bool automaticallyImplyLeading;

  @override
  Widget build(BuildContext context) => Theme(
    data: AppPalette.discoverTheme(Theme.of(context)),
    child: Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.palette.background,
        appBar: AppBar(
          automaticallyImplyLeading: automaticallyImplyLeading,
          centerTitle: true,
          backgroundColor: context.palette.background,
          foregroundColor: context.palette.textPrimary,
          iconTheme: IconThemeData(color: context.palette.brandStrong),
          title: Text(title),
        ),
        body: SafeArea(child: body),
      ),
    ),
  );
}

class SavedLocationsSurface extends StatelessWidget {
  const SavedLocationsSurface({
    super.key,
    required this.child,
    this.selected = false,
    this.feature = false,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  final Widget child;
  final bool selected;
  final bool feature;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(feature ? 22 : 18);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: feature || selected
            ? palette.featureGradient
            : palette.panelGradient,
        borderRadius: radius,
        border: Border.all(
          color: selected
              ? palette.brandStrong
              : feature
              ? palette.brandSoftBorder
              : palette.border,
        ),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class SavedLocationGlyph extends StatelessWidget {
  const SavedLocationGlyph(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [palette.brandSoftBorder, palette.brandSoft],
        ),
      ),
      child: Icon(icon, size: 25, color: palette.brandStrong),
    );
  }
}

class SavedLocationTypeGrid extends StatelessWidget {
  const SavedLocationTypeGrid({
    super.key,
    this.selected,
    required this.onSelect,
  });

  final SavedLocationType? selected;
  final ValueChanged<SavedLocationType>? onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final scaler = MediaQuery.textScalerOf(context);
      final largeText = scaler.scale(14) > 18;
      final count = constraints.maxWidth < 300 || largeText ? 2 : 3;
      final width = (constraints.maxWidth - (count - 1) * gap) / count;
      final label = Theme.of(context).textTheme.labelLarge;
      final labelHeight = scaler.scale(label?.fontSize ?? 14) * 2.6;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final type in SavedLocationType.values)
            SizedBox(
              width: width,
              child: Semantics(
                button: true,
                selected: type == selected,
                child: SavedLocationsSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  selected: type == selected,
                  onTap: onSelect == null ? null : () => onSelect!(type),
                  child: Column(
                    children: [
                      SavedLocationGlyph(type.icon),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(minHeight: labelHeight),
                        child: Center(
                          child: Text(
                            type.label(context.l10n),
                            textAlign: TextAlign.center,
                            style: label,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class SavedLocationsAction extends StatelessWidget {
  const SavedLocationsAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null || loading;
    final solid = MediaQuery.highContrastOf(context);
    final color = enabled ? AppPalette.gradientText : palette.textSecondary;
    return GradientActionButton(
      label: label,
      icon: icon,
      iconColor: color,
      onTap: onPressed,
      loading: loading,
      gradient: enabled && !solid
          ? AppPalette.actionGradient
          : LinearGradient(
              colors: List.filled(
                2,
                enabled
                    ? AppPalette.actionGradient.colors.last
                    : palette.surfaceMuted,
              ),
            ),
      highlight: const LinearGradient(
        colors: [Colors.transparent, Colors.transparent],
      ),
      borderColor: enabled ? AppPalette.selectionHighlight : palette.border,
      height: 54,
      textStyle: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: color),
    );
  }
}

class SavedLocationPreviewArt extends StatelessWidget {
  const SavedLocationPreviewArt({super.key, this.icon = Icons.place_rounded});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ExcludeSemantics(
      child: SizedBox(
        width: 90,
        height: 84,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: [
                palette.brandSoftBorder,
                palette.surface.withValues(alpha: 0),
              ],
            ),
          ),
          child: CustomPaint(
            painter: _StreetPattern(
              palette.brandStrong.withValues(alpha: 0.22),
            ),
            child: Center(
              child: Icon(
                icon,
                color: palette.brandStrong,
                size: 40,
                shadows: [
                  Shadow(color: palette.brandSoftBorder, blurRadius: 15),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StreetPattern extends CustomPainter {
  const _StreetPattern(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(0.38);
    for (final offset in [-30.0, -8.0, 22.0, 38.0]) {
      canvas.drawLine(Offset(offset, -54), Offset(offset, 54), paint);
      canvas.drawLine(Offset(-58, offset), Offset(58, offset), paint);
    }
  }

  @override
  bool shouldRepaint(_StreetPattern oldDelegate) => color != oldDelegate.color;
}
