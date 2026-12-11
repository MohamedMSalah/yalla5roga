import 'package:flutter/material.dart';

import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_map_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_results_state.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_results_status.dart';

class DiscoverCatalogResultsStatus extends StatelessWidget {
  const DiscoverCatalogResultsStatus({
    super.key,
    required this.status,
    required this.catalog,
  });

  final DiscoverResultsStatus status;
  final DiscoverMapProvider catalog;

  @override
  Widget build(BuildContext context) {
    final control = catalog.installationControl;
    if (status != DiscoverResultsStatus.updating || control == null) {
      return DiscoverResultsStatusRow(
        status: status,
        installation: status == DiscoverResultsStatus.updating
            ? catalog.catalogInstallation
            : null,
        onRetry: () => catalog.load(force: true),
      );
    }
    return StreamBuilder<CatalogInstallationProgress?>(
      stream: control.catalogInstallation,
      initialData: control.currentCatalogInstallation,
      builder: (context, snapshot) => DiscoverResultsStatusRow(
        status: status,
        installation: snapshot.data,
        onPause: control.pauseCatalog,
        onRetry: control.retryCatalog,
      ),
    );
  }
}
