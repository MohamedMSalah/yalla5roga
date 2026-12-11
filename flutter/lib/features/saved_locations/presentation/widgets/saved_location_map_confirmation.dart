import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';

class SavedLocationMapConfirmation extends StatelessWidget {
  const SavedLocationMapConfirmation({
    super.key,
    required this.controller,
    required this.pointSelected,
    required this.onConfirm,
  });

  final YallaMapController controller;
  final bool pointSelected;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: Responsive.pagePadding(),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              controller.failed
                  ? l.mapBasemapUnavailable
                  : l.savedLocationMapHint,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            CustomButton(
              label: l.selectMapLocation,
              onPressed: !pointSelected || !controller.ready ? null : onConfirm,
            ),
          ],
        ),
      ),
    );
  }
}
