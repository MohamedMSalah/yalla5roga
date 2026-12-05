import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/features/discover/domain/entities/suggested_place.dart';
import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/discover_place_card.dart';

class _Repository extends Fake implements DiscoverRepository {
  @override
  Stream<void> get catalogChanges => const Stream.empty();
}

void main() {
  for (final (language, dark, width) in [
    ('en', false, 360.0),
    ('ar', true, 320.0),
  ]) {
    testWidgets(
      'card fits long $language text at 2x in ${dark ? 'dark' : 'light'} mode',
      (tester) async {
        final store = DiscoverProvider(repository: _Repository());
        addTearDown(store.dispose);
        final locale = Locale(language);
        const address =
            '25 شارع التحرير بجوار ميدان الدقي، الجيزة والقاهرة الكبرى';
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: store,
            child: MaterialApp(
              locale: locale,
              supportedLocales: L10n.supportedLocales,
              localizationsDelegates: const [
                L10n.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppPalette.discoverTheme(
                ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: const TextScaler.linear(2),
                ),
                child: child!,
              ),
              home: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: width,
                    child: DiscoverPlaceCard(
                      place: const SuggestedPlace(
                        id: 'place',
                        name: 'Long place name in English and Arabic',
                        nameAr: 'اسم مكان طويل في محافظة القاهرة الكبرى',
                        area: '',
                        address: address,
                        vibe: OutingVibe.food,
                        coverImageUrl: '',
                        branchCount: 2,
                      ),
                      category: null,
                      vibes: 'Family gatherings and outdoor tables',
                      distanceKm: 12.5,
                      selected: true,
                      onSelect: () {},
                      onBranches: () {},
                      onDetails: () {},
                      onCreate: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final card = find.byType(DiscoverPlaceCard);
        expect(card, findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(of: card, matching: find.byType(Scrollable)),
          findsNothing,
        );
        final addressText = find.text(address);
        expect(addressText, findsOneWidget);
        expect(tester.widget<Text>(addressText).maxLines, isNull);
        expect(
          tester
              .getRect(card)
              .contains(
                tester.getRect(addressText).bottomRight - const Offset(1, 1),
              ),
          isTrue,
        );
      },
    );
  }
}
