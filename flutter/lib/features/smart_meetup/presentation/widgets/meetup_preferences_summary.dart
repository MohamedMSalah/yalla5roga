import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';

import '../../domain/entities/meetup_session.dart';
import '../providers/smart_meetup_provider.dart';
import '../../domain/entities/meetup_preferences.dart';
import 'meetup_preference_chips.dart';
import 'meetup_surface.dart';
import 'meetup_filter_chip.dart';
import 'meetup_recommendation_mode_card.dart';
import 'meetup_preferences_bottom_sheet.dart';

export 'meetup_search_button.dart';

class MeetupPreferencesSummary extends StatelessWidget {
  const MeetupPreferencesSummary({
    super.key,
    required this.session,
    required this.provider,
  });

  final MeetupSession session;
  final SmartMeetupProvider provider;

  void _edit(BuildContext context) {
    final l10n = context.l10n;
    final options = provider.preferences;
    options.loadOptions(refresh: true);
    AppBottomSheet.show<void>(
      context: context,
      builder: (_) => MeetupPreferencesBottomSheet(
        initial: session.preferences,
        options: options,
        onSave: (draft) async {
          final saved = await provider.updatePreferences(session.id, draft);
          if (saved) return null;
          final failure = provider.failure;
          return failure == null
              ? l10n.errorUnexpected
              : FailureMessageMapper.localize(failure, l10n);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: provider.preferences,
    builder: (context, _) {
      final l10n = context.l10n;
      final preferences = session.preferences;
      final options = provider.preferences.options;
      final language = l10n.locale.languageCode;
      final canEdit = session.canManage && !provider.loading;
      final VoidCallback? edit = canEdit ? () => _edit(context) : null;
      final regions = options == null
          ? <String>[]
          : [
              for (final option in options.governoratesFor(preferences))
                if (options.isSelected(option, preferences))
                  option.label(language),
              if (options.governorates.isEmpty)
                for (final option in options.cities)
                  if (preferences.cityIds.contains(option.id))
                    option.label(language),
            ];
      final categoryNames = [
        for (final option
            in options?.categories ?? const <MeetupCategoryOption>[])
          if (preferences.categoryIds.contains(option.id))
            option.label(language),
      ];
      final modes = options?.optimizations ?? const <MeetupOptimization>[];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MeetupSurface(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(
                Icons.location_on_outlined,
                color: context.palette.brandStrong,
              ),
              title: Text(
                l10n.meetupSearchGovernorates,
                style: context.texts.titleSmall,
              ),
              subtitle: Text(
                regions.isEmpty
                    ? l10n.meetupAllGovernoratesHint
                    : regions.join(' & '),
              ),
              trailing: edit == null
                  ? null
                  : Icon(context.chevronForward, size: 20),
              onTap: edit,
            ),
          ),
          const SizedBox(height: 12),
          // Discovery returns batches of ten, with a server-owned cumulative cap.
          // Keep that contract rather than introducing an unsupported request field.
          MeetupSurface(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(
                Icons.layers_outlined,
                color: context.palette.brandStrong,
              ),
              title: Text(
                l10n.meetupNumberOfPlaces,
                style: context.texts.titleSmall,
              ),
              subtitle: Text(
                l10n.meetupBatchSizeHint,
                style: context.texts.bodySmall,
              ),
              trailing: Chip(
                label: Text(l10n.n(10)),
                backgroundColor: context.palette.brandSoft,
                side: BorderSide(color: context.palette.brandSoftBorder),
              ),
            ),
          ),
          const SizedBox(height: 12),
          MeetupSurface(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ExpansionTile(
              initiallyExpanded: true,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 12),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Icon(
                Icons.tune_rounded,
                color: context.palette.brandStrong,
              ),
              title: Text(
                l10n.meetupFiltersTitle,
                style: context.texts.titleSmall,
              ),
              subtitle: Text(
                l10n.meetupOptionalFilters,
                style: context.texts.labelSmall,
              ),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      MeetupFilterChip(
                        icon: Icons.category_outlined,
                        label: categoryNames.isEmpty
                            ? (preferences.categoryIds.isEmpty
                                  ? l10n.meetupPlaceCategory
                                  : l10n.meetupSelectedCategories(
                                      preferences.categoryIds.length,
                                    ))
                            : categoryNames.join(', '),
                        selected: preferences.categoryIds.isNotEmpty,
                        onPressed: edit,
                      ),
                      MeetupFilterChip(
                        icon: Icons.payments_outlined,
                        label: preferences.budgetLevels.isEmpty
                            ? l10n.meetupBudget
                            : preferences.budgetLevels
                                  .map((b) => budgetLabel(l10n, b))
                                  .join(', '),
                        selected: preferences.budgetLevels.isNotEmpty,
                        onPressed: edit,
                      ),
                      MeetupFilterChip(
                        icon: Icons.star_outline_rounded,
                        label: preferences.minimumRating == null
                            ? l10n.meetupPlaceRating
                            : ratingLabel(l10n, preferences.minimumRating),
                        selected: preferences.minimumRating != null,
                        onPressed: edit,
                      ),
                      MeetupFilterChip(
                        icon: Icons.auto_awesome_outlined,
                        label: preferences.additionalPriorities.isEmpty
                            ? l10n.meetupAdditionalPriorities
                            : preferences.additionalPriorities
                                  .map((p) => priorityLabel(l10n, p))
                                  .join(', '),
                        selected: preferences.additionalPriorities.isNotEmpty,
                        onPressed: edit,
                      ),
                      if (preferences.plannedMeetupAt case final date?)
                        MeetupFilterChip(
                          icon: Icons.schedule_rounded,
                          label:
                              '${l10n.formatDate(date.toLocal())} · ${l10n.formatTime(date.toLocal())}',
                          selected: true,
                          onPressed: edit,
                        ),
                      if (preferences.requireOpenAtMeetupTime)
                        MeetupFilterChip(
                          icon: Icons.storefront_outlined,
                          label: l10n.meetupOpenAtTime,
                          selected: true,
                          onPressed: edit,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            l10n.meetupRecommendationMode,
            style: context.texts.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 500
                  ? 2
                  : modes.length.clamp(1, 4);
              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final mode in modes)
                    SizedBox(
                      width: width,
                      child: MeetupRecommendationModeCard(
                        mode: mode,
                        selected: session.preferences.optimization == mode,
                        onTap: !canEdit
                            ? null
                            : () => provider.updatePreferences(
                                session.id,
                                session.preferences.copyWith(
                                  optimization: mode,
                                ),
                              ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],
      );
    },
  );
}
