import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class OutingDateBadge extends StatelessWidget {
  const OutingDateBadge({super.key, required this.date});
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final d = date;
    final lang = l.locale.languageCode;
    final label = context.texts.labelMedium?.copyWith(
      fontSize: 13,
      color: p.brandStrong,
      height: 1.25,
      letterSpacing: 0,
    );
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    return Semantics(
      label: d == null
          ? l.outingCardNoDate
          : DateFormat.yMMMMEEEEd(lang).format(d),
      excludeSemantics: true,
      child: Container(
        width: 68 * scale.clamp(1.0, 2.6),
        constraints: const BoxConstraints(minHeight: 90),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            p.brand.withValues(alpha: .08),
            p.isDark
                ? Color.lerp(p.surface, p.brandSoftBorder, .34)!
                : p.surface,
          ),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: p.brand.withValues(alpha: .09)),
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
                      height: 1.22,
                      fontWeight: FontWeight.w700,
                      color: p.isDark ? p.textPrimary : p.brandStrong,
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
