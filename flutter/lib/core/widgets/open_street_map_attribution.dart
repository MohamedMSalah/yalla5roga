import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class OpenStreetMapAttribution extends StatelessWidget {
  const OpenStreetMapAttribution({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => launchUrl(
      Uri.parse('https://www.openstreetmap.org/copyright'),
      mode: LaunchMode.externalApplication,
    ),
    child: Text(
      '© OpenStreetMap contributors · ODbL 1.0',
      style: context.texts.bodySmall,
    ),
  );
}
