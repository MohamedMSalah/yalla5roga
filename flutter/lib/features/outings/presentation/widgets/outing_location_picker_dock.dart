import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_details_panel.dart';

class OutingLocationPickerDock extends StatelessWidget {
  const OutingLocationPickerDock({
    super.key,
    required this.sheet,
    required this.collapsed,
    required this.onConfirm,
    required this.embedded,
    required this.onUseCenter,
    required this.onAdd,
    required this.onRemove,
    required this.onChoose,
  });

  final DraggableScrollableController sheet;
  final double collapsed;
  final VoidCallback onConfirm;
  final bool embedded;
  final VoidCallback onUseCenter;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final ValueChanged<Place> onChoose;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.bottomCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      child: DraggableScrollableSheet(
        controller: sheet,
        expand: false,
        initialChildSize: collapsed,
        minChildSize: collapsed,
        maxChildSize: .88,
        shouldCloseOnMinExtent: false,
        builder: (context, scrollController) => OutingLocationDetailsPanel(
          scrollController: scrollController,
          onConfirm: onConfirm,
          wizard: embedded,
          onUseCenter: onUseCenter,
          onAdd: onAdd,
          onRemove: onRemove,
          onFocusPlace: onChoose,
        ),
      ),
    ),
  );
}
