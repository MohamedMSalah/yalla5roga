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

  String? verificationId;
  if (!user.hasPassword) {
    final result = await auth.repository.sendOtp(phone: user.phone);
    if (!context.mounted || auth.user?.id != user.id) return;
    verificationId = result.fold((failure) {
      AppSnackBar.showError(l10n.phoneAuthError(failure.code));
      return null;
    }, (verification) => verification.verificationId);
    if (verificationId == null || verificationId.isEmpty) return;
  }

  final credential = await showDialog<String>(
    context: context,
    builder: (_) => _DeletionCredentialDialog(password: user.hasPassword),
  );
  if (credential == null || !context.mounted || auth.user?.id != user.id) {
    return;
  }
  final accepted = await auth.deleteAccount(
    currentPassword: user.hasPassword ? credential : null,
    verificationId: verificationId,
    smsCode: user.hasPassword ? null : credential,
  );
  if (accepted && context.mounted) {
    await signOutToLogin(context, alreadySignedOut: true);
    AppSnackBar.show(l10n.accountDeletionAccepted);
  }
}

class _DeletionCredentialDialog extends StatefulWidget {
  const _DeletionCredentialDialog({required this.password});

  final bool password;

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
        obscureText: widget.password,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: widget.password
            ? TextInputType.visiblePassword
            : TextInputType.number,
        autofillHints: widget.password
            ? const [AutofillHints.password]
            : const [AutofillHints.oneTimeCode],
        inputFormatters: [
          if (!widget.password) FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(widget.password ? 128 : 6),
        ],
        decoration: InputDecoration(
          labelText: widget.password
              ? l10n.currentPassword
              : l10n.deletionSmsCode,
        ),
        onChanged: (value) => setState(() {
          _valid = widget.password ? value.length >= 6 : value.length == 6;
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
