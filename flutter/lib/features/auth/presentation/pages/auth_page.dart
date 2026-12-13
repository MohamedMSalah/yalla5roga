import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_footer.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_form.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_page_layout.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, this.initialLogin = true});

  final bool initialLogin;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      auth.resetAuthForm();
      auth.setLogin(widget.initialLogin);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final auth = context.watch<AuthProvider>();
    final isLogin = auth.isLogin;

    return AuthPageLayout(
      isLogin: isLogin,
      title: isLogin ? l10n.authSignInTitle : l10n.authSignUpTitle,
      subtitle: isLogin ? l10n.authLoginSubtitle : l10n.authSignupSubtitle,
      form: const AuthForm(),
      footer: AuthFooter(
        prompt: isLogin ? l10n.authNoAccount : l10n.authAlreadyHaveAccount,
        action: isLogin ? l10n.authSignUp : l10n.authSignIn,
        onPressed: auth.isLoading || auth.isAuthenticated
            ? null
            : () {
                FocusScope.of(context).unfocus();
                auth.setLogin(!isLogin);
              },
      ),
    );
  }
}
