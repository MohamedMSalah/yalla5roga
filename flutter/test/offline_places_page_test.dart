import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/offline_places_page.dart';

class _Catalog extends Fake
    implements RegionalCatalog, CatalogInstallationControl {
  static const region = (
    id: 'giza',
    nameEn: 'Giza',
    nameAr: 'الجيزة',
    downloadBytes: 16384,
    places: 12,
  );
  bool installed = false;
  @override
  Future<OfflineCatalog> offlineCatalog({bool refresh = false}) async => (
    available: const [region],
    installed: installed ? const [region] : const <OfflineRegion>[],
    storageBytes: installed ? 81920 : 4096,
    nationwide: false,
  );
  @override
  Future<void> downloadRegion(String id) async {
    expect(id, region.id);
    installed = true;
  }

  @override
  Future<void> removeRegion(String? id) async {
    expect(id, region.id);
    installed = false;
  }

  @override
  Stream<CatalogInstallationProgress?> get catalogInstallation =>
      const Stream.empty();
  @override
  CatalogInstallationProgress? get currentCatalogInstallation => null;
}

void main() {
  for (final locale in L10n.supportedLocales) {
    testWidgets(
      'select and remove an offline region in ${locale.languageCode}',
      (tester) async {
        addTearDown(Get.reset);
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final catalog = _Catalog();
        final ar = locale.languageCode == 'ar';
        final l10n = L10n(locale);
        await tester.pumpWidget(
          Provider<CatalogInstallationControl>.value(
            value: catalog,
            child: GetMaterialApp(
              locale: locale,
              theme: ar ? ThemeData.dark() : ThemeData.light(),
              supportedLocales: L10n.supportedLocales,
              localizationsDelegates: const [
                L10n.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const OfflinePlacesPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(ar ? 'الجيزة' : 'Giza'), findsOneWidget);
        expect(catalog.installed, isFalse);
        await tester.tap(find.byIcon(Icons.download_rounded));
        await tester.pumpAndSettle();
        expect(catalog.installed, isTrue);
        expect(find.textContaining(l10n.offlineInstalled), findsOneWidget);
        await tester.tap(find.byIcon(Icons.delete_outline_rounded));
        await tester.pumpAndSettle();
        expect(catalog.installed, isTrue);
        await tester.tap(find.text(l10n.offlineRemove).last);
        await tester.pumpAndSettle();
        expect(catalog.installed, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
