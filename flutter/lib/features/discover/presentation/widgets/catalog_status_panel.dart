import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/catalog_installation_copy.dart';

class CatalogStatusPanel extends StatelessWidget {
  const CatalogStatusPanel({super.key, required this.catalog});

  final CatalogInstallationControl catalog;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StreamBuilder<CatalogInstallationProgress?>(
      stream: catalog.catalogInstallation,
      initialData: catalog.currentCatalogInstallation,
      builder: (context, snapshot) {
        final progress = snapshot.data;
        final phase = progress?.phase ?? CatalogInstallationPhase.manifest;
        final detail = progress == null
            ? null
            : catalogTransferDetail(l10n, progress);
        final label = catalogInstallationLabel(l10n, phase);
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Semantics(
              liveRegion: true,
              child: Text(label, style: context.texts.titleMedium),
            ),
            if (phase.active) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: progress?.fraction,
                semanticsLabel: label,
              ),
            ],
            if (detail != null) ...[const SizedBox(height: 12), Text(detail)],
            if (phase.transferring)
              TextButton(
                onPressed: catalog.pauseCatalog,
                child: Text(l10n.catalogPause),
              ),
            if (phase.canRetry || phase == CatalogInstallationPhase.paused)
              TextButton(
                onPressed: catalog.retryCatalog,
                child: Text(phase.canRetry ? l10n.retry : l10n.catalogResume),
              ),
          ],
        );
      },
    );
  }
}
