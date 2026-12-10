import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../providers/meetup_preferences_provider.dart';
import 'meetup_preference_chips.dart';

class GroupMeetupPreferencesCard extends StatelessWidget {
  const GroupMeetupPreferencesCard({
    super.key,
    required this.preferences,
    required this.options,
    required this.onTap,
  });

  final MeetupPreferences preferences;
  final MeetupFilterOptions? options;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final categories = options?.categories
        .where((item) => preferences.categoryIds.contains(item.id))
        .map((item) => item.label(l10n.locale.languageCode))
        .join(', ');
    final summary = [
      if (preferences.categoryIds.isEmpty)
        l10n.smartMeetupAllPlaces
      else if (categories != null && categories.isNotEmpty)
        categories,
      preferences.budgetLevels.isEmpty
          ? l10n.smartMeetupAnyBudget
          : preferences.budgetLevels.map(budgetSymbol).join(', '),
      preferences.minimumRating == null
          ? l10n.smartMeetupAnyRating
          : ratingLabel(l10n, preferences.minimumRating),
      _optimizationLabel(context, preferences.optimization),
    ].join(' · ');
    return Material(
      color: context.palette.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: context.palette.border),
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: ListTile(
        minVerticalPadding: AppSpacing.sm,
        leading: Icon(Icons.tune_rounded, color: context.palette.brandStrong),
        title: Text(l10n.meetupPreferences, style: context.texts.titleMedium),
        subtitle: Text(summary, style: context.texts.bodySmall),
        trailing: Icon(context.chevronForward),
        onTap: onTap,
      ),
    );
  }
}

class GroupMeetupPreferencesSheet extends StatefulWidget {
  const GroupMeetupPreferencesSheet({
    super.key,
    required this.initial,
    required this.options,
  });

  final MeetupPreferences initial;
  final MeetupPreferencesProvider options;

  static Future<MeetupPreferences?> edit(
    BuildContext context,
    MeetupPreferences initial,
    MeetupPreferencesProvider options,
  ) {
    unawaited(options.loadOptions());
    return AppBottomSheet.show<MeetupPreferences>(
      context: context,
      builder: (_) =>
          GroupMeetupPreferencesSheet(initial: initial, options: options),
    );
  }

  @override
  State<GroupMeetupPreferencesSheet> createState() =>
      _GroupMeetupPreferencesSheetState();
}

class _GroupMeetupPreferencesSheetState
    extends State<GroupMeetupPreferencesSheet> {
  late MeetupPreferences _draft = widget.initial;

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
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.meetupPreferences,
                  style: context.texts.titleLarge,
                ),
              ),
              TextButton(
                onPressed: () =>
                    setState(() => _draft = const MeetupPreferences()),
                child: Text(l10n.meetupResetPreferences),
              ),
            ],
          ),
          _PreferenceChoices(
            label: l10n.meetupPlaceCategory,
            children: [
              _choice(
                l10n.smartMeetupAllPlaces,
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
          if (widget.options.failure != null)
            TextButton(
              onPressed: () => widget.options.loadOptions(refresh: true),
              child: Text(l10n.retry),
            ),
          _PreferenceChoices(
            label: l10n.meetupBudget,
            children: [
              _choice(
                l10n.meetupAny,
                _draft.budgetLevels.isEmpty,
                () => _draft.copyWith(budgetLevels: const {}),
              ),
              for (final level in MeetupPreferences.selectableBudgets)
                _choice(
                  budgetSymbol(level),
                  _draft.budgetLevels.contains(level),
                  () => _draft.copyWith(budgetLevels: {level}),
                ),
            ],
          ),
          _PreferenceChoices(
            label: l10n.smartMeetupMinimumRating,
            children: [
              for (final rating in MeetupPreferences.minimumRatings)
                MinimumRatingChip(
                  rating: rating,
                  selected: rating == _draft.minimumRating,
                  onSelected: () => setState(
                    () => _draft = _draft.copyWith(minimumRating: rating),
                  ),
                ),
            ],
          ),
          _PreferenceChoices(
            label: l10n.smartMeetupOptimization,
            children: [
              for (final mode in modes)
                _choice(
                  _optimizationLabel(context, mode),
                  _draft.optimization == mode,
                  () => _draft.copyWith(optimization: mode),
                ),
            ],
          ),
          Text(switch (_draft.optimization) {
            MeetupOptimization.balanced => l10n.smartMeetupBalancedHint,
            MeetupOptimization.shortestDistance => l10n.smartMeetupDistanceHint,
            MeetupOptimization.maximumFairness => l10n.smartMeetupFairnessHint,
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

String _optimizationLabel(BuildContext context, MeetupOptimization mode) =>
    switch (mode) {
      MeetupOptimization.maximumFairness =>
        context.l10n.smartMeetupTravelFairness,
      _ => optimizationLabel(context.l10n, mode),
    };
