import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/place_cover_image.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_results.dart';
import 'meetup_preference_chips.dart';

class RecommendedVenueSelectionCard extends StatelessWidget {
  const RecommendedVenueSelectionCard({
    super.key,
    required this.recommendation,
    required this.selected,
    required this.onChanged,
    this.onFocus,
    this.focused = false,
    this.categoryLabel,
    this.travelLabel,
  });
  final MeetupRecommendation recommendation;
  final bool selected, focused;
  final ValueChanged<bool?>? onChanged;
  final VoidCallback? onFocus;
  final String? categoryLabel, travelLabel;

  @override
  Widget build(BuildContext context) {
    final place = recommendation.place;
    final l10n = context.l10n;
    final palette = context.palette;
    final metadata = [
      ?categoryLabel,
      recommendation.city?.label(l10n.locale.languageCode) ??
          place.localizedArea(l10n),
      place.branchLabel,
      switch (place.vibe) {
        OutingVibe.food => l10n.food,
        OutingVibe.activity => l10n.activity,
        OutingVibe.outdoor => l10n.outdoor,
        OutingVibe.movie => l10n.movie,
      },
    ].where((text) => text.isNotEmpty).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: selected
            ? palette.brandSoft.withValues(alpha: .45)
            : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected || focused ? palette.brandStrong : palette.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap:
              onFocus ??
              (onChanged == null ? null : () => onChanged!(!selected)),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PlaceCoverImage(
                    url: place.coverImageUrl,
                    vibe: place.vibe,
                    categoryId: place.categoryId,
                    width: (constraints.maxWidth * .24).clamp(48.0, 84.0),
                    height: 86,
                    radius: 13,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.localizedName(l10n),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (recommendation.averageRating
                            case final rating?) ...[
                          const SizedBox(height: 4),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 15,
                                color: palette.brandStrong,
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  l10n.meetupPlaceRatingSummary(
                                    rating,
                                    recommendation.ratingCount,
                                  ),
                                  style: context.texts.labelSmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (metadata.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            metadata.join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodySmall?.copyWith(
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                        if (travelLabel != null ||
                            recommendation.budgetLevel !=
                                BudgetLevel.unknown) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (travelLabel != null)
                                Text(
                                  travelLabel!,
                                  style: context.texts.labelSmall?.copyWith(
                                    color: palette.brandStrong,
                                  ),
                                ),
                              if (recommendation.budgetLevel !=
                                  BudgetLevel.unknown)
                                Text(
                                  budgetLabel(l10n, recommendation.budgetLevel),
                                  style: context.texts.labelSmall,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    child: Checkbox(
                      value: selected,
                      onChanged: onChanged,
                      semanticLabel: place.localizedName(l10n),
                      activeColor: palette.brandStrong,
                      checkColor: palette.isDark
                          ? palette.background
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
