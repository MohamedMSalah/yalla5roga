import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class LanguageChoice extends StatelessWidget {
  const LanguageChoice({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleProvider>();
    final l10n = context.l10n;
    final target = locale.isRtl ? 'English' : 'العربية';
    return Tooltip(
      message: l10n.switchAppLanguage(target),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        onPressed: locale.toggle,
        child: Text(target),
      ),
    );
  }
}
