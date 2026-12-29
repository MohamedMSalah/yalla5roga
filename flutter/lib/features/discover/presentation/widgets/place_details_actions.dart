import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/save_place_button.dart';

class PlaceDetailsActions extends StatelessWidget {
  const PlaceDetailsActions({
    super.key,
    required this.place,
    required this.onDirections,
    required this.onPlan,
    this.selectDestination = false,
  });

  final SuggestedPlace place;
  final VoidCallback onDirections;
  final VoidCallback onPlan;
  final bool selectDestination;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final save = SavePlaceButton(
                      key: ValueKey(place.id),
                      place: place,
                      showLabel: true,
                    );
                    final directions = GradientActionButton(
                      label: l10n.placeDirections,
                      icon: Icons.directions_outlined,
                      iconColor: Colors.white,
                      gradient: AppPalette.indigoGradient,
                      highlight: const LinearGradient(
                        colors: [Color(0x26FFFFFF), Colors.transparent],
                      ),
                      borderColor: Colors.white.withValues(alpha: 0.22),
                      radius: 16,
                      height: Responsive.buttonHeight,
                      onTap: place.latitude != null && place.longitude != null
                          ? onDirections
                          : null,
                      textStyle: context.texts.labelLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    );
                    if (constraints.maxWidth < 320 ||
                        MediaQuery.textScalerOf(context).scale(14) > 20) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          save,
                          const SizedBox(height: AppSpacing.sm),
                          directions,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: save),
                        const SizedBox(width: AppSpacing.compact),
                        Expanded(child: directions),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                GradientActionButton(
                  label: selectDestination
                      ? l10n.atlasSelect
                      : l10n.planOutingHere,
                  icon: selectDestination
                      ? Icons.flag_outlined
                      : Icons.event_available_outlined,
                  onTap: place.status == 'active' ? onPlan : null,
                  gradient: AppPalette.actionGradient,
                  highlight: const LinearGradient(
                    colors: [Color(0x26FFFFFF), Colors.transparent],
                  ),
                  borderColor: Colors.white.withValues(alpha: 0.24),
                  radius: 18,
                  textStyle: context.texts.labelLarge?.copyWith(
                    color: AppPalette.gradientText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
