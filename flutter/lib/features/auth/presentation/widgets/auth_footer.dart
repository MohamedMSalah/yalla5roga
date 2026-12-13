import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class AuthFooter extends StatelessWidget {
  const AuthFooter({
    super.key,
    required this.prompt,
    required this.action,
    required this.onPressed,
  });

  final String prompt;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textStyle = context.texts.bodyMedium?.copyWith(
      color: palette.textSecondary,
      fontSize: AppTypography.body,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, textAlign: TextAlign.center, style: textStyle),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: palette.brandStrong,
            minimumSize: const Size(AppSizes.touchTarget, AppSizes.touchTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            textStyle: textStyle?.copyWith(fontWeight: FontWeight.w700),
          ),
          child: Text(action),
        ),
      ],
    );
  }
}
