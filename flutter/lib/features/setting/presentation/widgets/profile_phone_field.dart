import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/input_formatters.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';
import 'package:yalla_5roga/core/utils/validators.dart';

class ProfilePhoneField extends StatelessWidget {
  const ProfilePhoneField({
    super.key,
    required this.controller,
    required this.readOnly,
    required this.onChanged,
    required this.onSubmit,
  });
  final TextEditingController controller;
  final bool readOnly;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final compact =
        MediaQuery.textScalerOf(context).scale(18) > 24 ||
        MediaQuery.sizeOf(context).width < 350;
    final style = context.texts.titleMedium?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: p.textPrimary,
      height: 1.35,
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(
        color: Color.alphaBlend(p.brand.withValues(alpha: .28), p.border),
        width: 1.25,
      ),
    );
    return Semantics(
      label: l.phone,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: TextFormField(
          controller: controller,
          readOnly: readOnly,
          showCursor: !readOnly,
          textDirection: TextDirection.ltr,
          style: style,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: readOnly ? null : (_) => onSubmit(),
          onChanged: onChanged,
          inputFormatters: [
            InputFormatters.digitsOnly,
            InputFormatters.maxLength(PhoneNumberUtils.egyptMaxInputLength),
          ],
          validator: (value) =>
              Validators.phone(value, l) == null ? null : l.profilePhoneInvalid,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          errorBuilder: (context, error) => Text(
            error,
            textDirection: l.locale.languageCode == 'ar'
                ? TextDirection.rtl
                : TextDirection.ltr,
            textAlign: l.locale.languageCode == 'ar'
                ? TextAlign.right
                : TextAlign.left,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(
              vertical: AppSpacing.compact,
              horizontal: AppSpacing.compact,
            ),
            constraints: const BoxConstraints(minHeight: AppSizes.touchTarget),
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: BorderSide(color: p.brand, width: 2),
            ),
            errorBorder: border.copyWith(
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            errorMaxLines: 4,

            prefixIcon: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.phone_outlined,
                    size: 21,
                    color: p.isDark
                        ? Color.lerp(AppColors.brand500, p.brand, .32)
                        : p.brand,
                  ),
                  SizedBox(width: compact ? 4 : 10),
                  Text(PhoneNumberUtils.egyptCountryCode, style: style),
                  SizedBox(width: compact ? 8 : 16),
                  SizedBox(
                    height: 24,
                    child: VerticalDivider(
                      width: 1,
                      thickness: 1.2,
                      color: border.borderSide.color,
                    ),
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
