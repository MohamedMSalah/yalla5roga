import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_icon_button.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/discover/presentation/widgets/saved_places_list.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';

class SavedOutingsResults extends StatelessWidget {
  const SavedOutingsResults({
    super.key,
    required this.filter,
    required this.store,
    required this.openingId,
    required this.onOpen,
  });

  final int filter;
  final SavedOutingsProvider store;
  final String? openingId;
  final ValueChanged<SavedItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = store.visible;
    final showingDrafts = store.showingDrafts;
    return Expanded(
      child: filter == 2
          ? const SavedPlacesList()
          : !store.hasLoaded && store.isLoading
          ? const AppShimmer(child: ShimmerOutingList(count: 3))
          : store.loadFailed && items.isEmpty
          ? AppErrorState(message: l10n.savedLoadFailed, onRetry: store.load)
          : items.isEmpty
          ? AppEmptyState(
              icon: showingDrafts
                  ? Icons.edit_note_outlined
                  : Icons.bookmark_border,
              message: showingDrafts ? l10n.noDrafts : l10n.noSavedOutings,
            )
          : ListView.builder(
              padding: Responsive.pagePadding(),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index == items.length - 1 ? 0 : 8.h,
                  ),
                  child: OutingListTile(
                    title: item.title,
                    subtitle: item.location.label,
                    image: item.image,
                    occasion: item.occasion,
                    onTap: () => onOpen(item),
                    statusLabel: openingId == item.id
                        ? l10n.openingDetails
                        : null,
                    trailing: AppIconButton(
                      icon: Icons.delete_outline,
                      size: 48,
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      foreground: context.palette.danger,
                      onTap: () async {
                        await store.remove(item);
                        AppSnackBar.show(
                          item.isDraft ? l10n.draftRemoved : l10n.outingRemoved,
                        );
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}
