import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

class SavedLocationDefaultOption extends StatelessWidget {
  const SavedLocationDefaultOption({
    super.key,
    required this.first,
    required this.currentDefault,
    required this.selected,
    required this.onChanged,
  });

  final bool first;
  final bool currentDefault;
  final bool selected;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SavedLocationsSurface(
      padding: EdgeInsets.zero,
      child: SwitchListTile(
        secondary: const SavedLocationGlyph(Icons.star_border_rounded),
        title: Text(l.savedLocationDefaultSwitch),
        subtitle: Text(
          first
              ? l.savedLocationFirstDefault
              : l.savedLocationAutomaticallyUsed,
        ),
        value: first || currentDefault || selected,
        onChanged: first || currentDefault ? null : onChanged,
      ),
    );
  }
}
