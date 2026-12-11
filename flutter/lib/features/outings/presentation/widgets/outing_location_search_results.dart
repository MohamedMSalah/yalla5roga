import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/catalog_load_more.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_catalog_filters.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';

class OutingLocationSearchResults extends StatelessWidget {
  const OutingLocationSearchResults({
    super.key,
    required this.onChoose,
    required this.query,
    this.catalog,
    required this.includeGeocodingSearch,
  });
  final PlaceCatalogProvider? catalog;
  final bool includeGeocodingSearch;

  final ValueChanged<Place> onChoose;
  final TextEditingController query;

  @override
  Widget build(BuildContext context) {
    final picker = context.watch<PickLocationProvider>();
    final l10n = context.l10n;

    final places = [
      if (catalog case final publicCatalog?)
        ...publicCatalog.places.map((place) => place.toOutingPlace()),
      if (catalog == null || includeGeocodingSearch)
        ...(query.text.trim().isEmpty ? picker.catalog : picker.results).where(
          (place) => place.status == 'active',
        ),
    ];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        children: [
          if (catalog case final catalog?) ...[
            PlaceCatalogFilters(catalog: catalog),
            CatalogLoadMore(catalog: catalog),
          ],
          for (final place in places)
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(place.displayName(l10n.locale.languageCode)),
              subtitle: place.area.isEmpty ? null : Text(place.area),
              onTap: () => onChoose(place),
            ),
          if (catalog != null && picker.results.any((p) => p.id.isEmpty)) ...[
            ListTile(title: Text(l10n.catalogSearchLocations)),
            for (final hit in picker.results.where((p) => p.id.isEmpty))
              ListTile(
                leading: const Icon(Icons.travel_explore),
                title: Text(hit.name),
                subtitle: Text(hit.area),
                onTap: () => onChoose(hit),
              ),
          ],
          if (!picker.searching && places.isEmpty && !picker.searchFailed)
            ListTile(title: Text(l10n.mapNoResults)),
          if (picker.searchFailed)
            ListTile(
              title: Text(l10n.mapLookupFailed),
              trailing: IconButton(
                tooltip: l10n.tryAgain,
                onPressed: () => picker.search(query.text, retry: true),
                icon: const Icon(Icons.refresh),
              ),
            ),
          if (picker.attribution case final credit?)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                credit,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }
}
