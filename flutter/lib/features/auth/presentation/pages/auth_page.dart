import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_form.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_header.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_tabs.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/auth_brand_bar.dart';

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

    return AuthScaffold(
      children: [
        const AuthBrandBar(),
        28.gapH,
        AuthHeader(
          title: isLogin ? l10n.letsGetYouOut : l10n.joinTheFun,
          subtitle: isLogin ? l10n.authLoginSubtitle : l10n.authSignupSubtitle,
        ),
        Responsive.spaceLg.gapH,
        const AuthTabs(),
        Responsive.spaceLg.gapH,
        const AuthForm(),
        Responsive.spaceMd.gapH,
        TextButton(
          onPressed: auth.isLoading || auth.isAuthenticated
              ? null
              : () => auth.setLogin(!isLogin),
          child: Text(
            isLogin
                ? '${l10n.newHere} ${l10n.createYourAccount}'
                : '${l10n.alreadyMember} ${l10n.login}',
          ),
        ),
      ],
    );
  }
}
