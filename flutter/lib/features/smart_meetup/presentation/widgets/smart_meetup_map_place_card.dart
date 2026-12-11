import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_results.dart';
import '../providers/meetup_preferences_provider.dart';
import 'meetup_preference_chips.dart';

class SmartMeetupMapPlaceCard extends StatelessWidget {
  const SmartMeetupMapPlaceCard({
    super.key,
    required this.row,
    this.onDetails,
    this.onSelect,
    required this.onDismiss,
    this.compact = false,
    this.selecting = false,
  });

  final MeetupRecommendation row;
  final VoidCallback? onDetails, onSelect;
  final VoidCallback onDismiss;
  final bool compact, selecting;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return _CompactPlaceCard(
        row: row,
        onDetails: onDetails,
        onSelect: onSelect,
        onDismiss: onDismiss,
        selecting: selecting,
      );
    }
    final l10n = context.l10n;
    final place = row.place;
    final categories = context.watch<MeetupPreferencesProvider>().categories;
    final category = categories
        .where((item) => item.id == place.categoryId)
        .firstOrNull;
    final language = l10n.locale.languageCode;
    final title = place.localizedName(l10n);
    final budget = row.budgetLevel == BudgetLevel.unknown
        ? l10n.meetupUnknownPrice
        : budgetLabel(l10n, row.budgetLevel);
    return Material(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.compact),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlaceCoverImage(
                  url: place.coverImageUrl,
                  vibe: place.vibe,
                  categoryId: place.categoryId,
                  width: 56,
                  height: 56,
                  radius: AppRadii.small,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.texts.titleMedium),
                      Text(
                        [
                          category?.label(language) ??
                              l10n.meetupUnavailableCategory,
                          row.city?.label(language) ??
                              place.localizedArea(l10n),
                        ].where((value) => value.isNotEmpty).join(' · '),
                        style: context.texts.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onDismiss,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.compact,
              runSpacing: AppSpacing.xs,
              children: [
                if (row.averageRating case final rating?)
                  Text(
                    l10n.meetupPlaceRatingSummary(rating, row.ratingCount),
                    style: context.texts.labelMedium,
                  )
                else
                  Text(
                    l10n.meetupNoPlaceRatings,
                    style: context.texts.labelMedium,
                  ),
                Text(budget, style: context.texts.labelMedium),
              ],
            ),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton(
                  onPressed: onSelect,
                  child: Text(l10n.meetupSelectMapVenue),
                ),
                TextButton(
                  onPressed: onDetails,
                  child: Text(l10n.meetupViewPlace),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactPlaceCard extends StatelessWidget {
  const _CompactPlaceCard({
    required this.row,
    required this.selecting,
    required this.onDetails,
    required this.onSelect,
    required this.onDismiss,
  });

  final MeetupRecommendation row;
  final bool selecting;
  final VoidCallback? onDetails, onSelect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final place = row.place;
    final language = l10n.locale.languageCode;
    final area = row.city?.label(language) ?? place.localizedArea(l10n);
    final category =
        context
            .watch<MeetupPreferencesProvider>()
            .categories
            .where((option) => option.id == place.categoryId)
            .firstOrNull
            ?.label(language) ??
        (language == 'ar' ? place.categoryNameAr : place.categoryNameEn);
    final rating = row.averageRating;
    final facts = [
      if (category.isNotEmpty) category,
      if (rating != null)
        l10n.meetupPlaceRatingSummary(rating, row.ratingCount),
      if (row.budgetLevel != BudgetLevel.unknown)
        '${budgetSymbol(row.budgetLevel)} ${budgetLabel(l10n, row.budgetLevel)}',
    ];
    return Material(
      color: context.palette.surface,
      elevation: 3,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: context.palette.border),
        borderRadius: BorderRadius.circular(AppRadii.sheet),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.compact),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Row(
              spacing: AppSpacing.compact,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlaceCoverImage(
                  url: place.coverImageUrl,
                  vibe: place.vibe,
                  categoryId: place.categoryId,
                  width: 64,
                  height: 64,
                  radius: AppRadii.small,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpacing.xs,
                    children: [
                      Text(
                        place.localizedName(l10n),
                        style: context.texts.titleMedium,
                      ),
                      if (facts.isNotEmpty)
                        Text(facts.join(' · '), style: context.texts.bodySmall),
                      if (area.isNotEmpty)
                        Text(area, style: context.texts.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onDismiss,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.sm,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: onDetails,
                  child: Text(l10n.smartMeetupViewDetails),
                ),
                FilledButton.icon(
                  onPressed: onSelect,
                  icon: const Icon(Icons.event_available_rounded),
                  label: Text(
                    selecting
                        ? l10n.meetupSelectMapVenue
                        : l10n.smartMeetupUseForOuting,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
