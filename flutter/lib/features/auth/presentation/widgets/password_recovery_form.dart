import 'package:yalla_5roga/features/auth/presentation/widgets/whatsapp_verification.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/app_step_progress.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/custom_textfield.dart';
import 'package:yalla_5roga/core/widgets/phone_text_field.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/password_recovery_provider.dart';

class PasswordRecoveryForm extends StatefulWidget {
  const PasswordRecoveryForm({super.key});
  @override
  State<PasswordRecoveryForm> createState() => _PasswordRecoveryFormState();
}

class _PasswordRecoveryFormState extends State<PasswordRecoveryForm> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _visible = [false, false];

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _error(PasswordRecoveryProvider recovery, {bool starting = false}) {
    final failure = recovery.failure;
    if (failure == null) return;
    final l10n = context.l10n;
    final message = failure.statusCode == 429
        ? l10n.recoveryRateLimited
        : starting && failure.statusCode == 400
        ? l10n.recoveryUnavailable
        : failure.statusCode == 401
        ? l10n.recoveryExpired
        : FailureMessageMapper.localize(failure, l10n);
    AppSnackBar.showError(message);
  }

  bool _submitting = false;
  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await _continueRecovery();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _continueRecovery() async {
    final recovery = context.read<PasswordRecoveryProvider>();
    if (recovery.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (recovery.verified) {
      final ok = await recovery.reset(_password.text, _confirm.text);
      if (!mounted) return;
      if (ok) {
        context.read<AuthProvider>().resetAuthForm();
        final message = context.l10n.recoverySuccess;
        Navigator.of(context).pop();
        AppSnackBar.show(message);
      } else {
        _error(recovery);
      }
    } else {
      final phone = Validators.normalizePhone(_phone.text);
      final cached = await pendingRecoveryToken(
        phone,
        context.read<AuthProvider>().user?.id,
      );
      if (!mounted) return;
      if (cached != null) recovery.restoreRequest(cached);
      final ok = cached != null || await recovery.send(phone);
      if (!mounted) return;
      if (!ok) {
        _error(recovery, starting: true);
        return;
      }
      final proof = await verifyWhatsApp(
        context,
        phone,
        'recovery',
        changePhone: () {
          _phone.clear();
          recovery.restart();
        },
        recoveryToken: recovery.pendingRequest,
        restoreRecovery: recovery.restoreRequest,
      );
      if (proof == null || !mounted) return;
      final verified = await recovery.verify(proof);
      if (mounted && !verified) _error(recovery);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recovery = context.watch<PasswordRecoveryProvider>();
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.surface,
      appBar: AppPageBar(title: l10n.recoverPassword),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Form(
              key: _form,
              child: ListView(
                padding: Responsive.pagePadding(),
                children: [
                  AppStepProgress(
                    step: recovery.verified ? 1 : 0,
                    total: 2,
                    label: recovery.verified ? '2 / 2' : '1 / 2',
                  ),
                  Responsive.spaceLg.gapH,
                  Text(
                    recovery.verified
                        ? l10n.recoveryPasswordHelp
                        : l10n.recoveryPhoneHelp,
                    style: context.texts.bodyLarge,
                  ),
                  Responsive.spaceLg.gapH,
                  if (recovery.verified) ...[
                    CustomTextField(
                      controller: _password,
                      label: l10n.newPassword,
                      prefixIcon: Icons.lock_outline,
                      obscureText: !_visible[0],
                      onToggleObscure: () =>
                          setState(() => _visible[0] = !_visible[0]),
                      textInputAction: TextInputAction.next,
                      validator: (value) =>
                          Validators.password(value, l10n) ??
                          (utf8.encode(value ?? '').length > 72
                              ? l10n.recoveryPasswordLimit
                              : null),
                    ),
                    Responsive.spaceMd.gapH,
                    CustomTextField(
                      controller: _confirm,
                      label: l10n.confirmNewPassword,
                      prefixIcon: Icons.lock_outline,
                      obscureText: !_visible[1],
                      onToggleObscure: () =>
                          setState(() => _visible[1] = !_visible[1]),
                      textInputAction: TextInputAction.done,
                      validator: (value) =>
                          Validators.required(value, l10n) ??
                          (value == _password.text
                              ? null
                              : l10n.passwordsDoNotMatch),
                    ),
                  ] else
                    PhoneTextField(controller: _phone),
                  Responsive.spaceLg.gapH,
                  if (!recovery.verified)
                    WhatsAppButton(
                      onPressed: _submitting || recovery.busy ? null : _submit,
                    )
                  else
                    CustomButton(
                      label: l10n.resetPassword,
                      isLoading: recovery.busy,
                      onPressed: recovery.busy ? null : _submit,
                    ),
                  if (recovery.verified)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: recovery.busy
                          ? null
                          : () {
                              _password.clear();
                              _confirm.clear();
                              recovery.restart();
                            },
                      child: Text(l10n.recoveryStartAgain),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
