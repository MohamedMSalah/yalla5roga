import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/place_branch_picker.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/pick_location_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_location_selected_place.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';

class OutingLocationDetailsPanel extends StatelessWidget {
  const OutingLocationDetailsPanel({
    super.key,
    required this.scrollController,
    required this.onConfirm,
    required this.onUseCenter,
    required this.onAdd,
    required this.onRemove,
    required this.onFocusPlace,
    required this.wizard,
  });

  final ScrollController scrollController;
  final bool wizard;
  final VoidCallback onConfirm;
  final VoidCallback onUseCenter;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final ValueChanged<Place> onFocusPlace;

  @override
  Widget build(BuildContext context) {
    final picker = context.watch<PickLocationProvider>();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final candidate = picker.candidate;
    final canContinue = picker.multiple
        ? !wizard ||
              (picker.selected.length >= 2 &&
                  picker.selected.every(_validSelection))
        : picker.canUseCandidate &&
              (!wizard || (candidate != null && _validSelection(candidate)));
    final confirm = CustomButton(
      label: wizard
          ? l10n.continueToDetails
          : picker.multiple
          ? l10n.mapUsePlaces
          : l10n.confirmLocation,
      onPressed: canContinue ? onConfirm : null,
    );
    final content = ListView(
      controller: scrollController,
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        wizard ? 6 : 16 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Center(
          child: Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.outline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          picker.multiple
              ? l10n.placesSelectedMax(
                  picker.selected.length,
                  picker.maxSelections,
                )
              : l10n.pickLocation,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        if (picker.moving || candidate == null) ...[
          Text(l10n.mapPinHint),
          if (!picker.moving &&
              (!picker.multiple ||
                  picker.selected.length < picker.maxSelections))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: onUseCenter,
                child: Text(l10n.mapUseCenter),
              ),
            ),
        ] else if (candidate.id.isEmpty)
          TextField(
            controller: picker.nameController,
            onChanged: picker.rename,
            maxLength: 100,
            buildCounter: (
              _, {
              required currentLength,
              required isFocused,
              maxLength,
            }) => null,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.chooseLocation,
              helperText: candidate.area.isEmpty ? null : candidate.area,
              helperMaxLines: 2,
            ),
          )
        else
          MapSelectedLocationCard(
            title: candidate.name,
            subtitle: candidate.area,
            metadata: RatingsSummaryWidget(
              placeId: candidate.id,
              statistics: candidate.ratingStatistics,
              compact: true,
            ),
            imageUrl: candidate.imageUrl,
            selected: true,
            trailing: wizard && !picker.multiple
                ? IconButton(
                    tooltip: l10n.mapRemovePlace,
                    onPressed: picker.clearCandidate,
                    icon: const Icon(Icons.close),
                  )
                : null,
          ),
        if (wizard &&
            candidate != null &&
            candidate.brandId.isNotEmpty &&
            candidate.branchCount > 1)
          PlaceBranchesButton(
            count: candidate.branchCount,
            onPressed: () async {
              final branch = await pickPlaceBranch(context, candidate);
              if (context.mounted && branch != null) {
                onFocusPlace(branch.toOutingPlace());
              }
            },
          ),
        if (wizard && !picker.multiple && candidate?.id.isEmpty == true)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: picker.clearCandidate,
              child: Text(l10n.mapRemovePlace),
            ),
          ),
        if (picker.lookingUp) ...[
          const SizedBox(height: 4),
          Semantics(liveRegion: true, child: Text(l10n.lookingUpLocation)),
        ],
        if (picker.lookupFailed) Text(l10n.mapLookupFailed),
        if (picker.duplicate) Text(l10n.mapAlreadySelected),
        const SizedBox(height: 8),
        if (picker.multiple && candidate != null)
          FilledButton.tonalIcon(
            onPressed: picker.canUseCandidate ? onAdd : null,
            icon: const Icon(Icons.add_location_alt_outlined),
            label: Text(l10n.mapAddPlace),
          ),
        if (!wizard) confirm,
        if (picker.attribution case final credit?)
          Text(credit, style: theme.textTheme.labelSmall),
        if (picker.multiple)
          for (final (index, place) in picker.selected.indexed)
            OutingLocationSelectedPlace(
              place: place,
              index: index,
              count: picker.selected.length,
              onFocus: () => onFocusPlace(place),
              onRemove: () => onRemove(index),
              onMove: (delta) => picker.move(index, index + delta),
            ),
      ],
    );
    return Material(
      color: theme.colorScheme.surface,
      elevation: 5,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: wizard
          ? Column(
              children: [
                Expanded(child: content),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: confirm,
                ),
              ],
            )
          : content,
    );
  }

  bool _validSelection(Place place) =>
      place.status != 'permanently_closed' &&
      (place.id.isNotEmpty || place.hasCoordinates);
}
