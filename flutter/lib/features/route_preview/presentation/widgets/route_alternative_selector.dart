import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';

class RouteAlternativeSelector extends StatelessWidget {
  const RouteAlternativeSelector({
    super.key,
    required this.preview,
    required this.selected,
    required this.onSelected,
  });

  final RoutePreviewEntity preview;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    if (preview.capabilities?.supportsAlternatives != true ||
        preview.routes.length < 2) {
      return const SizedBox.shrink();
    }
    final l = context.l10n;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (var i = 0; i < preview.routes.length; i++)
          ChoiceChip(
            label: Text(
              i == 0 ? l.routePreviewPrimary : l.routePreviewAlternative(i),
            ),
            selected: selected == i,
            onSelected: (value) {
              if (value) onSelected(i);
            },
          ),
      ],
    );
  }
}
