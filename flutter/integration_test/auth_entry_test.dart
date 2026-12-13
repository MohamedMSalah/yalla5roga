import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/auth/domain/repositories/auth_repository.dart';
import 'package:yalla_5roga/features/auth/presentation/pages/auth_page.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_form.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_footer.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('auth entry switches language, direction, theme and mode', (
    tester,
  ) async {
    final auth = AuthProvider(repository: _UnusedAuthRepository());
    addTearDown(auth.dispose);

    Future<void> show(Locale locale, Brightness brightness) async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            locale: locale,
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(brightness: brightness),
            home: const AuthPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final form = find.byType(AuthForm);
    await show(const Locale('en'), Brightness.light);
    expect(Directionality.of(tester.element(form)), TextDirection.ltr);
    expect(Theme.of(tester.element(form)).brightness, Brightness.light);
    expect(auth.isLogin, isTrue);

    await show(const Locale('ar'), Brightness.dark);
    expect(Directionality.of(tester.element(form)), TextDirection.rtl);
    expect(Theme.of(tester.element(form)).brightness, Brightness.dark);
    const arabic = L10n(Locale('ar'));
    await tester.tap(
      find.descendant(
        of: find.byType(AuthFooter),
        matching: find.text(arabic.authSignUp),
      ),
    );
    await tester.pumpAndSettle();
    expect(auth.isLogin, isFalse);
    expect(find.text(arabic.authSignUpTitle), findsOneWidget);
    expect(find.byType(AuthForm), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _UnusedAuthRepository extends Fake implements AuthRepository {}
