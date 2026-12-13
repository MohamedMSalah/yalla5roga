import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/invites/presentation/providers/invite_deep_link_provider.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';
import 'package:yalla_5roga/features/splash/presentation/pages/splash_page.dart';
import 'package:yalla_5roga/features/splash/presentation/providers/onboarding_provider.dart';
import 'package:yalla_5roga/features/splash/presentation/widgets/onboarding_artwork.dart';

void main() {
  testWidgets('an authenticated invite stays queued until the shell is ready', (
    tester,
  ) async {
    final fixture = await _mount(tester);
    final shell = ShellProvider();
    final groups = GroupsProvider(repository: _Groups(), shell: shell);
    final links = InviteDeepLinkProvider(
      prefs: fixture.prefs,
      isAuthenticated: () => true,
      groups: groups,
      shell: shell,
      appLinks: _InviteLink(),
    );
    addTearDown(links.dispose);
    addTearDown(groups.dispose);
    addTearDown(shell.dispose);
    await links.initialize();
    await links.flushPendingNavigation();
    await tester.pumpAndSettle();
    expect(links.pending?.groupId, 'test-group');
    expect(shell.index, 0);
    expect(find.byType(SplashPage), findsOneWidget);
  });

  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      testWidgets('onboarding swipes in $language with dark mode $dark', (
        tester,
      ) async {
        final fixture = await _mount(tester, language: language, dark: dark);
        final l = L10n(Locale(language));
        final pages = find.byType(PageView);
        final context = tester.element(pages);
        expect(
          Directionality.of(context),
          language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(
          Theme.of(context).brightness,
          dark ? Brightness.dark : Brightness.light,
        );
        expect(
          find.textContaining(l.onboardingDiscover, findRichText: true),
          findsOneWidget,
        );
        final swipe = Offset(language == 'ar' ? 260 : -260, 0);
        await tester.drag(pages, swipe);
        await tester.pumpAndSettle();
        expect(
          find.textContaining(l.onboardingGroups, findRichText: true),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip(l.onboardingNext));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(l.onboardingMeetup, findRichText: true),
          findsOneWidget,
        );
        expect(find.text(l.onboardingCreateAccount), findsOneWidget);
        expect(find.text(l.onboardingSignIn), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(fixture.prefs.getBool(OnboardingProvider.completionKey), isNull);
        expect(tester.binding.hasScheduledFrame, isFalse);
      });
    }
  }

  for (final choice in ['create', 'signIn', 'skip']) {
    testWidgets('$choice opens the correct auth tab and retains completion', (
      tester,
    ) async {
      final fixture = await _mount(tester);
      const l = L10n(Locale('en'));
      if (choice == 'skip') {
        await tester.tap(find.text(l.onboardingSkip));
      } else {
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byTooltip(l.onboardingNext));
          await tester.pumpAndSettle();
        }
        await tester.tap(
          find.text(
            choice == 'create' ? l.onboardingCreateAccount : l.onboardingSignIn,
          ),
        );
      }
      await tester.pumpAndSettle();
      expect(fixture.auth.isLogin, choice != 'create');
      expect(fixture.prefs.getBool(OnboardingProvider.completionKey), true);
      expect(find.byType(PageView), findsNothing);
    });
  }

  testWidgets(
    'floating artwork ticks and pauses when reduced motion is enabled',
    (tester) async {
      await _mount(tester, reduceMotion: false);
      final art = find.byType(OnboardingArtwork);
      final transforms = find.descendant(
        of: art,
        matching: find.byType(Transform),
      );
      List<double> offsets() => tester
          .widgetList<Transform>(transforms)
          .map((widget) => widget.transform.storage[13])
          .toList();
      final initial = offsets();
      await tester.pump(const Duration(milliseconds: 900));
      expect(offsets(), isNot(initial));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      final paused = offsets();
      await tester.pump(const Duration(milliseconds: 900));
      expect(offsets(), paused);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );
}

Future<({SharedPreferences prefs, AuthProvider auth})> _mount(
  WidgetTester tester, {
  String language = 'en',
  bool dark = false,
  bool reduceMotion = true,
}) async {
  Get.testMode = true;
  addTearDown(Get.reset);
  await tester.binding.setSurfaceSize(const Size(350, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  SharedPreferences.setMockInitialValues({AppConstants.localeKey: language});
  final prefs = await SharedPreferences.getInstance();
  final locale = LocaleProvider(prefs);
  final auth = AuthProvider(repository: _AuthRepository());
  addTearDown(locale.dispose);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider.value(value: prefs),
        ChangeNotifierProvider.value(value: locale),
        ChangeNotifierProvider.value(value: auth),
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, locale, _) => GetMaterialApp(
          locale: locale.locale,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          theme: dark
              ? AppTheme.dark(locale.locale)
              : AppTheme.light(locale.locale),
          builder: (context, child) {
            Responsive.init(context);
            return child!;
          },
          home: const SplashPage(),
        ),
      ),
    ),
  );
  await tester.pump();
  return (prefs: prefs, auth: auth);
}

class _AuthRepository extends Fake implements AuthRepository {}

class _Groups extends Fake implements GroupsRepository {}

class _InviteLink extends Fake implements AppLinks {
  @override
  Stream<Uri> get uriLinkStream => const Stream.empty();

  @override
  Future<Uri?> getInitialLink() async =>
      Uri.parse('yalla5roga://invite?invitationId=fixture&groupId=test-group');
}
