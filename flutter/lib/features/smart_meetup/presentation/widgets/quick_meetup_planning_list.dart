import 'package:yalla_5roga/features/discover/presentation/pages/landmark_details.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/maps/personal_location_map_layer.dart';
import 'package:yalla_5roga/core/maps/yalla_map_controller.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/yalla_map_view.dart';
import 'package:yalla_5roga/core/widgets/group_page_list.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/meetup_session.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/standalone_participant.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/providers/smart_meetup_provider.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/manual_participant_card.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_hero_header.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_mode_control.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_participants_panel.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_preferences_summary.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/meetup_skeleton.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';

class QuickMeetupPlanningList extends StatelessWidget {
  const QuickMeetupPlanningList({
    super.key,
    required this.provider,
    required this.session,
    required this.closed,
    required this.map,
    required this.markers,
    required this.allowGroupSwitch,
    required this.onGroup,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
    required this.onCancel,
    required this.onLocations,
    required this.onPrivacy,
    required this.pointFor,
  });

  final SmartMeetupProvider provider;
  final MeetupSession? session;
  final bool closed;
  final YallaMapController map;
  final List<PersonalMapMarker> markers;
  final bool allowGroupSwitch;
  final VoidCallback onGroup;
  final VoidCallback onAdd;
  final ValueChanged<StandaloneParticipant> onEdit;
  final ValueChanged<StandaloneParticipant> onRemove;
  final VoidCallback onCancel;
  final VoidCallback onLocations;
  final VoidCallback onPrivacy;
  final LatLng? Function(StandaloneParticipant) pointFor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = this.session;
    return GroupPageList(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (session == null || !provider.snapshotIsCurrent)
          const MeetupSkeleton()
        else if (closed) ...[
          Text(
            session.status == MeetupSessionStatus.cancelled
                ? l10n.meetupCancelled
                : l10n.meetupExpired,
          ),
          FilledButton(
            onPressed: provider.loading ? null : provider.open,
            child: Text(l10n.meetupStartNew),
          ),
        ] else
          ..._planning(context, session),
      ],
    );
  }

  List<Widget> _planning(BuildContext context, MeetupSession session) {
    final l10n = context.l10n;
    final enabled = session.canManage && !provider.loading;
    final guests = session.standaloneParticipants.where(
      (person) => !person.isOwner,
    );
    final owner = session.standaloneParticipants
        .where((person) => person.isOwner)
        .firstOrNull;
    final atLimit = guests.length >= session.manualParticipantLimit;
    Widget row(StandaloneParticipant participant) {
      final point = pointFor(participant);
      return ManualParticipantCard(
        compact: true,
        key: ValueKey(participant.id),
        participant: participant,
        onFocus: point == null ? null : () => map.focus(point, zoom: 14),
        onEdit: !enabled || participant.isOwner
            ? null
            : () => onEdit(participant),
        onRemove: !enabled || participant.isOwner
            ? null
            : () => onRemove(participant),
      );
    }

    return [
      const MeetupHeroHeader(),
      MeetupModeControl(
        standalone: true,
        onGroup: allowGroupSwitch ? onGroup : null,
      ),
      MeetupParticipantsPanel(
        count: session.standaloneParticipants.length,
        children: [
          if (owner != null) row(owner),
          for (final guest in guests) row(guest),
        ],
      ),
      SizedBox(
        height: 170,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Responsive.radiusMd),
          child: YallaMapView(
            controller: map,
            personalLocations: markers,
            onLandmark: (atlas, site) =>
                openLandmarkDetails(context, atlas, site),
          ),
        ),
      ),
      if (provider.failure case final failure?)
        ListTile(
          title: Text(FailureMessageMapper.localize(failure, l10n)),
          trailing: TextButton(
            onPressed: provider.reload,
            child: Text(l10n.retry),
          ),
        ),
      StartingLocationEditor(
        scope: (context: StartingLocationContext.meetup, id: session.id),
        inputVersion: session.inputVersion,
        onChanged: provider.reload,
      ),
      if (owner?.latitude == null) ...[
        OutlinedButton(onPressed: onLocations, child: Text(l10n.myLocations)),
        OutlinedButton(
          onPressed: onPrivacy,
          child: Text(l10n.locationPrivacyTitle),
        ),
      ],
      const Divider(),
      Text(l10n.meetupGuests, style: context.texts.titleLarge),
      Text(l10n.meetupApproximateHint, style: context.texts.bodyMedium),
      FilledButton.icon(
        onPressed: enabled && !atLimit ? onAdd : null,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: Text(l10n.meetupAddGuest),
      ),
      if (atLimit) Text(l10n.meetupGuestLimit(session.manualParticipantLimit)),
      const Divider(),
      MeetupPreferencesSummary(session: session, provider: provider),
      TextButton(
        onPressed: enabled ? onCancel : null,
        child: Text(l10n.meetupCancel),
      ),
    ];
  }
}
