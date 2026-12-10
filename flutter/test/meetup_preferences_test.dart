import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_preferences.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/repositories/smart_meetup_repository.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/smart_meetup_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_preferences_summary.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_preferences_bottom_sheet.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_primary_action.dart';

void main() {
  testWidgets('preferences and reset stay local until Apply', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _MeetupFixture();
    final provider = SmartMeetupProvider.standalone(repository, 'account');
    addTearDown(provider.dispose);
    await provider.open();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: ListenableBuilder(
            listenable: provider,
            builder: (context, _) => SingleChildScrollView(
              child: Column(
                children: [
                  MeetupPreferencesSummary(
                    provider: provider,
                    session: provider.session!,
                  ),
                  MeetupSearchButton(
                    provider: provider,
                    session: provider.session!,
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final open = find.widgetWithText(ListTile, 'Search governorates');
    final close = find.byTooltip('Close');
    final apply = find.widgetWithText(FilledButton, 'Apply Preferences');
    final reset = find.widgetWithText(TextButton, 'Reset');
    final affordable = find.widgetWithText(FilterChip, r'$  Affordable');
    final moderate = find.widgetWithText(FilterChip, r'$$  Moderate');

    final cairo = find.widgetWithText(FilterChip, 'Cairo Governorate');
    final giza = find.widgetWithText(FilterChip, 'Giza Governorate');
    final search = find.widgetWithText(MeetupPrimaryAction, 'Find Meetups');
    final summary = find.text('Cairo Governorate & Giza Governorate');
    expect(tester.widget<MeetupPrimaryAction>(search).onPressed, isNotNull);
    await tap(open);
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
    await tap(giza);
    await tap(giza);
    expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
    await tap(affordable);
    await tap(close);
    expect(repository.writes, 0);
    expect(find.widgetWithText(ActionChip, 'Affordable'), findsNothing);

    await tap(open);
    await tap(cairo);
    await tap(giza);
    await tap(
      find.descendant(
        of: find.byType(MeetupPreferencesBottomSheet),
        matching: find.widgetWithText(ExpansionTile, 'Place category'),
      ),
    );
    await tap(find.widgetWithText(FilterChip, 'Museums'));
    await tap(affordable);
    await tap(moderate);
    await tap(find.widgetWithText(ChoiceChip, '4.5+'));
    expect(find.text('Travel fairness'), findsNothing);
    expect(find.text('Maximum travel time'), findsNothing);
    await tap(find.widgetWithText(ChoiceChip, 'Shortest Distance'));
    for (final label in ['Top Rated', 'Budget Friendly']) {
      await tap(find.widgetWithText(FilterChip, label));
    }
    await tap(apply);
    expect(repository.writes, 1);
    expect(repository.current.categoryIds, {'museums'});
    expect(repository.current.budgetLevels, {
      BudgetLevel.affordable,
      BudgetLevel.moderate,
    });
    expect(repository.current.minimumRating, 4.5);
    expect(repository.current.countryId, 'egypt');
    expect(repository.current.governorateIds, {'cairo', 'giza'});
    expect(
      repository.current.optimization,
      MeetupOptimization.shortestDistance,
    );
    expect(tester.widget<MeetupPrimaryAction>(search).onPressed, isNotNull);
    expect(
      repository.current.additionalPriorities,
      OptimizationPriority.values.toSet(),
    );
    expect(find.widgetWithText(ActionChip, 'Museums'), findsOneWidget);
    expect(summary, findsOneWidget);

    await tap(open);
    await tap(reset);
    expect(repository.writes, 1);
    await tap(close);
    expect(summary, findsOneWidget);
    await tap(open);
    await tap(reset);
    await tap(apply);
    expect(repository.writes, 2);
    expect(repository.current.governorateIds, {'cairo', 'giza'});
    expect(repository.current.optimization, MeetupOptimization.balanced);
    expect(find.widgetWithText(ActionChip, 'Museums'), findsNothing);
  });

  for (final language in ['en', 'ar']) {
    for (final mode in ThemeMode.values.where(
      (mode) => mode != ThemeMode.system,
    )) {
      testWidgets('governorate chips render in $language with $mode', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(340, 680));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final provider = SmartMeetupProvider.standalone(
          _MeetupFixture(),
          'account',
        );
        addTearDown(provider.dispose);
        await provider.open();
        final locale = Locale(language);
        final arabic = language == 'ar';
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            theme: ThemeData(colorSchemeSeed: AppPalette.light.brand),
            darkTheme: ThemeData(
              colorSchemeSeed: AppPalette.dark.brand,
              brightness: Brightness.dark,
            ),
            themeMode: mode,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MeetupPreferencesSummary(
                  provider: provider,
                  session: provider.session!,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(
            ListTile,
            arabic ? 'محافظات البحث' : 'Search governorates',
          ),
        );
        await tester.pumpAndSettle();
        final cairo = find.widgetWithText(
          FilterChip,
          arabic ? 'محافظة القاهرة' : 'Cairo Governorate',
        );
        final giza = find.widgetWithText(
          FilterChip,
          arabic ? 'محافظة الجيزة' : 'Giza Governorate',
        );
        expect(
          Directionality.of(tester.element(cairo)),
          arabic ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(
          Theme.of(tester.element(giza)).brightness,
          mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
        );
        expect(cairo.hitTestable(), findsOneWidget);
        expect(giza.hitTestable(), findsOneWidget);
        await tester.tap(giza);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(giza).selected, isTrue);
        expect(tester.widget<FilterChip>(cairo).selected, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _MeetupFixture implements SmartMeetupRepository {
  var writes = 0;
  var current = const MeetupPreferences();

  MeetupSession get _session => MeetupSession(
    id: 'session',
    status: MeetupSessionStatus.active,
    calculation: MeetupCalculationStatus.routingUnavailable,
    preferences: current,
    inputVersion: 1 + writes,
    expiresAt: DateTime.now().add(const Duration(hours: 1)),
    canManage: true,
    readiness: null,
  );

  @override
  Future<Either<Failure, MeetupSession>> openStandalone(String account) async =>
      Right(_session);

  @override
  Future<Either<Failure, MeetupFilterOptions>> filterOptions(
    String account,
  ) async => const Right(
    MeetupFilterOptions(
      categories: [MeetupCategoryOption('museums', 'Museums', 'متاحف')],
      defaultCountryId: 'egypt',
      countries: [MeetupCountryOption('egypt', 'Egypt', 'مصر')],
      governorates: [
        MeetupGovernorateOption(
          'cairo',
          'Cairo Governorate',
          'محافظة القاهرة',
          countryId: 'egypt',
        ),
        MeetupGovernorateOption(
          'giza',
          'Giza Governorate',
          'محافظة الجيزة',
          countryId: 'egypt',
        ),
      ],
    ),
  );

  @override
  Future<Either<Failure, MeetupSession>> update(
    String account,
    String id,
    MeetupPreferences preferences,
  ) async {
    writes++;
    current = preferences;
    return Right(_session);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
