import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class OutingDateBadge extends StatelessWidget {
  const OutingDateBadge({super.key, required this.date});
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final d = date;
    final lang = l.locale.languageCode;
    final label = context.texts.labelMedium?.copyWith(
      fontSize: 12.5,
      color: Colors.white.withValues(alpha: 0.90),
      fontWeight: FontWeight.w700,
      height: 1.2,
      letterSpacing: 0.4,
    );
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    return Semantics(
      label: d == null
          ? l.outingCardNoDate
          : DateFormat.yMMMMEEEEd(lang).format(d),
      excludeSemantics: true,
      child: Container(
        width: 68 * scale.clamp(1.0, 2.6),
        constraints: const BoxConstraints(minHeight: 88),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: AppPalette.dateBadgeGradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          boxShadow: AppShadows.glow(AppColors.vividMagenta, alpha: 0.26),
        ),
        child: d == null
            ? Text(
                l.outingCardNoDate,
                textAlign: TextAlign.center,
                style: label,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    DateFormat.E(lang).format(d).toUpperCase(),
                    style: label,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    l.n(d.day),
                    style: context.texts.headlineSmall?.copyWith(
                      fontSize: 28,
                      height: 1.18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    DateFormat.MMM(lang).format(d).toUpperCase(),
                    style: label,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
      ),
    );
  }
}
