import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/app_launcher.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/providers/saved_locations_provider.dart';

Future<void> openOutingDirections(
  BuildContext context,
  PlaceLocation? Function() currentDestination, {
  Future<bool> Function({
        LatLng? origin,
        double? latitude,
        double? longitude,
        required String query,
      })
      launch =
      AppLauncher.openDirections,
}) async {
  final saved = context.read<SavedLocationsProvider>();
  final session = saved.session;
  bool active() => context.mounted && saved.matchesSession(session);
  if (!saved.hasLoaded || saved.locations.isEmpty) await saved.refresh();
  if (!context.mounted || !active() || currentDestination() == null) return;
  if (saved.locations.isEmpty) {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const MyLocationsPage()));
    return;
  }

  final id = saved.locations.length == 1
      ? saved.locations.single.id
      : await showModalBottomSheet<String>(
          context: context,
          useSafeArea: true,
          showDragHandle: true,
          builder: (sheet) => ListenableBuilder(
            listenable: saved,
            builder: (context, _) {
              if (!saved.matchesSession(session)) {
                return const SizedBox.shrink();
              }
              final locations = saved.locations;
              return SafeArea(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: locations.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return ListTile(
                        title: Text(
                          context.l10n.directionsOrigin,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      );
                    }
                    final location = locations[index - 1];
                    return ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(location.name),
                      subtitle: (location.address ?? '').trim().isEmpty
                          ? null
                          : Text(location.address!),
                      onTap: () => Navigator.pop(sheet, location.id),
                    );
                  },
                ),
              );
            },
          ),
        );
  if (id == null || !active()) return;
  final location = saved.locations.where((item) => item.id == id).firstOrNull;
  final destination = currentDestination();
  if (location == null || destination == null) return;
  final opened = await launch(
    origin: LatLng(location.latitude, location.longitude),
    latitude: destination.hasCoordinates ? destination.latitude : null,
    longitude: destination.hasCoordinates ? destination.longitude : null,
    query: destination.label,
  );
  if (!opened && context.mounted && saved.matchesSession(session)) {
    AppSnackBar.show(context.l10n.couldNotOpenLink);
  }
}
