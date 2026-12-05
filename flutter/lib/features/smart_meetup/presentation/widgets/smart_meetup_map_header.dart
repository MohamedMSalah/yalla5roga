import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_preferences.dart';
import '../../domain/entities/meetup_session.dart';
import '../providers/meetup_preferences_provider.dart';
import '../providers/meetup_search_provider.dart';
import 'smart_meetup_map_participants.dart';

class SmartMeetupMapHeader extends StatelessWidget {
  const SmartMeetupMapHeader({
    super.key,
    required this.groupId,
    required this.onFilters,
    required this.onList,
    required this.onMap,
    required this.listView,
  });

  final String? groupId;
  final VoidCallback onFilters, onList, onMap;
  final bool listView;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final search = context.watch<MeetupSearchProvider>();
    final options = context.watch<MeetupPreferencesProvider>();
    final session = search.session;
    final current = search.staleSearch ? null : search.search;
    final geography = options.options?.selectedGeography(
      current?.preferences ?? session?.preferences ?? const MeetupPreferences(),
      current?.areaIds ?? const {},
    );
    return Material(
      color: context.palette.surface,
      child: Column(
        children: [
          SizedBox(
            height: 64,
            child: Row(
              children: [
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  style: IconButton.styleFrom(
                    backgroundColor: context.palette.brandSoft,
                  ),
                  icon: const BackButtonIcon(),
                ),
                Expanded(
                  child: Text(
                    l10n.meetupResultsTitle,
                    textAlign: TextAlign.center,
                    style: context.texts.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: search.authorized ? onFilters : null,
                  style: IconButton.styleFrom(
                    backgroundColor: context.palette.brandSoft,
                  ),
                  tooltip: l10n.mapFilters,
                  icon: const Icon(Icons.tune_rounded),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: context.palette.brandSoft,
                selectedForegroundColor: context.palette.brandStrong,
                side: BorderSide(color: context.palette.brandSoftBorder),
              ),
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: Text(l10n.meetupMapView),
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.view_list_rounded, size: 18),
                  label: Text(l10n.meetupListView),
                ),
              ],
              selected: {listView},
              onSelectionChanged: (value) => value.single ? onList() : onMap(),
            ),
          ),
          if (session?.status == MeetupSessionStatus.active)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  SmartMeetupMapParticipants(
                    session: session!,
                    groupId: groupId,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: AppSpacing.xs,
                        children: [
                          for (final location
                              in geography ?? const <MeetupCityOption>[])
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                location.label(l10n.locale.languageCode),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
