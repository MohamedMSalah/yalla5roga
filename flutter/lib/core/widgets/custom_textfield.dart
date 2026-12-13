import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class CustomTextField extends StatelessWidget {
  const CustomTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
    this.prefixIcon,
    this.prefix,
    this.suffix,
    this.onToggleObscure,
    this.inputFormatters,
    this.onChanged,
    this.textInputAction,
    this.textDirection,
    this.mirrorDecoration = false,
    this.compact = false,
    this.autovalidateMode,
    this.maxLines = 1,
    this.minLines,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final IconData? prefixIcon;
  final Widget? prefix;
  final Widget? suffix;
  final VoidCallback? onToggleObscure;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final TextDirection? textDirection;
  final bool mirrorDecoration;
  final bool compact;
  final AutovalidateMode? autovalidateMode;
  final int? maxLines;
  final int? minLines;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = compact ? AppRadii.control : Responsive.radiusMd;
    final fontSize = compact ? AppTypography.body : Responsive.fontBody;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: compact ? AppTypography.caption + 1 : Responsive.fontSm,
            height: compact ? 1.2 : null,
            fontWeight: compact ? FontWeight.w700 : FontWeight.w800,
            color: compact ? palette.textPrimary : palette.textSecondary,
          ),
        ),
        if (compact)
          const SizedBox(height: AppSpacing.xs)
        else
          Responsive.spaceSm.gapH,
        _maybeDirectional(
          mirrorDecoration ? null : textDirection,
          Semantics(
            label: label,
            child: TextFormField(
              controller: controller,
              onChanged: onChanged,
              obscureText: obscureText,
              keyboardType: keyboardType,
              validator: validator,
              inputFormatters: inputFormatters,
              textInputAction: textInputAction,
              textDirection: textDirection,
              autovalidateMode: autovalidateMode,
              maxLines: obscureText ? 1 : maxLines,
              minLines: obscureText ? 1 : minLines,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(
                  color: palette.hint,
                  fontWeight: compact ? FontWeight.w400 : FontWeight.w500,
                  fontSize: fontSize,
                ),
                filled: true,
                fillColor: palette.inputFill,
                alignLabelWithHint: (maxLines ?? 1) > 1,
                prefixIcon:
                    prefix ??
                    (prefixIcon == null
                        ? null
                        : Icon(
                            prefixIcon,
                            size: 18.w,
                            color: compact
                                ? palette.textSecondary
                                : palette.textMuted,
                          )),
                suffixIcon: onToggleObscure == null
                    ? suffix
                    : IconButton(
                        onPressed: onToggleObscure,
                        tooltip: obscureText
                            ? context.l10n.showPassword
                            : context.l10n.hidePassword,
                        icon: Icon(
                          obscureText
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18.w,
                          color: compact
                              ? palette.textSecondary
                              : palette.textMuted,
                        ),
                      ),
                isDense: compact ? true : null,
                constraints: compact
                    ? const BoxConstraints(minHeight: AppSizes.button)
                    : null,
                contentPadding: compact
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 15)
                    : Responsive.padding(horizontal: 16, vertical: 14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius),
                  borderSide: BorderSide(color: palette.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius),
                  borderSide: BorderSide(color: palette.brand, width: 1.4.w),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius),
                  borderSide: BorderSide(color: palette.danger),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius),
                  borderSide: BorderSide(color: palette.danger),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _maybeDirectional(TextDirection? direction, Widget child) {
    if (direction == null) return child;
    return Directionality(textDirection: direction, child: child);
  }
}
