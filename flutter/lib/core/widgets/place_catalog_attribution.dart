import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/open_street_map_attribution.dart';

class PlaceCatalogAttribution extends StatelessWidget {
  const PlaceCatalogAttribution({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      const OpenStreetMapAttribution(),
      TextButton(
        onPressed: () => launchUrl(
          Uri.parse('https://docs.overturemaps.org/attribution/'),
          mode: LaunchMode.externalApplication,
        ),
        child: Text(
          'Overture Maps Foundation · CDLA Permissive 2.0',
          style: context.texts.bodySmall,
        ),
      ),
    ],
  );
}
