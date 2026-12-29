import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/digit_utils.dart';
import 'package:yalla_5roga/core/widgets/outing_card.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';

import '../../../domain/entities/outing.dart';
import '../../../domain/entities/outing_enums.dart';
import '../../providers/outings_provider.dart';
import 'outing_status_badge.dart';
import 'outing_vote_summary.dart';

/// Maps a feed item to the common card without starting detail or guest loads.
class OutingListTile extends StatelessWidget {
  const OutingListTile({
    super.key,
    required this.outing,
    required this.onTap,
    this.groupName,
    this.invitation = false,
    this.action,
    this.opening = false,
  });
  final Outing outing;
  final String? groupName;
  final VoidCallback onTap;
  final bool invitation, opening;
  final Widget? action;

  static DateTime? calendarDate(Outing outing) {
    if (outing.scheduledAt != null) return outing.scheduledAt!.toLocal();
    final raw = DigitUtils.toWestern(outing.date.trim());
    if (raw.isEmpty) return null;
    for (final pattern in [
      'yyyy-MM-dd',
      'd/M/yyyy',
      'd MMM yyyy',
      'MMM d, yyyy',
      'EEE, d MMM yyyy',
    ]) {
      final date = DateFormat(pattern, 'en').tryParseStrict(raw);
      if (date != null && date.year >= 1000) return date;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = outing.id;
    final groupId = outing.groupId;
    final groupObj = groupId == null
        ? null
        : context.select((GroupsProvider? p) => p?.findById(groupId));
    final name = groupName ?? groupObj?.name;
    final group = name?.trim() ?? '';
    final avatars =
        groupObj?.acceptedRoster
            .take(3)
            .map((m) => m.avatar)
            .toList(growable: false) ??
        const <String>[];
    final uid = context.select((AuthProvider? p) => p?.user?.id);
    final (invite, rsvp) = context.select(
      (OutingsProvider? p) => (
        uid == null ? null : p?.invitationStatus(id, uid),
        uid != null && p != null && p.isAttendanceParticipant(id, uid)
            ? p.attendanceFor(id, uid)
            : null,
      ),
    );
    final invitationLabel = switch (invite) {
      'pending' => l.pendingInvitationStatus,
      'accepted' => l.acceptedInvitationStatus,
      'declined' => l.declinedInvitationStatus,
      'expired' => l.expiredInvitationStatus,
      'revoked' => l.revokedInvitationStatus,
      _ => null,
    };
    final response = switch (rsvp) {
      AttendanceStatus.going => l.imIn,
      AttendanceStatus.notGoing => l.notIn,
      AttendanceStatus.maybe => l.maybe,
      AttendanceStatus.unset => l.noResponse,
      null => null,
    };
    final notes = [
      if (opening) l.openingDetails,
      if (invitationLabel != null)
        l.outingCardInvitation(invitationLabel)
      else if (invitation)
        l.outingInvitation,
      if (response != null && (invite == null || invite == 'accepted'))
        l.outingCardResponse(response),
    ];
    final voting = outing.status == OutingStatus.voting;
    final tied =
        voting &&
        context.select((OutingsProvider? p) => p?.isTied(id) ?? false);
    return OutingCard(
      title: outing.title,
      date: calendarDate(outing),
      time: l.outingCardTime(outing.scheduledAt, outing.time),
      subtitle: group.isNotEmpty
          ? group
          : outing.type == OutingType.specialEvent
          ? l.specialEvent
          : groupId == null
          ? l.outingCardPersonal
          : l.outingCardGroupMissing,
      subtitleIcon: groupId != null
          ? Icons.groups_outlined
          : outing.type == OutingType.specialEvent
          ? Icons.celebration_outlined
          : Icons.person_outline,
      badge: OutingStatusBadge(
        outing.statusKnown ? outing.status : null,
        tied: tied,
      ),
      memberAvatars: avatars,
      onTap: onTap,
      action: action,
      footer: notes.isEmpty && !voting
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                if (notes.isNotEmpty)
                  Text(
                    notes.join(' · '),
                    style: context.texts.bodySmall?.copyWith(
                      color: context.palette.textSecondary,
                    ),
                  ),
                if (voting) OutingVoteSummary(outing: outing),
              ],
            ),
    );
  }
}
