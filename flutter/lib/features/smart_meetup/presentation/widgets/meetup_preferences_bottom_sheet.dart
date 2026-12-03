import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../providers/meetup_preferences_provider.dart';
import 'meetup_preference_chips.dart';

typedef MeetupFilterDraft = ({
  MeetupPreferences preferences,
  Set<String> areaIds,
});

class MeetupPreferencesBottomSheet extends StatefulWidget {
  const MeetupPreferencesBottomSheet({
    super.key,
    required this.initial,
    required this.options,
    this.initialAreaIds,
    this.canEditPreferences = true,
    this.onSave,
  });

  final MeetupPreferences initial;
  final MeetupPreferencesProvider options;
  final Set<String>? initialAreaIds;
  final bool canEditPreferences;
  final Future<String?> Function(MeetupPreferences)? onSave;

  @override
  State<MeetupPreferencesBottomSheet> createState() =>
      _MeetupPreferencesBottomSheetState();
}

class _MeetupPreferencesBottomSheetState
    extends State<MeetupPreferencesBottomSheet> {
  late MeetupPreferences _draft = widget.initial;
  late Set<String> _areas = widget.initialAreaIds ?? const {};
  String _areaQuery = '';
  bool _saving = false;
  String? _error;

  void _edit(MeetupPreferences preferences) => setState(() {
    _draft = preferences;
    if (widget.options.options case final options?) {
      _areas = _areas.intersection(
        options.areasFor(preferences).map((option) => option.id).toSet(),
      );
    }
    _error = null;
  });

  void _resetDraft() => setState(() {
    if (widget.canEditPreferences) {
      _draft = MeetupPreferences(
        countryId: _draft.countryId,
        governorateIds: _draft.governorateIds,
        cityIds: _draft.cityIds,
      );
    }
    _areas = const {};
    _error = null;
  });

  Set<T> _toggle<T>(Set<T> values, T value, bool selected) {
    final next = {...values};
    if (selected) {
      next.add(value);
    } else {
      next.remove(value);
    }
    return next;
  }

  Future<void> _apply() async {
    if (!widget.options.supports(_draft)) return;
    final save = widget.onSave;
    if (save == null) {
      Navigator.of(context).pop((preferences: _draft, areaIds: _areas));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await save(_draft);
    if (!mounted) return;
    if (error == null && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.options,
    builder: (context, _) => _buildForm(context),
  );

  Widget _buildForm(BuildContext context) {
    final l10n = context.l10n;
    final options = widget.options;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.meetupPreferences,
                style: context.texts.titleLarge,
              ),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        if (options.loading && options.options == null)
          const LinearProgressIndicator(),
        if (options.failure != null)
          TextButton.icon(
            onPressed: _saving
                ? null
                : () => options.loadOptions(refresh: true),
            icon: const Icon(Icons.refresh),
            label: Text(l10n.retry),
          ),
        if (options.options case final available?) ...[
          if (widget.canEditPreferences) ..._geography(l10n, available),
          if (widget.initialAreaIds != null && available.areas.isNotEmpty)
            _areaFilters(l10n, available),
          if (widget.canEditPreferences)
            _section(l10n.meetupSearchStrategy, [
              for (final optimization in available.optimizations)
                ChoiceChip(
                  label: Text(optimizationLabel(l10n, optimization)),
                  selected: _draft.optimization == optimization,
                  onSelected: _saving
                      ? null
                      : (_) =>
                            _edit(_draft.copyWith(optimization: optimization)),
                ),
            ]),
        ],
        if (widget.canEditPreferences) ...[
          _categories(),
          _section(l10n.meetupBudget, [
            for (final level in MeetupPreferences.selectableBudgets)
              BudgetLevelChip(
                level: level,
                selected: _draft.budgetLevels.contains(level),
                onSelected: _saving
                    ? null
                    : (selected) => _edit(
                        _draft.copyWith(
                          budgetLevels: _toggle(
                            _draft.budgetLevels,
                            level,
                            selected,
                          ),
                        ),
                      ),
              ),
          ], hint: l10n.meetupRelativeBudget),
          _section(l10n.meetupPlaceRating, [
            for (final rating in MeetupPreferences.minimumRatings)
              MinimumRatingChip(
                rating: rating,
                selected: _draft.minimumRating == rating,
                onSelected: _saving
                    ? null
                    : () => _edit(_draft.copyWith(minimumRating: rating)),
              ),
          ]),
          _section(l10n.meetupAdditionalPriorities, [
            for (final priority in OptimizationPriority.values)
              OptimizationPriorityChip(
                priority: priority,
                selected: _draft.additionalPriorities.contains(priority),
                onSelected: _saving
                    ? null
                    : (selected) => _edit(
                        _draft.copyWith(
                          additionalPriorities: _toggle(
                            _draft.additionalPriorities,
                            priority,
                            selected,
                          ),
                        ),
                      ),
              ),
          ]),
        ],
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            TextButton(
              onPressed: _saving ? null : _resetDraft,
              child: Text(l10n.meetupResetPreferences),
            ),
            FilledButton(
              onPressed: _saving || !options.supports(_draft) ? null : _apply,
              child: _saving
                  ? const SizedBox.square(
                      dimension: AppSizes.icon,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.meetupApplyPreferences),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _geography(L10n l10n, MeetupFilterOptions options) {
    final language = l10n.locale.languageCode;
    final country = options.countryFor(_draft);
    final governorates = options.governoratesFor(_draft).toList();
    final selected = {
      for (final region in governorates)
        if (options.isSelected(region, _draft)) region.id,
    };
    return [
      if (options.countries.isNotEmpty)
        _section(l10n.meetupSearchCountry, [
          for (final option in options.countries)
            ChoiceChip(
              label: Text(option.label(language)),
              selected: option.id == country,
              onSelected: _saving || option.id == country
                  ? null
                  : (_) => _edit(
                      _draft.copyWith(
                        countryId: option.id,
                        governorateIds: const {},
                        cityIds: const {},
                      ),
                    ),
            ),
        ]),
      _section(l10n.meetupSearchGovernorates, [
        for (final region in governorates)
          FilterChip(
            label: Text(region.label(language)),
            selected: selected.contains(region.id),
            onSelected: _saving
                ? null
                : (active) => _edit(
                    _draft.copyWith(
                      countryId: country,
                      governorateIds: _toggle(selected, region.id, active),
                      cityIds: const {},
                    ),
                  ),
          ),
        if (options.governorates.isEmpty)
          for (final region in options.cities)
            FilterChip(
              label: Text(region.label(language)),
              selected: _draft.cityIds.contains(region.id),
              onSelected: _saving
                  ? null
                  : (active) => _edit(
                      _draft.copyWith(
                        cityIds: _toggle(_draft.cityIds, region.id, active),
                      ),
                    ),
            ),
      ], hint: l10n.meetupAllGovernoratesHint),
    ];
  }

  Widget _areaFilters(L10n l10n, MeetupFilterOptions options) {
    final language = l10n.locale.languageCode;
    final governorates = {
      for (final region in options.governoratesFor(_draft))
        region.id: region.label(language),
    };
    final areaOptions = options.areasFor(_draft);
    final matches = areaOptions.where(
      (area) =>
          area.nameEn.toLowerCase().contains(_areaQuery) ||
          area.nameAr.contains(_areaQuery) ||
          (governorates[area.governorateId]?.toLowerCase().contains(
                _areaQuery,
              ) ??
              false),
    );
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(l10n.meetupSearchAreas, style: context.texts.titleMedium),
      subtitle: Text(
        _areas.isEmpty
            ? l10n.meetupAllAreas
            : l10n.meetupSelectedAreas(_areas.length),
      ),
      children: [
        TextField(
          enabled: !_saving,
          decoration: InputDecoration(labelText: l10n.meetupFindArea),
          onChanged: (value) => setState(() {
            _areaQuery = value.trim().toLowerCase();
          }),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final area in matches)
              FilterChip(
                label: Text(
                  '${area.label(language)} · ${governorates[area.governorateId]}',
                ),
                selected: _areas.contains(area.id),
                onSelected:
                    _saving ||
                        (_areas.length >= 64 && !_areas.contains(area.id))
                    ? null
                    : (active) => setState(() {
                        _areas = _toggle(_areas, area.id, active);
                      }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _categories() {
    final l10n = context.l10n;
    final provider = widget.options;
    final categories = {
      for (final option in provider.categories)
        option.id: option.label(l10n.locale.languageCode),
    };
    for (final id in _draft.categoryIds) {
      categories.putIfAbsent(id, () => l10n.meetupUnavailableCategory);
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(l10n.meetupPlaceCategory, style: context.texts.titleMedium),
      subtitle: _draft.categoryIds.isEmpty
          ? null
          : Text(l10n.meetupSelectedCategories(_draft.categoryIds.length)),
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final entry in categories.entries)
              FilterChip(
                label: Text(entry.value),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.standard,
                selected: _draft.categoryIds.contains(entry.key),
                onSelected: _saving
                    ? null
                    : (selected) => _edit(
                        _draft.copyWith(
                          categoryIds: _toggle(
                            _draft.categoryIds,
                            entry.key,
                            selected,
                          ),
                        ),
                      ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _section(String title, List<Widget> chips, {String? hint}) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.texts.titleMedium),
        if (hint != null) Text(hint, style: context.texts.bodySmall),
        const SizedBox(height: AppSpacing.xs),
        Wrap(spacing: AppSpacing.sm, children: chips),
      ],
    ),
  );
}
