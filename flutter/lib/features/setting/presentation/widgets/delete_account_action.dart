import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

import 'sign_out_to_login.dart';

Future<void> confirmDeleteAccount(BuildContext context) async {
  final auth = context.read<AuthProvider>();
  final user = auth.user;
  if (auth.isLoading || user == null) return;
  final l10n = context.l10n;
  final confirmed = await AppAlert.confirm(
    title: l10n.deleteAccountTitle,
    message: l10n.deleteAccountBody,
    confirmText: l10n.deleteAccount,
    cancelText: l10n.cancel,
    destructive: true,
  );
  if (!confirmed || !context.mounted || auth.user?.id != user.id) return;

  final credential = user.hasPassword
      ? await showDialog<String>(
          context: context,
          builder: (_) => const _DeletionCredentialDialog(),
        )
      : await verifyWhatsApp(context, user.phone, 'delete');
  if (credential == null || !context.mounted || auth.user?.id != user.id) {
    return;
  }
  final accepted = await auth.deleteAccount(
    currentPassword: user.hasPassword ? credential : null,
    phoneProof: user.hasPassword ? null : credential,
  );
  if (accepted && context.mounted) {
    await signOutToLogin(context, alreadySignedOut: true);
    AppSnackBar.show(l10n.accountDeletionAccepted);
  }
}

class _DeletionCredentialDialog extends StatefulWidget {
  const _DeletionCredentialDialog();
  @override
  State<_DeletionCredentialDialog> createState() =>
      _DeletionCredentialDialogState();
}

class _DeletionCredentialDialogState extends State<_DeletionCredentialDialog> {
  final _credential = TextEditingController();
  bool _valid = false;

  @override
  void dispose() {
    _credential.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void submit() {
      if (_valid) Navigator.of(context).pop(_credential.text);
    }

    return AlertDialog(
      title: Text(l10n.deleteAccountTitle),
      content: TextField(
        controller: _credential,
        autofocus: true,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.visiblePassword,
        autofillHints: const [AutofillHints.password],
        inputFormatters: [LengthLimitingTextInputFormatter(128)],
        decoration: InputDecoration(labelText: l10n.currentPassword),
        onChanged: (value) => setState(() {
          _valid = value.length >= 6;
        }),
        onSubmitted: (_) => submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: _valid ? submit : null,
          child: Text(l10n.deleteAccount),
        ),
      ],
    );
  }
}
