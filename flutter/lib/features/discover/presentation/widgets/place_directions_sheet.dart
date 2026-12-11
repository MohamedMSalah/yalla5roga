import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class PlaceDirectionsSheet extends StatelessWidget {
  const PlaceDirectionsSheet({super.key, required this.apps});

  final List<NavigationApp> apps;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.placeChooseNavigationApp,
            style: context.texts.titleLarge,
          ),
          for (final app in apps)
            ListTile(
              leading: Icon(switch (app) {
                NavigationApp.waze => Icons.navigation_outlined,
                NavigationApp.browser => Icons.language_outlined,
                _ => Icons.map_outlined,
              }),
              title: Text(switch (app) {
                NavigationApp.deviceMaps => context.l10n.placeDeviceMaps,
                NavigationApp.googleMaps => context.l10n.placeGoogleMaps,
                NavigationApp.appleMaps => context.l10n.placeAppleMaps,
                NavigationApp.waze => context.l10n.placeWaze,
                NavigationApp.browser => context.l10n.placeBrowser,
              }),
              onTap: () => Navigator.pop(context, app),
            ),
        ],
      ),
    ),
  );
}
