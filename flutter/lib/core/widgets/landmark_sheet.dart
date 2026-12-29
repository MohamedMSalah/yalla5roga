import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:yalla_5roga/core/maps/discovery_atlas.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';

enum LandmarkAction { directions, destination, point, createOuting }

/// Selection disambiguation happens after hit testing. Every illustration
/// remains at its geographic point, including in very dense views.
Future<Landmark?> chooseLandmark(
  BuildContext context,
  DiscoveryAtlas atlas,
  Iterable<Landmark> sites,
) {
  final lang = context.l10n.locale.languageCode;
  return showModalBottomSheet<Landmark>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final site in sites)
            ListTile(
              leading: Image.asset(site.asset, width: 44, height: 44),
              title: Text(site.label(lang)),
              subtitle: Text(atlas.contextFor(site, lang)),
              onTap: () => Navigator.pop(sheet, site),
            ),
        ],
      ),
    ),
  );
}

Future<void> showLandmark(
  BuildContext context,
  DiscoveryAtlas atlas,
  Landmark site, {
  LatLng? origin,
  ValueChanged<Landmark>? destination,
  ValueChanged<LatLng>? point,
  VoidCallback? onCreateOuting,
  bool directions = false,
}) async {
  final l = context.l10n;
  final language = l.locale.languageCode;
  final title = site.label(language);
  final action = await showModalBottomSheet<LandmarkAction>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Image.asset(
                  site.asset,
                  width: 76,
                  height: 76,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) =>
                      Image.asset('assets/map/landmarks/museum.png', width: 76),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(sheet).textTheme.titleLarge),
                      Text(
                        [
                          l.atlasSite,
                          atlas.contextFor(site, language),
                          if (origin != null)
                            l.catalogDistanceLabel(
                              const Distance().as(
                                    LengthUnit.Meter,
                                    origin,
                                    site.point,
                                  ) /
                                  1000,
                            ),
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l.atlasDescription(site.art)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (key, label, icon) in [
                  if (directions)
                    (
                      LandmarkAction.directions,
                      l.placeDirections,
                      Icons.directions_outlined,
                    ),
                  if (destination != null)
                    (
                      LandmarkAction.destination,
                      l.atlasSelect,
                      Icons.flag_outlined,
                    ),
                  if (point != null)
                    (LandmarkAction.point, l.atlasPoint, Icons.my_location),
                  if (onCreateOuting != null)
                    (
                      LandmarkAction.createOuting,
                      l.discoverCreateOutingHere,
                      Icons.event_available_outlined,
                    ),
                ])
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(sheet, key),
                    icon: Icon(icon, size: 18),
                    label: Text(label),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case LandmarkAction.destination:
      destination!(site);
    case LandmarkAction.point:
      point!(site.point);
    case LandmarkAction.createOuting:
      onCreateOuting?.call();
    case LandmarkAction.directions:
      final ok = await AppLauncher.openDirections(
        latitude: site.point.latitude,
        longitude: site.point.longitude,
        query: title,
      );
      if (!ok && context.mounted) AppSnackBar.show(l.couldNotOpenLink);
    case null:
      return;
  }
}
