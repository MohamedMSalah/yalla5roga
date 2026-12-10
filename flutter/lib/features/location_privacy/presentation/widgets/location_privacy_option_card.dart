import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

import '../../domain/entities/location_privacy_settings.dart';

extension LocationVisibilityPresentation on LocationVisibility {
  String label(L10n l10n) => switch (this) {
    LocationVisibility.exact => l10n.locationPrivacyExact,
    LocationVisibility.approximate => l10n.locationPrivacyApproximate,
    LocationVisibility.hidden => l10n.locationPrivacyHidden,
  };

  String description(L10n l10n) => switch (this) {
    LocationVisibility.exact => l10n.locationPrivacyExactHint,
    LocationVisibility.approximate => l10n.locationPrivacyApproximateHint,
    LocationVisibility.hidden => l10n.locationPrivacyHiddenHint,
  };

  IconData get icon => switch (this) {
    LocationVisibility.exact => Icons.my_location_outlined,
    LocationVisibility.approximate => Icons.blur_on_outlined,
    LocationVisibility.hidden => Icons.visibility_off_outlined,
  };
}

class LocationPrivacyOptionCard extends StatelessWidget {
  const LocationPrivacyOptionCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return MergeSemantics(
      child: Semantics(
        checked: selected,
        enabled: onTap != null,
        inMutuallyExclusiveGroup: true,
        child: AppCard(
          padding: EdgeInsets.zero,
          radius: 16,
          showBorder: true,
          color: selected ? palette.brandSoft : palette.surface,
          borderColor: selected ? palette.brandStrong : palette.border,
          child: ListTile(
            enabled: onTap != null,
            onTap: onTap,
            contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: CircleAvatar(
              radius: 19,
              backgroundColor: selected
                  ? palette.brandSoftBorder
                  : palette.surfaceMuted,
              foregroundColor: palette.brandStrong,
              child: Icon(icon, size: 21),
            ),
            title: Text(
              title,
              style: context.texts.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(description, style: context.texts.bodySmall),
            trailing: ExcludeSemantics(
              child: Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? palette.brandStrong : palette.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
