import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/discover/data/services/catalog_download_notifications.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/catalog_installation_copy.dart';

/// Mirrors the repository's catalog state to native notifications.
class CatalogNotificationsBootstrap extends StatefulWidget {
  const CatalogNotificationsBootstrap({super.key, required this.child});

  final Widget child;

  @override
  State<CatalogNotificationsBootstrap> createState() =>
      _CatalogNotificationsBootstrapState();
}

class _CatalogNotificationsBootstrapState
    extends State<CatalogNotificationsBootstrap> {
  late final CatalogInstallationControl _catalog;
  late final LocaleProvider _locale;
  late final CatalogDownloadNotifications _notifications;
  StreamSubscription<CatalogInstallationProgress?>? _progress;
  bool _notificationStarted = false;
  bool _failureAnnounced = false;
  bool _statusOpen = false;

  @override
  void initState() {
    super.initState();
    _catalog = context.read<CatalogInstallationControl>();
    _locale = context.read<LocaleProvider>();
    _notifications = CatalogDownloadNotifications(onAction: _onAction);
    _locale.addListener(_refresh);
    _progress = _catalog.catalogInstallation.listen(_publish);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_notifications.initialize());
      _refresh();
    });
  }

  void _refresh() => _publish(_catalog.currentCatalogInstallation);

  void _publish(CatalogInstallationProgress? progress) {
    if (!mounted || progress == null) return;
    final phase = progress.phase;
    if (!progress.showSystemProgress) {
      if (!_notificationStarted && phase == CatalogInstallationPhase.ready) {
        unawaited(_notifications.clear());
      }
      return;
    }
    if (phase.transferring ||
        progress.downloadedBytes != null ||
        phase.canRetry ||
        phase == CatalogInstallationPhase.paused ||
        (phase.active && phase != CatalogInstallationPhase.manifest)) {
      _notificationStarted = true;
    }
    if (!_notificationStarted) return;
    final l10n = L10n(_locale.locale);
    final label = catalogInstallationLabel(l10n, phase);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final percent =
        phase.transferring || phase == CatalogInstallationPhase.paused
        ? catalogDownloadPercent(progress)
        : null;
    final detail = phase == CatalogInstallationPhase.ready
        ? null
        : catalogTransferDetail(
            l10n,
            progress,
            includePercent: !android || percent == null,
          );
    final action = phase.transferring
        ? CatalogNotificationAction.pause
        : phase == CatalogInstallationPhase.paused
        ? CatalogNotificationAction.resume
        : phase.canRetry
        ? CatalogNotificationAction.retry
        : null;
    final announce =
        phase == CatalogInstallationPhase.ready ||
        phase.canRetry && !_failureAnnounced;
    _failureAnnounced = phase.canRetry;
    unawaited(
      _notifications.update(
        CatalogNotificationUpdate(
          title: android ? label : l10n.appName,
          phase: phase,
          body: android
              ? detail ?? ''
              : (detail == null ? label : '$label · $detail'),
          percentLabel: android && percent != null
              ? catalogDownloadPercentLabel(l10n, percent)
              : null,
          openLabel: l10n.catalogOpenApp,
          action: action,
          actionLabel: switch (action) {
            CatalogNotificationAction.pause => l10n.catalogPause,
            CatalogNotificationAction.resume => l10n.catalogResume,
            CatalogNotificationAction.retry => l10n.retry,
            _ => null,
          },
          ongoing: phase.active,
          keepRunning:
              phase.active && phase != CatalogInstallationPhase.manifest,
          extendIosExecution:
              phase.active &&
              !phase.transferring &&
              phase != CatalogInstallationPhase.manifest,
          announceOnIos: announce,
          percent: percent,
        ),
      ),
    );
  }

  Future<void> _onAction(CatalogNotificationAction action) async {
    if (!mounted) return;
    switch (action) {
      case CatalogNotificationAction.pause:
        await _catalog.pauseCatalog();
      case CatalogNotificationAction.resume:
      case CatalogNotificationAction.retry:
        unawaited(_catalog.retryCatalog());
      case CatalogNotificationAction.backgroundExpired:
        _catalog.suspendCatalogTransfer();
      case CatalogNotificationAction.open:
        if (_statusOpen) return;
        _statusOpen = true;
        final route = Get.to<void>(() => _CatalogStatusPage(catalog: _catalog));
        if (route == null) {
          _statusOpen = false;
        } else {
          unawaited(route.whenComplete(() => _statusOpen = false));
        }
    }
  }

  @override
  void dispose() {
    _locale.removeListener(_refresh);
    unawaited(_progress?.cancel());
    unawaited(_notifications.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _CatalogStatusPage extends StatelessWidget {
  const _CatalogStatusPage({required this.catalog});

  final CatalogInstallationControl catalog;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.catalogStatusTitle)),
      body: SafeArea(
        child: StreamBuilder<CatalogInstallationProgress?>(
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
                if (detail != null) ...[
                  const SizedBox(height: 12),
                  Text(detail),
                ],
                if (phase.transferring)
                  TextButton(
                    onPressed: catalog.pauseCatalog,
                    child: Text(l10n.catalogPause),
                  ),
                if (phase.canRetry || phase == CatalogInstallationPhase.paused)
                  TextButton(
                    onPressed: catalog.retryCatalog,
                    child: Text(
                      phase.canRetry ? l10n.retry : l10n.catalogResume,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
