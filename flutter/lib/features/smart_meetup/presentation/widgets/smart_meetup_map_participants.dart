import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';

import '../../domain/entities/meetup_session.dart';

class SmartMeetupMapParticipants extends StatelessWidget {
  const SmartMeetupMapParticipants({
    super.key,
    required this.session,
    required this.groupId,
  });
  final MeetupSession session;
  final String? groupId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = context.watch<AuthProvider>().user;
    final members = groupId == null
        ? null
        : context.watch<GroupsProvider>().findById(groupId!)?.members;
    final people = [
      if (groupId != null)
        for (final person
            in session.readiness?.participants ??
                const <MeetupParticipantReadiness>[])
          (
            name: person.isSelf ? l10n.meetupYourTravel : person.name,
            avatar: person.isSelf
                ? account?.imageUrl
                : members
                      ?.where(
                        (member) =>
                            !member.isPending &&
                            (person.requestTargetUserId == null
                                ? member.name == person.name
                                : member.id == person.requestTargetUserId),
                      )
                      .singleOrNull
                      ?.avatar,
          )
      else ...[
        if (account != null) (name: account.name, avatar: account.imageUrl),
        for (final guest in session.standaloneParticipants)
          if (!guest.isOwner)
            (
              name: guest.displayName ?? l10n.meetupGuest,
              avatar: null as String?,
            ),
      ],
    ];
    if (people.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        for (final person in people.take(2))
          Tooltip(
            message: person.name,
            child: Semantics(
              label: person.name,
              image: true,
              child: person.avatar?.isNotEmpty == true
                  ? UserAvatar(url: person.avatar!, size: 26)
                  : CircleAvatar(
                      radius: 13,
                      foregroundColor: context.colors.onSecondaryContainer,
                      backgroundColor: context.colors.secondaryContainer,
                      child: const Icon(Icons.person_outline, size: 16),
                    ),
            ),
          ),
        if (people.length > 2)
          Text(
            '+${l10n.n(people.length - 2)}',
            style: context.texts.labelMedium,
          ),
      ],
    );
  }
}
