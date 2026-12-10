import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/widgets/app_switch.dart';
import 'package:yalla_5roga/core/widgets/cairo_skyline_header.dart';
import 'package:yalla_5roga/core/widgets/language_choice.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/invitations/domain/repositories/invitations_repository.dart';
import 'package:yalla_5roga/features/invitations/presentation/providers/invitations_provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/features/notifications/domain/entities/notification_item.dart';
import 'package:yalla_5roga/features/notifications/domain/repositories/notifications_repository.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/outings_repository.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/saved_outings_repository.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/settings_page.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/settings_tile.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

class _Auth extends Fake implements AuthRepository {}

class _Groups extends Fake implements GroupsRepository {}

class _Invitations extends Fake implements InvitationsRepository {}

class _Notifications extends Fake implements NotificationsRepository {
  @override
  Future<Either<Failure, NotificationsFeed>> getNotifications({
    bool forceRefresh = false,
  }) async => const Right(NotificationsFeed(unreadCount: 0, items: []));
}

class _Outings extends Fake implements OutingsRepository {}

class _Saved extends Fake implements SavedOutingsRepository {}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the locale follows the device until the user chooses a language',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final platform = binding.platformDispatcher;
      platform.localesTestValue = const [Locale('en', 'GB')];
      addTearDown(platform.clearLocalesTestValue);

      final locale = LocaleProvider(prefs);
      addTearDown(locale.dispose);
      expect(locale.locale, const Locale('en'));

      platform.localesTestValue = const [Locale('fr'), Locale('ar', 'EG')];
      expect(locale.locale, const Locale('ar'));
      await locale.setLocale(const Locale('ar'));
      platform.localesTestValue = const [Locale('en', 'GB')];
      expect(locale.locale, const Locale('ar'));
      expect(prefs.getString(AppConstants.localeKey), 'ar');
      final restored = LocaleProvider(prefs);
      addTearDown(restored.dispose);
      expect(restored.locale, const Locale('ar'));
      await restored.setLocale(null);
      expect(restored.locale, const Locale('en'));
      expect(prefs.containsKey(AppConstants.localeKey), isFalse);
    },
  );

  test(
    'new installs default to light and persist an explicit choice',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final theme = ThemeProvider(prefs);
      addTearDown(theme.dispose);
      expect(theme.themeMode, ThemeMode.light);

      await theme.setThemeMode(ThemeMode.dark);
      final restored = ThemeProvider(prefs);
      addTearDown(restored.dispose);
      expect(restored.themeMode, ThemeMode.dark);
      await restored.setThemeMode(ThemeMode.light);

      final light = ThemeProvider(prefs);
      addTearDown(light.dispose);
      expect(light.themeMode, ThemeMode.light);
    },
  );

  test('a legacy saved system theme migrates to light', () async {
    SharedPreferences.setMockInitialValues({AppConstants.themeKey: 'system'});
    final prefs = await SharedPreferences.getInstance();
    final theme = ThemeProvider(prefs);
    addTearDown(theme.dispose);
    expect(theme.themeMode, ThemeMode.light);
  });

  testWidgets(
    'Settings uses the shared skyline and lets users override device defaults',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final platform = tester.binding.platformDispatcher;
      platform.localesTestValue = const [Locale('en', 'GB')];
      platform.platformBrightnessTestValue = Brightness.light;
      addTearDown(platform.clearLocalesTestValue);
      addTearDown(platform.clearPlatformBrightnessTestValue);
      await tester.binding.setSurfaceSize(const Size(360, 1280));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(Get.reset);
      final shell = ShellProvider();
      addTearDown(shell.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => LocaleProvider(prefs)),
            ChangeNotifierProvider(create: (_) => ThemeProvider(prefs)),
            ChangeNotifierProvider(
              create: (_) => AuthProvider(repository: _Auth()),
            ),
            ChangeNotifierProvider(
              create: (_) =>
                  GroupsProvider(repository: _Groups(), shell: shell),
            ),
            ChangeNotifierProvider(
              create: (_) => OutingsProvider(repository: _Outings()),
            ),
            ChangeNotifierProvider(
              create: (_) => SavedOutingsProvider(repository: _Saved()),
            ),
            ChangeNotifierProvider(
              create: (_) => InvitationsProvider(repository: _Invitations()),
            ),
            ChangeNotifierProvider(
              create: (_) =>
                  NotificationsProvider(repository: _Notifications()),
            ),
          ],
          child: Consumer2<ThemeProvider, LocaleProvider>(
            builder: (context, theme, locale, _) {
              Get.locale = locale.locale;
              return GetMaterialApp(
                theme: ThemeData.light(),
                darkTheme: ThemeData.dark(),
                themeMode: theme.themeMode,
                locale: locale.locale,
                supportedLocales: L10n.supportedLocales,
                localizationsDelegates: const [
                  L10n.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                home: const Scaffold(body: SettingsPage()),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final settings = find.byType(SettingsPage);
      const english = L10n(Locale('en'));
      expect(find.byType(CairoSkylineHeader), findsOneWidget);
      expect(
        find.text('Manage your account and app preferences'),
        findsNothing,
      );
      expect(Theme.of(tester.element(settings)).brightness, Brightness.light);

      platform.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      // The product defaults to light even when the device is dark.
      expect(Theme.of(tester.element(settings)).brightness, Brightness.light);

      final themeSwitch = find.descendant(
        of: find.ancestor(
          of: find.text(english.appTheme),
          matching: find.byType(SettingsTile),
        ),
        matching: find.byType(AppSwitch),
      );
      await tester.ensureVisible(themeSwitch);
      await tester.tap(themeSwitch);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(settings)).brightness, Brightness.dark);
      expect(prefs.getString(AppConstants.themeKey), 'dark');
      await tester.tap(themeSwitch);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(settings)).brightness, Brightness.light);
      expect(prefs.getString(AppConstants.themeKey), 'light');

      final languageToggle = find.byType(LanguageChoice);
      await tester.ensureVisible(languageToggle);
      await tester.tap(languageToggle);
      await tester.pumpAndSettle();
      expect(Directionality.of(tester.element(settings)), TextDirection.rtl);
      expect(prefs.getString(AppConstants.localeKey), 'ar');

      await tester.ensureVisible(languageToggle);
      await tester.tap(languageToggle);
      await tester.pumpAndSettle();
      expect(Directionality.of(tester.element(settings)), TextDirection.ltr);
      expect(prefs.getString(AppConstants.localeKey), 'en');
    },
  );
}
