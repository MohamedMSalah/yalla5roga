import 'package:intl/intl.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

String catalogInstallationLabel(L10n l10n, CatalogInstallationPhase phase) =>
    switch (phase) {
      CatalogInstallationPhase.manifest => l10n.catalogPreparingDownload,
      CatalogInstallationPhase.downloading => l10n.discoverCatalogDownloading,
      CatalogInstallationPhase.resumed => l10n.catalogResuming,
      CatalogInstallationPhase.downloaded => l10n.catalogDownloaded,
      CatalogInstallationPhase.verifying => l10n.catalogVerifying,
      CatalogInstallationPhase.decompressing => l10n.catalogDecompressing,
      CatalogInstallationPhase.preparing => l10n.discoverCatalogPreparing,
      CatalogInstallationPhase.installing => l10n.catalogInstalling,
      CatalogInstallationPhase.indexing => l10n.discoverCatalogIndexing,
      CatalogInstallationPhase.validating => l10n.catalogValidating,
      CatalogInstallationPhase.activating => l10n.catalogActivating,
      CatalogInstallationPhase.applyingDelta => l10n.catalogApplyingDelta,
      CatalogInstallationPhase.waiting => l10n.catalogWaiting,
      CatalogInstallationPhase.paused => l10n.catalogPaused,
      CatalogInstallationPhase.failed => l10n.catalogFailed,
      CatalogInstallationPhase.insufficientStorage =>
        l10n.catalogInsufficientStorage,
      CatalogInstallationPhase.ready => l10n.catalogReady,
    };

String? catalogTransferDetail(L10n l10n, CatalogInstallationProgress progress) {
  final bytes = progress.downloadedBytes;
  if (bytes == null) return null;
  final total = progress.totalBytes;
  final eta = progress.eta;
  final percent = catalogDownloadPercent(progress);
  return [
    if (percent != null)
      NumberFormat.percentPattern(l10n.locale.languageCode)
          .format(percent / 100),
    l10n.catalogTransferred(bytes, total),
    if (eta != null && progress.phase.transferring)
      l10n.catalogTimeRemaining(eta),
  ].join(' · ');
}

int? catalogDownloadPercent(CatalogInstallationProgress progress) {
  final bytes = progress.downloadedBytes;
  final total = progress.totalBytes;
  if (bytes == null || total == null || total <= 0) return null;
  return (bytes * 100 ~/ total).clamp(0, 100);
}
