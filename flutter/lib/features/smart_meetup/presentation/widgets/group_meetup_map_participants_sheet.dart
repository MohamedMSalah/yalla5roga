import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';

import '../providers/meetup_search_provider.dart';
import 'meetup_readiness_header.dart';
import 'member_readiness_tile.dart';

class GroupMeetupMapParticipantsSheet extends StatelessWidget {
  const GroupMeetupMapParticipantsSheet({
    super.key,
    required this.search,
    required this.account,
    required this.groupId,
  });

  final MeetupSearchProvider? search;
  final String? account;
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final viewer = context.watch<AuthProvider>().user;
    final group = context.watch<GroupsProvider>().findById(groupId);
    final offline = context.select(
      (AppSyncProvider sync) => sync.status == SyncStatus.offline,
    );
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([search]),
      builder: (context, _) {
        final authorized = account != null && account == viewer?.id;
        final readiness = authorized && search?.inputsVerified == true
            ? search?.session?.readiness
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.compact,
          children: [
            Text(l10n.meetupParticipantsTitle, style: context.texts.titleLarge),
            if (readiness == null)
              Text(
                authorized && search?.authorized != false
                    ? offline || search?.offline == true
                          ? l10n.smartMeetupNetworkRequired
                          : l10n.smartMeetupPreparing
                    : l10n.smartMeetupSearchUnavailable,
              )
            else ...[
              MeetupReadinessHeader(summary: readiness),
              for (final person in readiness.participants)
                MemberReadinessTile(
                  member: person,
                  avatar: person.isSelf
                      ? viewer?.imageUrl
                      : group?.members
                            .where(
                              (member) =>
                                  !member.isPending &&
                                  !member.id.startsWith('preview_') &&
                                  (person.requestTargetUserId == null
                                      ? member.name == person.name
                                      : member.id ==
                                            person.requestTargetUserId),
                            )
                            .singleOrNull
                            ?.avatar,
                ),
              if (readiness.usable == 0 ||
                  readiness.participants.any(
                    (person) => person.isSelf && !person.ready,
                  ))
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(l10n.myLocations),
                ),
            ],
          ],
        );
      },
    );
  }
}
