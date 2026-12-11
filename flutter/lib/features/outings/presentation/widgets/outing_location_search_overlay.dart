import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_search_results.dart';

class OutingLocationSearchOverlay extends StatelessWidget {
  const OutingLocationSearchOverlay({
    super.key,
    required this.query,
    required this.searchFocus,
    required this.onSearch,
    required this.onLocate,
    required this.onChoose,
    required this.embedded,
    required this.searching,
    required this.catalog,
    required this.includeGeocodingSearch,
  });

  final TextEditingController query;
  final FocusNode searchFocus;
  final ValueChanged<String> onSearch;
  final VoidCallback onLocate;
  final ValueChanged<Place> onChoose;
  final bool embedded;
  final bool searching;
  final PlaceCatalogProvider? catalog;
  final bool includeGeocodingSearch;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topCenter,
    child: SafeArea(
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MapSearchBar(
                controller: query,
                focusNode: searchFocus,
                onChanged: onSearch,
                leading: embedded ? null : const BackButton(),
                trailing: Selector<PickLocationProvider, bool>(
                  selector: (_, picker) => picker.locating,
                  builder: (_, locating, _) => MapCurrentLocationButton(
                    busy: locating,
                    onPressed: onLocate,
                  ),
                ),
              ),
              if (searching)
                Flexible(
                  child: OutingLocationSearchResults(
                    onChoose: onChoose,
                    query: query,
                    catalog: catalog,
                    includeGeocodingSearch: includeGeocodingSearch,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
