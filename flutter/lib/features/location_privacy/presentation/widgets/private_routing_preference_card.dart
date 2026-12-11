import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/features/location_privacy/domain/entities/location_privacy_settings.dart';

class PrivateRoutingPreferenceCard extends StatelessWidget {
  const PrivateRoutingPreferenceCard({
    super.key,
    required this.settings,
    required this.busy,
    required this.onAutomaticUsage,
    required this.onLocations,
    required this.onExclusions,
  });

  final LocationPrivacySettings settings;
  final bool busy;
  final ValueChanged<bool> onAutomaticUsage;
  final VoidCallback onLocations;
  final VoidCallback onExclusions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final canToggle =
        settings.automaticUsageEnabled || settings.canPresentConsent;
    return AppCard(
      padding: EdgeInsets.zero,
      showBorder: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            secondary: Icon(
              Icons.verified_user_outlined,
              color: context.palette.brandStrong,
            ),
            title: Text(l10n.locationPrivateRoutingTitle),
            subtitle: Text(l10n.locationPrivateRoutingHint),
            value: settings.automaticUsageEnabled,
            onChanged: busy || !canToggle ? null : onAutomaticUsage,
          ),
          if (!canToggle)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(l10n.locationConsentUpdateRequired),
            ),
          if (settings.setupStatus ==
              LocationSetupStatus.startingLocationRequired)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextButton(
                onPressed: busy ? null : onLocations,
                child: Text(l10n.locationSetupStartingPointRequired),
              ),
            ),
          if (settings.automaticUsageEnabled)
            ListTile(
              leading: const Icon(Icons.group_off_outlined),
              title: Text(l10n.locationExcludedGroups),
              trailing: Icon(context.chevronForward),
              onTap: onExclusions,
            ),
        ],
      ),
    );
  }
}
