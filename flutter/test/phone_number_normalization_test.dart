import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/phone_text_field.dart';
import 'package:yalla_5roga/features/auth/domain/entities/user.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/pages/auth_page.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/password_recovery_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/password_recovery_form.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_phone_sheet.dart';

const _en = L10n(Locale('en'));
const _ar = L10n(Locale('ar'));

void main() {
  setUp(() {
    Get.testMode = true;
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(Get.reset);

  group('PhoneNumberUtils and Validators (Egypt +20)', () {
    test('01012345678 and 1012345678 produce the exact same E.164 number', () {
      expect(PhoneNumberUtils.tryNormalizeEgyptian('01012345678'), '+201012345678');
      expect(PhoneNumberUtils.tryNormalizeEgyptian('1012345678'), '+201012345678');
      expect(Validators.normalizePhone('01012345678'), '+201012345678');
      expect(Validators.normalizePhone('1012345678'), '+201012345678');
      expect(
        Validators.normalizeGroupPhone('01012345678', callingCode: '+20'),
        '+201012345678',
      );
      expect(
        Validators.normalizeGroupPhone('1012345678', callingCode: '+20'),
        '+201012345678',
      );
    });

    test('accepts all valid Egyptian mobile prefixes with and without leading zero', () {
      for (final prefix in ['10', '11', '12', '15']) {
        final withoutZero = '${prefix}12345678';
        final withZero = '0$withoutZero';
        final expected = '+20$withoutZero';

        expect(PhoneNumberUtils.tryNormalizeEgyptian(withoutZero), expected);
        expect(PhoneNumberUtils.tryNormalizeEgyptian(withZero), expected);
        expect(Validators.isValidEgyptianPhone(withoutZero), isTrue);
        expect(Validators.isValidEgyptianPhone(withZero), isTrue);
        expect(Validators.phone(withoutZero, _en), isNull);
        expect(Validators.phone(withZero, _en), isNull);
        expect(Validators.phone(withZero, _ar), isNull);
        expect(Validators.normalizePhone(withoutZero), expected);
        expect(Validators.normalizePhone(withZero), expected);
      }
    });

    test('normalizes prefixed Egyptian forms and Arabic/Persian digits', () {
      const expected = '+201012345678';
      for (final input in [
        '+201012345678',
        '+2001012345678',
        '00201012345678',
        '002001012345678',
        '201012345678',
        '2001012345678',
        '010 1234 5678',
        '10-1234-5678',
        '٠١٠١٢٣٤٥٦٧٨',
        '١٠١٢٣٤٥٦٧٨',
        '۰۱۰۱۲۳۴۵۶۷۸',
      ]) {
        expect(
          PhoneNumberUtils.tryNormalizeEgyptian(input),
          expected,
          reason: 'Failed for $input',
        );
        expect(
          Validators.normalizePhone(input),
          expected,
          reason: 'Failed normalizePhone for $input',
        );
      }

      expect(PhoneNumberUtils.localEgyptianDigits('+201012345678'), '1012345678');
      expect(PhoneNumberUtils.localEgyptianDigits('01012345678'), '1012345678');
      expect(PhoneNumberUtils.localEgyptianDigits('00201012345678'), '1012345678');
    });

    test('rejects invalid Egyptian phone numbers and lengths', () {
      for (final invalid in [
        '',
        '   ',
        'abc',
        '0101234567', // 10 digits starting with 0
        '10123456789', // 11 digits starting with 1
        '01312345678',
        '1312345678',
        '01412345678',
        '01912345678',
        '00101234567',
        '20101234567',
        '101234567',
        '0223456789',
        '+201312345678',
        '+20101234567',
      ]) {
        expect(
          PhoneNumberUtils.tryNormalizeEgyptian(invalid),
          isNull,
          reason: 'Expected null for $invalid',
        );
        expect(
          Validators.isValidEgyptianPhone(invalid),
          isFalse,
          reason: 'Expected invalid for $invalid',
        );
        expect(
          Validators.phone(invalid, _en),
          isNotNull,
          reason: 'Expected validator error for $invalid',
        );
        // In group phone mode, leading `00` is an international dialing prefix
        // (`001...` -> `+1...`) and is handled by the non-Egypt international rule.
        if (invalid != '00101234567') {
          expect(
            Validators.normalizeGroupPhone(invalid, callingCode: '+20'),
            isNull,
            reason: 'Expected null group phone for $invalid',
          );
        }
      }
    });

    test('does not affect other countries rules', () {
      expect(
        Validators.normalizeGroupPhone('٠٥٠١٢٣٤٥٦٧', callingCode: '+966'),
        '+966501234567',
      );
      expect(
        Validators.normalizeGroupPhone('0501234567', callingCode: '+971'),
        '+971501234567',
      );
      expect(
        Validators.normalizeGroupPhone('06 6982 1234', callingCode: '+39'),
        '+390669821234',
      );
      expect(
        Validators.normalizeGroupPhone('7700900123', callingCode: '+44'),
        '+447700900123',
      );
      expect(
        Validators.normalizeGroupPhone('+1 202 555 0101', callingCode: '+20'),
        '+12025550101',
      );
      expect(PhoneNumberUtils.canonicalize('+447700900123'), '+447700900123');
      expect(PhoneNumberUtils.canonicalize('+966501234567'), '+966501234567');
    });
  });

  group('PhoneTextField behavior', () {
    for (final (locale, sample11, expected11, sample12, sample10) in [
      (const Locale('en'), '01012345678', '01012345678', '010123456789', '1012345678'),
      (const Locale('ar'), '٠١٠١٢٣٤٥٦٧٨', '٠١٠١٢٣٤٥٦٧٨', '٠١٠١٢٣٤٥٦٧٨٩', '١٠١٢٣٤٥٦٧٨'),
    ]) {
      testWidgets(
        'preserves leading zero while typing, caps at 11 digits, validates 10/11 (${locale.languageCode})',
        (tester) async {
          final formKey = GlobalKey<FormState>();
          final controller = TextEditingController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            _testApp(
              locale: locale,
              home: Scaffold(
                body: Form(
                  key: formKey,
                  child: PhoneTextField(controller: controller),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final field = find.byType(TextFormField);

          // Typing leading zero + 10 digits retains the leading zero.
          await tester.enterText(field, sample11);
          await tester.pump();
          expect(controller.text, expected11);
          expect(formKey.currentState!.validate(), isTrue);

          // Typing 12 digits caps at 11 digits.
          await tester.enterText(field, sample12);
          await tester.pump();
          expect(controller.text, expected11);
          expect(formKey.currentState!.validate(), isTrue);

          // Typing 10 digits starting with 10/11/12/15 is valid.
          await tester.enterText(field, sample10);
          await tester.pump();
          expect(controller.text, sample10);
          expect(formKey.currentState!.validate(), isTrue);

          // Invalid inputs fail validation.
          for (final bad in ['0101234567', '10123456789', '01312345678', '1312345678']) {
            await tester.enterText(field, bad);
            await tester.pump();
            expect(
              formKey.currentState!.validate(),
              isFalse,
              reason: 'Expected form validation failure for $bad',
            );
          }
        },
      );
    }
  });

  group('Auth, recovery, and profile phone flows', () {
    test('providers defensively canonicalize Egyptian numbers', () async {
      final repo = _FakeAuthRepository();
      final auth = AuthProvider(repository: repo);
      final recovery = PasswordRecoveryProvider(repo);
      addTearDown(auth.dispose);
      addTearDown(recovery.dispose);

      await auth.login(phone: '01012345678', password: 'Password1!');
      expect(repo.lastLoginPhone, '+201012345678');
      await auth.login(phone: '1012345678', password: 'Password1!');
      expect(repo.lastLoginPhone, '+201012345678');

      await auth.changePhoneNumber(phone: '01012345678', phoneProof: 'proof');
      expect(repo.lastUpdatedPhone, '+201012345678');
      await auth.changePhoneNumber(phone: '1012345678', phoneProof: 'proof');
      expect(repo.lastUpdatedPhone, '+201012345678');

      await recovery.send('01012345678');
      expect(repo.lastRecoveryPhone, '+201012345678');
      expect(recovery.phone, '+201012345678');
      await recovery.send('1012345678');
      expect(repo.lastRecoveryPhone, '+201012345678');
      expect(recovery.phone, '+201012345678');
    });

    testWidgets(
      'AuthForm login accepts 01012345678 without stripping zero and sends +201012345678',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final theme = ThemeProvider(await SharedPreferences.getInstance());
        final repo = _FakeAuthRepository();
        final auth = AuthProvider(repository: repo);
        addTearDown(theme.dispose);
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: auth,
            child: ListenableBuilder(
              listenable: theme,
              builder: (_, _) => GetMaterialApp(
                locale: const Locale('en'),
                theme: ThemeData(extensions: const [AppPalette.light]),
                localizationsDelegates: const [
                  L10n.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: L10n.supportedLocales,
                builder: (context, child) {
                  Responsive.init(context);
                  return child!;
                },
                home: const AuthPage(initialLogin: true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), '01012345678');
        await tester.pump();
        final textField = tester.widget<TextField>(find.byType(TextField).at(0));
        expect(textField.controller?.text, '01012345678');

        await tester.enterText(fields.at(1), 'Existing1!pass');
        final submit = find.byType(CustomButton);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(repo.lastLoginPhone, '+201012345678');

        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        repo.lastLoginPhone = null;
        await tester.enterText(fields.at(0), '1012345678');
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(repo.lastLoginPhone, '+201012345678');
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'PasswordRecoveryForm sends +201012345678 when user enters 01012345678',
      (tester) async {
        final repo = _FakeAuthRepository();
        final auth = AuthProvider(repository: repo);
        final recovery = PasswordRecoveryProvider(repo);
        addTearDown(auth.dispose);
        addTearDown(recovery.dispose);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: auth),
              ChangeNotifierProvider.value(value: recovery),
            ],
            child: _testApp(home: const PasswordRecoveryForm()),
          ),
        );
        await tester.pumpAndSettle();

        final phoneField = find.byType(TextFormField);
        await tester.enterText(phoneField, '01012345678');
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          '01012345678',
        );

        await tester.tap(find.byType(WhatsAppButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(repo.lastRecoveryPhone, '+201012345678');
        expect(repo.lastWhatsAppPhone, '+201012345678');
      },
    );

    testWidgets(
      'ProfilePhoneSheet preserves leading zero and sends +201012345678 to WhatsApp verification',
      (tester) async {
        final repo = _FakeAuthRepository();
        final auth = AuthProvider(repository: repo);
        addTearDown(auth.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: auth,
            child: _testApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => ProfilePhoneSheet.open(
                      context,
                      phone: '+201001234567',
                      canEdit: true,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        final phoneField = find.byType(TextFormField);
        await tester.enterText(phoneField, '01012345678');
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          '01012345678',
        );

        await tester.tap(find.byType(WhatsAppButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(repo.lastWhatsAppPhone, '+201012345678');
      },
    );
  });
}

Widget _testApp({
  required Widget home,
  Locale locale = const Locale('en'),
}) => GetMaterialApp(
  locale: locale,
  theme: ThemeData(extensions: const [AppPalette.light]),
  localizationsDelegates: const [
    L10n.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: L10n.supportedLocales,
  builder: (context, child) {
    Responsive.init(context);
    return child!;
  },
  home: home,
);

class _FakeAuthRepository extends Fake implements AuthRepository {
  String? lastLoginPhone;
  String? lastUpdatedPhone;
  String? lastRecoveryPhone;
  String? lastWhatsAppPhone;

  @override
  bool get hasPasswordProvider => false;

  @override
  Future<Either<Failure, User>> login({
    required String phone,
    required String password,
  }) async {
    lastLoginPhone = phone;
    return const Left(AuthFailure('Test failure', 'wrong-password'));
  }

  @override
  Future<Either<Failure, User>> updatePhoneNumber({
    required String phoneProof,
    required String phone,
  }) async {
    lastUpdatedPhone = phone;
    return const Left(ServerFailure('Test failure'));
  }

  @override
  Future<Either<Failure, String>> startPasswordRecovery(String phone) async {
    lastRecoveryPhone = phone;
    return const Right('req-token-1');
  }

  @override
  Future<Map<String, dynamic>> whatsapp(
    String action,
    Map<String, dynamic> body,
  ) async {
    if (action.isEmpty) {
      lastWhatsAppPhone = body['phone'] as String?;
    }
    return {};
  }
}
