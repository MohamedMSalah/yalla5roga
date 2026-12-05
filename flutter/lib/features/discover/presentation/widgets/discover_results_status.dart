import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/catalog_installation_copy.dart';

enum DiscoverResultsStatus {
  loading,
  updating,
  partial,
  offline,
  offlinePartial,
  offlineEmpty,
  offlineUnavailable,
  offlineRatingUnavailable,
  empty,
  ratingEmpty,
  ratingUnavailable,
  failed,
}

class DiscoverResultsStatusRow extends StatelessWidget {
  const DiscoverResultsStatusRow({
    super.key,
    required this.status,
    required this.onRetry,
    this.installation,
    this.onPause,
  });

  final DiscoverResultsStatus status;
  final VoidCallback onRetry;
  final CatalogInstallationProgress? installation;
  final VoidCallback? onPause;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final offline = switch (status) {
      DiscoverResultsStatus.offline ||
      DiscoverResultsStatus.offlinePartial ||
      DiscoverResultsStatus.offlineEmpty ||
      DiscoverResultsStatus.offlineUnavailable ||
      DiscoverResultsStatus.offlineRatingUnavailable => true,
      _ => false,
    };
    final phase = installation?.phase;
    final waiting =
        phase?.active ??
        (status == DiscoverResultsStatus.loading ||
            status == DiscoverResultsStatus.updating);
    final icon = switch (status) {
      DiscoverResultsStatus.loading => Icons.search_rounded,
      DiscoverResultsStatus.updating => Icons.sync_rounded,
      DiscoverResultsStatus.partial => Icons.download_outlined,
      DiscoverResultsStatus.offline ||
      DiscoverResultsStatus.offlinePartial ||
      DiscoverResultsStatus.offlineEmpty ||
      DiscoverResultsStatus.offlineUnavailable ||
      DiscoverResultsStatus.offlineRatingUnavailable => Icons.wifi_off_rounded,
      DiscoverResultsStatus.empty => Icons.search_off_rounded,
      DiscoverResultsStatus.ratingEmpty ||
      DiscoverResultsStatus.ratingUnavailable => Icons.star_outline_rounded,
      DiscoverResultsStatus.failed => Icons.error_outline_rounded,
    };
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
        child: Row(
          spacing: 8,
          children: [
            if (waiting)
              SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: installation?.fraction,
                ),
              )
            else
              Icon(icon, size: 18, color: palette.textSecondary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _message(context.l10n),
                  maxLines: offline ? 1 : null,
                  overflow: offline ? TextOverflow.ellipsis : null,
                  style: context.texts.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ),
            if (status == DiscoverResultsStatus.failed ||
                phase?.canRetry == true ||
                phase == CatalogInstallationPhase.paused)
              IconButton(
                icon: Icon(
                  phase == CatalogInstallationPhase.paused
                      ? Icons.play_arrow_rounded
                      : Icons.refresh_rounded,
                ),
                tooltip: phase == CatalogInstallationPhase.paused
                    ? context.l10n.catalogResume
                    : context.l10n.retry,
                onPressed: onRetry,
              ),
            if (phase?.transferring == true && onPause != null)
              IconButton(
                icon: const Icon(Icons.pause_rounded),
                tooltip: context.l10n.catalogPause,
                onPressed: onPause,
              ),
          ],
        ),
      ),
    );
  }

  String _message(L10n l10n) {
    final progress = installation;
    if (progress == null) return _statusMessage(l10n);
    final label = catalogInstallationLabel(l10n, progress.phase);
    final detail = progress.phase.transferring
        ? catalogTransferDetail(l10n, progress)
        : null;
    return detail == null ? label : '$label $detail';
  }

  String _statusMessage(L10n l10n) => switch (status) {
    DiscoverResultsStatus.loading => l10n.discoverCatalogLoading,
    DiscoverResultsStatus.updating => l10n.discoverCatalogUpdating,
    DiscoverResultsStatus.partial => l10n.discoverCatalogPartial,
    DiscoverResultsStatus.offline => l10n.discoverCatalogOffline,
    DiscoverResultsStatus.offlinePartial => l10n.discoverCatalogOfflinePartial,
    DiscoverResultsStatus.offlineEmpty => l10n.discoverCatalogOfflineEmpty,
    DiscoverResultsStatus.offlineUnavailable =>
      l10n.discoverCatalogOfflineUnavailable,
    DiscoverResultsStatus.offlineRatingUnavailable =>
      l10n.discoverCatalogOfflineRatingUnavailable,
    DiscoverResultsStatus.empty => l10n.discoverCatalogNoResults,
    DiscoverResultsStatus.ratingEmpty => l10n.discoverNoMinimumRatingResults,
    DiscoverResultsStatus.ratingUnavailable =>
      l10n.placeRatingRankingUnavailable,
    DiscoverResultsStatus.failed => l10n.discoverCatalogLookupFailed,
  };
}
