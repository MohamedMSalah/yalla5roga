import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/place_catalog_attribution.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/place_catalog_provider.dart';

class CatalogLoadMore extends StatelessWidget {
  const CatalogLoadMore({super.key, required this.catalog});
  final PlaceCatalogProvider catalog;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: catalog,
    builder: (context, _) => Column(
      children: [
        if (catalog.error != null)
          TextButton(
            onPressed: () => catalog.load(force: true),
            child: Text(context.l10n.catalogRetry),
          ),
        if (catalog.hasMore && !catalog.loading)
          TextButton(
            onPressed: () => catalog.load(more: true),
            child: Text(context.l10n.catalogMore),
          ),
        const PlaceCatalogAttribution(),
      ],
    ),
  );
}
