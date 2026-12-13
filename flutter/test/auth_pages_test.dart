import 'dart:async';
import 'dart:ui' as ui;

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/otp_input.dart';
import 'package:yalla_5roga/features/auth/domain/entities/phone_verification.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/pages/auth_page.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/pages/password_recovery_page.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_background.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_footer.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_header.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/legal_info_page.dart';

const _english = L10n(Locale('en'));

void main() {
  testWidgets('both auth modes inherit light, dark, and system colors', (
    tester,
  ) async {
    final theme = await _showAuth(
      tester,
      AuthProvider(repository: _Repository()),
    );
    final platform = tester.binding.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);

    void expectPalette(AppPalette palette) {
      final background = find.byType(AuthBackground);
      final base = find.descendant(
        of: background,
        matching: find.byType(ColoredBox),
      );
      expect(tester.widget<ColoredBox>(base).color, palette.background);
      expect(tester.getTopLeft(background), Offset.zero);
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.decoration?.fillColor, palette.inputFill);
      }
      final logo = find.byType(AuthLogo);
      final image = tester.widget<Image>(
        find.descendant(of: logo, matching: find.byType(Image)),
      );
      expect(
        (image.image as AssetImage).assetName,
        AssetConstants.cityAdventureLogo,
      );
      expect(image.fit, BoxFit.contain);
      expect(image.matchTextDirection, isFalse);
      expect(
        find.descendant(of: logo, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
    }

    expect(find.text(_english.authSignInTitle), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expectPalette(AppPalette.light);
    await theme.setThemeMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expectPalette(AppPalette.dark);

    await _tap(tester, _footerAction(_english.authSignUp));
    expect(find.text(_english.authSignUpTitle), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(4));
    expectPalette(AppPalette.dark);
    await theme.setThemeMode(ThemeMode.system);
    platform.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expectPalette(AppPalette.light);
    platform.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expectPalette(AppPalette.dark);
    await _tap(tester, _footerAction(_english.authSignIn));
    expect(find.text(_english.authSignInTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the repository logo has genuine pixel transparency', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final bytes = await rootBundle.load(AssetConstants.cityAdventureLogo);
      expect(bytes.getUint8(25), 6); // PNG RGBA.
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      final image = (await codec.getNextFrame()).image;
      try {
        final rgba = (await image.toByteData())!;
        expect(rgba.getUint8(3), 0);
        expect(
          rgba.getUint8(
            (image.width * (image.height ~/ 2) + image.width ~/ 2) * 4 + 3,
          ),
          greaterThan(250),
        );
      } finally {
        image.dispose();
        codec.dispose();
      }
    });
  });

  testWidgets(
    'compact Arabic signup scrolls, mirrors and opens both legal pages',
    (tester) async {
      const l10n = L10n(Locale('ar'));
      final auth = AuthProvider(repository: _Repository());
      await _showAuth(
        tester,
        auth,
        locale: l10n.locale,
        size: const Size(320, 620),
        initialLogin: false,
        reduceMotion: true,
        textScale: 1.3,
      );
      final title = find.text(l10n.authSignUpTitle);
      expect(Directionality.of(tester.element(title)), TextDirection.rtl);
      expect(find.text(l10n.authFullName), findsNWidgets(2));
      expect(find.byType(TextFormField), findsNWidgets(4));

      final country = find.byType(DropdownButton<String>);
      await _tap(tester, country);
      expect(find.text(l10n.digits('+20')), findsAtLeastNWidgets(1));
      await tester.tap(find.text(l10n.digits('+20')).last);
      await tester.pumpAndSettle();
      expect(tester.getCenter(country).dx, greaterThan(160));
      expect(Icons.arrow_forward_rounded.matchTextDirection, isTrue);

      final checkbox = find.byType(Checkbox);
      await _tap(tester, checkbox);
      expect(auth.agreeTerms, isTrue);
      expect(tester.getSize(checkbox).height, greaterThanOrEqualTo(48));
      final terms = find.widgetWithText(TextButton, l10n.authTermsOfService);
      await _tap(tester, terms);
      expect(find.byType(LegalInfoPage), findsOneWidget);
      expect(find.text(l10n.termsBody), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();

      final privacy = find.widgetWithText(TextButton, '${l10n.privacyPolicy}.');
      await _tap(tester, privacy);
      expect(find.byType(LegalInfoPage), findsOneWidget);
      expect(find.text(l10n.privacyPolicyBody), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();

      final createAccount = find.byType(CustomButton);
      await tester.ensureVisible(createAccount);
      await tester.pumpAndSettle();
      expect(createAccount.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'short landscape with keyboard and wide tablet keep fields usable',
    (tester) async {
      await _showAuth(
        tester,
        AuthProvider(repository: _Repository()),
        size: const Size(780, 370),
        initialLogin: false,
      );
      final confirmation = find.byType(TextFormField).last;
      await tester.ensureVisible(confirmation);
      await tester.enterText(confirmation, 'Strong1!pass');
      tester.view.viewInsets = const FakeViewPadding(bottom: 160);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.ensureVisible(confirmation);
      await tester.pumpAndSettle();
      expect(confirmation.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.resetViewInsets();
      tester.view.physicalSize = const Size(900, 1100);
      await tester.pumpAndSettle();
      final form = find.byType(Form);
      expect(tester.getSize(form).width, lessThanOrEqualTo(460));
      expect(tester.getCenter(form).dx, closeTo(450, 1));
      expect(find.byType(CustomButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sign in validates, submits normalized credentials, and opens recovery',
    (tester) async {
      final repository = _Repository();
      await _showAuth(tester, AuthProvider(repository: repository));
      final signIn = find.byType(CustomButton);
      await _tap(tester, signIn);
      expect(repository.loginInput, isNull);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '1001234567');
      await tester.enterText(fields.at(1), 'Existing1!pass');
      await _tap(tester, signIn);
      expect(repository.loginInput, ('+201001234567', 'Existing1!pass'));

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(TextButton, _english.forgotPassword),
      );
      expect(find.byType(PasswordRecoveryPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'signup consent and password checks precede the original OTP flow',
    (tester) async {
      final repository = _Repository();
      final auth = AuthProvider(repository: repository);
      await _showAuth(tester, auth, initialLogin: false);
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(4));
      await tester.enterText(fields.at(0), 'Test Planner');
      await tester.enterText(fields.at(1), '1001234567');
      await tester.enterText(fields.at(2), 'Strong1!pass');
      await tester.enterText(fields.at(3), 'Mismatched1!');
      final toggle = find.byTooltip(_english.showPassword).last;
      await _tap(tester, toggle);
      expect(
        tester.widget<TextField>(find.byType(TextField).at(2)).obscureText,
        isTrue,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).at(3)).obscureText,
        isFalse,
      );

      final createAccount = find.byType(CustomButton);
      await _tap(tester, createAccount);
      expect(find.text(_english.passwordsDoNotMatch), findsOneWidget);
      expect(repository.smsInput, isNull);
      await tester.enterText(fields.at(3), 'Strong1!pass');
      await _tap(tester, createAccount);
      expect(repository.smsInput, isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await _tap(tester, find.byType(Checkbox));
      await tester.ensureVisible(createAccount);
      await tester.tap(createAccount);
      await tester.pump();
      expect(tester.widget<CustomButton>(createAccount).isLoading, isTrue);
      expect(repository.smsInput, '+201001234567');
      repository.smsResponse.complete(
        const Right(PhoneVerification(verificationId: 'test-sms-session')),
      );
      await tester.pumpAndSettle();

      final otp = find.byType(OtpInput);
      expect(otp, findsOneWidget);
      expect(auth.otpSent, isTrue);
      final code = find.descendant(
        of: otp,
        matching: find.byType(TextFormField),
      );
      await tester.enterText(code, '123456');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(repository.signupInput, (
        'Test Planner',
        '+201001234567',
        'Strong1!pass',
        'test-sms-session',
        '123456',
      ));
      expect(tester.takeException(), isNull);
    },
  );
}

Finder _footerAction(String action) => find.descendant(
  of: find.byType(AuthFooter),
  matching: find.widgetWithText(TextButton, action),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<ThemeProvider> _showAuth(
  WidgetTester tester,
  AuthProvider auth, {
  Locale locale = const Locale('en'),
  Size size = const Size(390, 844),
  bool initialLogin = true,
  bool reduceMotion = false,
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  final theme = ThemeProvider(await SharedPreferences.getInstance());
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = const FakeViewPadding(top: 26, bottom: 14);
  tester.view.viewPadding = const FakeViewPadding(top: 26, bottom: 14);

  addTearDown(tester.view.reset);
  addTearDown(theme.dispose);
  addTearDown(auth.dispose);
  addTearDown(Get.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: auth,
      child: ListenableBuilder(
        listenable: theme,
        builder: (_, _) => GetMaterialApp(
          locale: locale,
          theme: ThemeData(extensions: const [AppPalette.light]),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            extensions: const [AppPalette.dark],
          ),
          themeMode: theme.themeMode,
          localizationsDelegates: const [
            L10n.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) {
            Responsive.init(context);
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: reduceMotion,
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            );
          },
          home: AuthPage(initialLogin: initialLogin),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return theme;
}

class _Repository extends Fake implements AuthRepository {
  (String, String)? loginInput;
  String? smsInput;
  (String, String, String, String, String)? signupInput;
  final smsResponse = Completer<Either<Failure, PhoneVerification>>();

  @override
  Future<Either<Failure, User>> login({
    required String phone,
    required String password,
  }) async {
    loginInput = (phone, password);
    return const Left(AuthFailure('Test credentials', 'wrong-password'));
  }

  @override
  Future<Either<Failure, PhoneVerification>> sendOtp({
    required String phone,
    int? forceResendingToken,
    bool updateCurrentUser = false,
  }) {
    smsInput = phone;
    return smsResponse.future;
  }

  @override
  Future<Either<Failure, User>> register({
    required String name,
    required String password,
    required String phone,
    required String verificationId,
    required String smsCode,
  }) async {
    signupInput = (name, phone, password, verificationId, smsCode);
    return const Left(AuthFailure('Test code', 'invalid-verification-code'));
  }
}
