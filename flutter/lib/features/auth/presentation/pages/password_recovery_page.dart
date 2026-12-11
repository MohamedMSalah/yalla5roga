import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/password_recovery_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/widgets/password_recovery_form.dart';

class PasswordRecoveryPage extends StatelessWidget {
  const PasswordRecoveryPage({super.key});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        PasswordRecoveryProvider(context.read<AuthProvider>().repository),
    child: const PasswordRecoveryForm(),
  );
}
