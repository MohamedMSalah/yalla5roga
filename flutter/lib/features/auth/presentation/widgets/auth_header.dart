import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => Center(
    child: Image.asset(
      AssetConstants.cityAdventureLogo,
      width: width,
      height: width,
      fit: BoxFit.contain,
      matchTextDirection: false,
      semanticLabel: context.l10n.appName,
    ),
  );
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final texts = context.texts;
    final headingSize = (28 * Responsive.fontScale).clamp(26.0, 30.0);
    return Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: texts.headlineSmall?.copyWith(
              color: palette.textPrimary,
              fontSize: headingSize,
              fontWeight: FontWeight.w800,
              height: 1.16,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs + 2),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: texts.bodyMedium?.copyWith(
              color: palette.textSecondary,
              fontSize: AppTypography.body + .5,
              height: 1.38,
            ),
          ),
        ),
      ],
    );
  }
}
