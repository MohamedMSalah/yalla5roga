import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/route_preview/domain/route_preview_entity.dart';

class ExternalNavigationAction extends StatelessWidget {
  const ExternalNavigationAction({super.key, required this.destination});

  final RoutePreviewPoint destination;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.open_in_new, size: 20),
    label: Text(context.l10n.routePreviewExternal),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(double.infinity, AppSizes.touchTarget),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
    ),
    onPressed: () async {
      final point = destination.point;
      final opened = await AppLauncher.openDirections(
        latitude: point.latitude,
        longitude: point.longitude,
        query: destination.name ?? '',
      );
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.couldNotOpenLink)));
      }
    },
  );
}
