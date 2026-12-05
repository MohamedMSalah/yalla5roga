import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_results.dart';
import '../providers/meetup_map_state.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_search_provider.dart';
import 'applied_preferences_bar.dart';
import 'meetup_primary_action.dart';
import 'recommended_venue_selection_card.dart';
import 'smart_meetup_continue_button.dart';
import 'smart_meetup_map_place_card.dart';
import 'smart_meetup_search_controls.dart';

class SmartMeetupMapDock extends StatefulWidget {
  const SmartMeetupMapDock({
    super.key,
    required this.account,
    required this.onRoute,
    required this.onUse,
    required this.onDetails,
    required this.onVoting,
    required this.selectionLimit,
    required this.scrollController,
  });
  final String? account;
  final VoidCallback onRoute, onVoting;
  final void Function(String, Set<String>) onUse;
  final ValueChanged<MeetupPlaceSelection> onDetails;
  final int selectionLimit;
  final ScrollController scrollController;
  @override
  State<SmartMeetupMapDock> createState() => _SmartMeetupMapDockState();
}

class _SmartMeetupMapDockState extends State<SmartMeetupMapDock> {
  final _chosen = <String>{};
  String? _calculation;
  MeetupSearchProvider? _search;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final search = context.read<MeetupSearchProvider>();
    if (identical(search, _search)) return;
    _search?.recommendations.removeListener(_reconcile);
    _search = search;
    search.recommendations.addListener(_reconcile);
  }

  void _reconcile() {
    final available = _search!.recommendations.value
        .where((row) => row.discoveryBatchId == _calculation)
        .map((row) => row.place.id)
        .toSet();
    final next = _chosen.intersection(available);
    if (next.length == _chosen.length) return;
    setState(() {
      _chosen
        ..clear()
        ..addAll(next);
      if (_chosen.isEmpty) _calculation = null;
    });
  }

  void _focus(MeetupRecommendation row) {
    context.read<MeetupMapSelection>().select(row);
    context.read<MeetupMapInteraction>().focusPlace(row.place.toOutingPlace());
  }

  void _toggle(MeetupRecommendation row, bool selected) {
    setState(() {
      if (selected) {
        _calculation = row.discoveryBatchId;
        _chosen.add(row.place.id);
      } else {
        _chosen.remove(row.place.id);
        if (_chosen.isEmpty) _calculation = null;
      }
    });
    _focus(row);
  }

  @override
  void dispose() {
    _search?.recommendations.removeListener(_reconcile);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final search = context.watch<MeetupSearchProvider>();
    final selection = context.watch<MeetupMapSelection>();
    final picked = selection.value;
    final options = context.watch<MeetupPreferencesProvider>().options;
    final l10n = context.l10n;
    return Material(
      color: context.palette.surface,
      elevation: 8,
      shadowColor: context.palette.shadow,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ValueListenableBuilder(
        valueListenable: search.recommendations,
        builder: (context, rows, _) => Column(
          children: [
            Expanded(
              child: ListView(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: context.palette.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.meetupDiscoveredPlaces(
                            rows.length,
                            search.search?.maxResults ?? 50,
                          ),
                          style: context.texts.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.meetupSelectedCount(_chosen.length),
                        style: context.texts.labelSmall?.copyWith(
                          color: context.palette.brandStrong,
                        ),
                      ),
                    ],
                  ),
                  if (search.session case final session?)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: AppliedPreferencesBar(
                          preferences:
                              search.search?.preferences ?? session.preferences,
                          options: options,
                          areaIds: search.search?.areaIds ?? const {},
                        ),
                      ),
                    ),
                  SmartMeetupSearchControls(
                    onVoting: widget.onVoting,
                    selectionLimit: widget.selectionLimit,
                    showContinue: rows.isEmpty,
                  ),
                  for (final row in rows) ...[
                    RecommendedVenueSelectionCard(
                      key: ValueKey((row.discoveryBatchId, row.place.id)),
                      recommendation: row,
                      selected: _chosen.contains(row.place.id),
                      focused: picked?.placeId == row.place.id,
                      onFocus: () => _focus(row),
                      categoryLabel: options?.categories
                          .where(
                            (category) => category.id == row.place.categoryId,
                          )
                          .firstOrNull
                          ?.label(l10n.locale.languageCode),
                      travelLabel: _ownTravel(context, row),
                      onChanged:
                          search.canUsePlaces &&
                              row.discoveryBatchId != null &&
                              (_chosen.isEmpty ||
                                  _calculation == row.discoveryBatchId) &&
                              (_chosen.length < widget.selectionLimit ||
                                  _chosen.contains(row.place.id))
                          ? (value) => _toggle(row, value == true)
                          : null,
                    ),
                    if (picked?.placeId == row.place.id &&
                        picked?.calculationId == row.discoveryBatchId)
                      ExpansionTile(
                        key: ValueKey((
                          'route',
                          row.discoveryBatchId,
                          row.place.id,
                        )),
                        title: Text(
                          l10n.meetupViewPlace,
                          style: context.texts.labelLarge,
                        ),
                        children: [
                          SmartMeetupMapPlaceCard(
                            row: row,
                            account: widget.account,
                            onDetails: search.canUsePlaces
                                ? () => widget.onDetails(picked!)
                                : null,
                            onRoute: search.canUsePlaces
                                ? widget.onRoute
                                : null,
                            onSelect: search.canUsePlaces
                                ? () => widget.onUse(row.discoveryBatchId!, {
                                    row.place.id,
                                  })
                                : null,
                            onDismiss: () => selection.value = null,
                          ),
                        ],
                      ),
                  ],
                  if (rows.isNotEmpty) const SmartMeetupContinueButton(),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: MeetupPrimaryAction(
                label: l10n.meetupCreateSelected(_chosen.length),
                icon: Icons.event_available_rounded,
                onPressed:
                    !search.canUsePlaces ||
                        _chosen.isEmpty ||
                        _calculation == null
                    ? null
                    : () => widget.onUse(_calculation!, Set.of(_chosen)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _ownTravel(BuildContext context, MeetupRecommendation row) {
    final seconds = row.travelEstimates
        .where((estimate) => estimate.participantId == widget.account)
        .firstOrNull
        ?.seconds;
    return seconds == null
        ? null
        : context.l10n.routePreviewMinutes((seconds / 60).ceil());
  }
}
