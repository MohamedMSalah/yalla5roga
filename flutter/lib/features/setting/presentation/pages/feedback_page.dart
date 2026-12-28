import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';

import '../../domain/settings_repository.dart';
import '../providers/support_provider.dart';
import 'profile_info_page.dart';
import 'contact_us_page.dart';

class FeedbackPage extends StatelessWidget {
  const FeedbackPage({super.key});
  @override
  Widget build(BuildContext context) {
    final id = context.watch<AuthProvider>().user?.id;
    if (id == null) return const ContactUsPage();
    return ChangeNotifierProvider(
      key: ValueKey(id),
      create: (context) =>
          SupportProvider(context.read<SettingsRepository>(), id),
      builder: (context, _) {
        final s = context.watch<SupportProvider>();
        final l = context.l10n;
        final topics = {
          'general': l.feedbackGeneral,
          'bug': l.bugReport,
          'feature': l.featureSuggestion,
          'account': l.feedbackAccount,
          'privacy': l.privacyAndSafety,
        };
        return ProfileInfoPage(
          title: l.feedbackTitle,
          children: [
            if (s.reference != null) ...[
              Icon(
                Icons.check_circle_outline,
                color: context.palette.brandStrong,
                size: 48,
              ),
              Text(l.feedbackReceived, style: context.texts.titleMedium),
              Text(l.feedbackReference),
              SelectableText(s.reference!, textDirection: TextDirection.ltr),
            ] else ...[
              DropdownButtonFormField<String>(
                initialValue: s.category,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.supportCategory),
                items: [
                  for (final t in topics.entries)
                    DropdownMenuItem(value: t.key, child: Text(t.value)),
                ],
                onChanged: s.busy ? null : (v) => s.change(topic: v),
              ),
              TextField(
                enabled: !s.busy,
                minLines: 3,
                maxLines: 7,
                maxLength: 2000,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: l.feedbackDetails,
                  errorText:
                      s.description.isNotEmpty &&
                          s.description.trim().length < 10
                      ? l.feedbackLength
                      : null,
                ),
                onChanged: (text) => s.change(text: text),
              ),
              Text(l.feedbackSafety),
              if (s.screenshot != null)
                Image.memory(s.screenshot!, height: 160),
              if (s.imageError) Text(l.feedbackImageError),
              OutlinedButton.icon(
                onPressed: s.busy
                    ? null
                    : s.screenshot == null
                    ? s.attach
                    : () => s.change(remove: true),
                icon: Icon(
                  s.screenshot == null ? Icons.image_outlined : Icons.close,
                ),
                label: Text(
                  s.screenshot == null ? l.feedbackAttach : l.feedbackRemove,
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.feedbackDiagnostics),
                subtitle: Text(l.feedbackDiagnosticFields),
                value: s.diagnostics,
                onChanged: s.busy ? null : (v) => s.change(details: v),
              ),
              if (s.failed)
                Text(
                  l.feedbackFailure,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (s.busy) const LinearProgressIndicator(),
              FilledButton(
                onPressed: s.busy || s.description.trim().length < 10
                    ? null
                    : s.send,
                child: Text(l.feedbackTitle),
              ),
              TextButton(
                onPressed: s.busy
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ContactUsPage(),
                        ),
                      ),
                child: Text(l.settingsSupportEmail),
              ),
            ],
          ],
        );
      },
    );
  }
}
