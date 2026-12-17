import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/offline_places_provider.dart';

class OfflinePlacesPage extends StatelessWidget {
  const OfflinePlacesPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => OfflinePlacesProvider(
      context.read<CatalogInstallationControl>() as RegionalCatalog,
    )..refresh(),
    child: const _OfflinePlacesBody(),
  );
}

class _OfflinePlacesBody extends StatelessWidget {
  const _OfflinePlacesBody();

  String? _preferredRegion(BuildContext context) {
    final api = context.read<AppConfig?>()?.apiBaseUrl;
    if (api == null) return null;
    final owner = context.read<AuthProvider?>()?.user?.id ?? 'guest';
    final raw = context.read<SharedPreferences?>()?.getString(
      'discover.map.$api.$owner',
    );
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      if (data is Map && data['governorateId'] is String) {
        return data['governorateId'] as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<OfflinePlacesProvider>();
    final data = state.data;
    final arabic = l10n.locale.languageCode == 'ar';
    final preferred = _preferredRegion(context);
    final installed = {
      for (final r in data?.installed ?? const <OfflineRegion>[]) r.id: r,
    };
    final available = {
      for (final r in data?.available ?? const <OfflineRegion>[])
        if (!installed.containsKey(r.id)) r.id: r,
    };
    final suggested = available.remove(preferred);
    Widget row(OfflineRegion? region, {required bool saved}) {
      final name = region == null
          ? l10n.offlineNationwide
          : arabic
          ? region.nameAr
          : region.nameEn;
      final action = saved ? l10n.offlineRemove : l10n.offlineDownload;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(name),
        subtitle: Text(
          [
            if (saved) l10n.offlineInstalled,
            if (!saved && region?.id == preferred && region?.places != 0)
              l10n.offlineSuggested,
            if (region != null) l10n.offlinePlaceCount(region.places),
            if (!saved && region != null)
              l10n.catalogTransferred(region.downloadBytes, null),
          ].join(' · '),
        ),
        trailing: IconButton(
          tooltip: '$action · $name',
          icon: Icon(
            saved ? Icons.delete_outline_rounded : Icons.download_rounded,
          ),
          onPressed: state.busy || (!saved && region?.places == 0)
              ? null
              : () async {
                  if (!saved) {
                    await state.download(region!.id);
                    return;
                  }
                  final confirmed = await AppAlert.confirm(
                    title: l10n.offlineRemove,
                    message: l10n.offlineConfirm(name),
                    confirmText: l10n.offlineRemove,
                    cancelText: l10n.cancel,
                    destructive: true,
                  );
                  if (confirmed && context.mounted) {
                    await state.remove(region?.id);
                  }
                },
        ),
      );
    }

    final progress = context.read<CatalogInstallationControl>();
    final nearby =
        progress is NearbyDiscovery &&
        (progress as NearbyDiscovery).nearbyEnabled;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.offlinePlaces),
        actions: [
          IconButton(
            tooltip: MaterialLocalizations.of(context)
                .refreshIndicatorSemanticLabel,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: state.busy ? null : state.refresh,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(nearby ? l10n.nearbyStorageHint : l10n.offlinePlacesHint),
            if (nearby && (progress as NearbyDiscovery).offlineCoverageLimited)
              Semantics(
                liveRegion: true,
                child: Text(l10n.nearbyStorageLimited),
              ),
            if (data != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  l10n.offlineStorage(data.storageBytes),
                  style: context.texts.titleSmall,
                ),
              ),
            if (state.busy)
              StreamBuilder<CatalogInstallationProgress?>(
                stream: progress.catalogInstallation,
                initialData: progress.currentCatalogInstallation,
                builder: (_, snapshot) =>
                    LinearProgressIndicator(value: snapshot.data?.fraction),
              ),
            if (data?.nationwide == true)
              row(null, saved: true)
            else ...[
              for (final r in installed.values) row(r, saved: true),
              if (suggested != null) row(suggested, saved: false),
              for (final r in available.values) row(r, saved: false),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: SelectableText(
                '© OpenStreetMap contributors · ODbL 1.0\n'
                'https://www.openstreetmap.org/copyright\n'
                'Overture Maps Foundation · https://docs.overturemaps.org/attribution/',
              ),
            ),
            if (state.failed ||
                (!nearby &&
                    !state.busy &&
                    data?.nationwide != true &&
                    data?.available.isEmpty != false))
              Semantics(liveRegion: true, child: Text(l10n.offlineUnavailable)),
          ],
        ),
      ),
    );
  }
}
