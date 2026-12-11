import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/pages/location_privacy_page.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_option_card.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

class SavedLocationPrivacyCard extends StatelessWidget {
  const SavedLocationPrivacyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final visibility = context.select(
      (LocationPrivacyProvider provider) => provider.displayVisibility,
    );
    return SavedLocationsSurface(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: const SavedLocationGlyph(Icons.shield_outlined),
        title: Text(l.locationPrivacyTitle),
        subtitle: visibility == null ? null : Text(visibility.label(l)),
        trailing: Icon(context.chevronForward, size: 18),
        onTap: () => Get.to(() => const LocationPrivacyPage()),
      ),
    );
  }
}
