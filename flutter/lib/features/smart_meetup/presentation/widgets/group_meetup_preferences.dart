import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../providers/meetup_preferences_provider.dart';
import 'meetup_preference_chips.dart';

enum GroupMeetupFilter { budget, optimization, category, rating }

class GroupMeetupPreferencesSheet extends StatefulWidget {
  const GroupMeetupPreferencesSheet({
    super.key,
    required this.initial,
    required this.options,
    this.filter,
  });

  final MeetupPreferences initial;
  final MeetupPreferencesProvider options;
  final GroupMeetupFilter? filter;

  static Future<MeetupPreferences?> edit(
    BuildContext context,
    MeetupPreferences initial,
    MeetupPreferencesProvider options, {
    GroupMeetupFilter? filter,
  }) {
    if (filter == null || filter == GroupMeetupFilter.category) {
      unawaited(options.loadOptions());
    }
    return AppBottomSheet.show<MeetupPreferences>(
      context: context,
      builder: (_) => GroupMeetupPreferencesSheet(
        initial: initial,
        options: options,
        filter: filter,
      ),
    );
  }

  @override
  State<GroupMeetupPreferencesSheet> createState() =>
      _GroupMeetupPreferencesSheetState();
}

class _GroupMeetupPreferencesSheetState
    extends State<GroupMeetupPreferencesSheet> {
  late MeetupPreferences _draft = widget.initial;

  bool _shows(GroupMeetupFilter filter) =>
      widget.filter == null || widget.filter == filter;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.options,
    builder: (context, _) {
      final l10n = context.l10n;
      final options = widget.options.options;
      final modes = options?.optimizations ?? MeetupOptimization.values;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.compact,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              Text(l10n.meetupFiltersTitle, style: context.texts.titleLarge),
              TextButton(
                onPressed: () =>
                    setState(() => _draft = const MeetupPreferences()),
                child: Text(l10n.smartMeetupResetFilters),
              ),
            ],
          ),
          if (_shows(GroupMeetupFilter.category))
            _PreferenceChoices(
              label: l10n.meetupPlaceCategory,
              children: [
                _choice(
                  l10n.smartMeetupAllCategories,
                  _draft.categoryIds.isEmpty,
                  () => _draft.copyWith(categoryIds: const {}),
                ),
                for (final option in widget.options.categories)
                  _choice(
                    option.label(l10n.locale.languageCode),
                    _draft.categoryIds.contains(option.id),
                    () => _draft.copyWith(categoryIds: {option.id}),
                  ),
              ],
            ),
          if (_shows(GroupMeetupFilter.category) && widget.options.loading)
            const LinearProgressIndicator(),
          if (_shows(GroupMeetupFilter.category) &&
              widget.options.failure != null)
            TextButton(
              onPressed: () => widget.options.loadOptions(refresh: true),
              child: Text(l10n.retry),
            ),
          if (_shows(GroupMeetupFilter.budget))
            _PreferenceChoices(
              label: l10n.meetupBudget,
              children: [
                _choice(
                  l10n.smartMeetupAnyBudget,
                  _draft.budgetLevels.isEmpty,
                  () => _draft.copyWith(budgetLevels: const {}),
                ),
                for (final level in MeetupPreferences.selectableBudgets)
                  _choice(
                    '${budgetLabel(l10n, level)} (${budgetSymbol(level)})',
                    _draft.budgetLevels.contains(level),
                    () => _draft.copyWith(budgetLevels: {level}),
                  ),
              ],
            ),
          if (_shows(GroupMeetupFilter.rating))
            _PreferenceChoices(
              label: l10n.meetupPlaceRating,
              children: [
                for (final rating in MeetupPreferences.minimumRatings)
                  _choice(
                    groupMeetupRatingLabel(context, rating),
                    rating == _draft.minimumRating,
                    () => _draft.copyWith(minimumRating: rating),
                  ),
              ],
            ),
          if (_shows(GroupMeetupFilter.optimization))
            _PreferenceChoices(
              label: l10n.smartMeetupOptimization,
              children: [
                for (final mode in modes)
                  _choice(
                    groupMeetupOptimizationLabel(context, mode),
                    _draft.optimization == mode,
                    () => _draft.copyWith(optimization: mode),
                  ),
              ],
            ),
          if (_shows(GroupMeetupFilter.optimization))
            Text(switch (_draft.optimization) {
              MeetupOptimization.balanced => l10n.smartMeetupBalancedHint,
              MeetupOptimization.shortestDistance =>
                l10n.smartMeetupDistanceHint,
              MeetupOptimization.maximumFairness =>
                l10n.smartMeetupFairnessHint,
            }, style: context.texts.bodySmall),
          CustomButton(
            label: l10n.smartMeetupApply,
            onPressed: () => Navigator.pop(context, _draft),
          ),
        ],
      );
    },
  );

  Widget _choice(
    String label,
    bool selected,
    MeetupPreferences Function() apply,
  ) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => setState(() => _draft = apply()),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
  );
}

class _PreferenceChoices extends StatelessWidget {
  const _PreferenceChoices({required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.texts.titleSmall),
      Wrap(spacing: AppSpacing.sm, children: children),
    ],
  );
}

String groupMeetupOptimizationLabel(
  BuildContext context,
  MeetupOptimization mode,
) => switch (mode) {
  MeetupOptimization.maximumFairness => context.l10n.smartMeetupMaximumFairness,
  _ => optimizationLabel(context.l10n, mode),
};

String groupMeetupRatingLabel(BuildContext context, double? rating) {
  final l10n = context.l10n;
  if (rating == null) return l10n.smartMeetupAnyRating;
  final places = rating == rating.truncateToDouble() ? 0 : 1;
  return l10n.meetupRatingThreshold(rating.toStringAsFixed(places));
}
