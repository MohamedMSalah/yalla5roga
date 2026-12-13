import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/constants/app_constants.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/input_formatters.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/custom_textfield.dart';
import 'package:yalla_5roga/core/widgets/phone_text_field.dart';

class AuthCredentialsFields extends StatelessWidget {
  const AuthCredentialsFields({
    super.key,
    required this.isLogin,
    required this.name,
    required this.phone,
    required this.password,
    required this.confirmation,
  });

  final bool isLogin;
  final TextEditingController name;
  final TextEditingController phone;
  final TextEditingController password;
  final TextEditingController confirmation;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final gap = SizedBox(height: isLogin ? AppSpacing.md : AppSpacing.xs + 2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isLogin) ...[
          CustomTextField(
            controller: name,
            label: l10n.authFullName,
            hint: l10n.authFullName,
            prefixIcon: Icons.person_outline_rounded,
            compact: true,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              InputFormatters.maxLength(AppConstants.maxNameLength),
            ],
            validator: (value) => Validators.name(value, l10n),
          ),
          gap,
        ],
        PhoneTextField(
          controller: phone,
          hint: l10n.phone,
          textInputAction: TextInputAction.next,
          showCountrySelector: true,
          compact: true,
        ),
        gap,
        _AuthPasswordField(
          key: ValueKey(isLogin),
          controller: password,
          label: l10n.password,
          action: isLogin ? TextInputAction.done : TextInputAction.next,
          validator: (value) => isLogin
              ? Validators.required(value, l10n)
              : Validators.password(value, l10n),
        ),
        if (!isLogin) ...[
          gap,
          _AuthPasswordField(
            key: const ValueKey('confirm'),
            controller: confirmation,
            label: l10n.confirmPassword,
            action: TextInputAction.done,
            validator: (value) =>
                Validators.required(value, l10n) ??
                (value == password.text ? null : l10n.passwordsDoNotMatch),
          ),
        ],
      ],
    );
  }
}

class _AuthPasswordField extends StatefulWidget {
  const _AuthPasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.action,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
  final TextInputAction action;
  final FormFieldValidator<String> validator;

  @override
  State<_AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<_AuthPasswordField> {
  var _obscured = true;

  @override
  Widget build(BuildContext context) => CustomTextField(
    controller: widget.controller,
    label: widget.label,
    hint: widget.label,
    prefixIcon: Icons.lock_outline_rounded,
    compact: true,
    obscureText: _obscured,
    textInputAction: widget.action,
    validator: widget.validator,
    onToggleObscure: () => setState(() => _obscured = !_obscured),
  );
}
