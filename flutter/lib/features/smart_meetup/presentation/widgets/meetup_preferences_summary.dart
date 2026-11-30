import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';

import '../../domain/entities/meetup_session.dart';
import '../providers/smart_meetup_provider.dart';
import 'applied_preferences_bar.dart';
import 'meetup_preferences_bottom_sheet.dart';

class MeetupPreferencesSummary extends StatelessWidget {
  const MeetupPreferencesSummary({
    super.key,
    required this.session,
    required this.provider,
  });

  final MeetupSession session;
  final SmartMeetupProvider provider;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final preferences = session.preferences;
    final options = provider.preferences;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.tune),
          title: Text(l10n.meetupPreferences),
          trailing: session.canManage ? const Icon(Icons.edit_outlined) : null,
          onTap: session.canManage && !provider.loading
              ? () {
                  options.loadOptions(refresh: true);
                  AppBottomSheet.show<void>(
                    context: context,
                    builder: (_) => MeetupPreferencesBottomSheet(
                      initial: preferences,
                      options: options,
                      onSave: (draft) async {
                        final saved = await provider.updatePreferences(
                          session.id,
                          draft,
                        );
                        if (saved) return null;
                        final failure = provider.failure;
                        return failure == null
                            ? l10n.errorUnexpected
                            : FailureMessageMapper.localize(failure, l10n);
                      },
                    ),
                  );
                }
              : null,
        ),
        ListenableBuilder(
          listenable: options,
          builder: (context, _) => AppliedPreferencesBar(
            preferences: preferences,
            categories: options.categories,
            cities: options.cities,
          ),
        ),
      ],
    );
  }
}

class MeetupSearchButton extends StatelessWidget {
  const MeetupSearchButton({
    super.key,
    required this.session,
    required this.provider,
    required this.onPressed,
  });

  final MeetupSession session;
  final SmartMeetupProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: provider.preferences,
    builder: (context, _) {
      final options = provider.preferences;
      final canSearch = options.canSearch(session.preferences.cityIds);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!canSearch && !options.loading && options.failure == null)
            Text(
              session.canManage
                  ? context.l10n.meetupSelectGovernorate
                  : context.l10n.meetupWaitForGovernorate,
            ),
          if (options.failure != null && options.options == null)
            TextButton(
              onPressed: () => options.loadOptions(refresh: true),
              child: Text(context.l10n.retry),
            ),
          FilledButton.icon(
            onPressed: provider.loading || options.loading || !canSearch
                ? null
                : onPressed,
            icon: const Icon(Icons.place_outlined),
            label: Text(context.l10n.meetupViewResults),
          ),
        ],
      );
    },
  );
}
