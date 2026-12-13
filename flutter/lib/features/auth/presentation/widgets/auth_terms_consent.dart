import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/legal_info_page.dart';

class AuthTermsConsent extends StatelessWidget {
  const AuthTermsConsent({
    super.key,
    required this.checked,
    required this.onChanged,
  });

  final bool checked;
  final ValueChanged<bool?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = context.texts.bodySmall?.copyWith(
      color: context.palette.textSecondary,
      fontSize: AppTypography.caption,
      letterSpacing: 0,
      height: 1.32,
    );
    final linkStyle = TextButton.styleFrom(
      foregroundColor: context.palette.brandStrong,
      minimumSize: const Size(0, AppSizes.touchTarget),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      textStyle: style?.copyWith(
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
      ),
    );
    return Row(
      children: [
        Checkbox(
          value: checked,
          onChanged: onChanged,
          semanticLabel: l10n.agreeTerms,
          side: BorderSide(color: context.palette.brandStrong, width: 1.4),
          visualDensity: VisualDensity.standard,
          materialTapTargetSize: MaterialTapTargetSize.padded,
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.authConsentPrefix, style: style),
              TextButton(
                style: linkStyle,
                onPressed: onChanged == null
                    ? null
                    : () => Get.to(() => const LegalInfoPage.terms()),
                child: Text(l10n.authTermsOfService),
              ),
              Text(l10n.authConsentAnd, style: style),
              TextButton(
                style: linkStyle,
                onPressed: onChanged == null
                    ? null
                    : () => Get.to(() => const LegalInfoPage.privacy()),
                child: Text('${l10n.privacyPolicy}.'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
