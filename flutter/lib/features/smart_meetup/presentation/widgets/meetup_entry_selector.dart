import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/invite_friends_banner.dart';

import '../pages/group_smart_meetup_page.dart';
import 'smart_meetup_network_gate.dart';

/// Opens the group selector directly for Group Smart Meetup.
/// Standalone Smart Meetup has been removed from the app.
class MeetupEntrySelector extends StatelessWidget {
  const MeetupEntrySelector({super.key});

  static Future<String?> pickGroupId(BuildContext context) async {
    final auth = context.read<AuthProvider?>();
    final account = auth?.user?.id;
    if (account == null) return null;
    final groups = context.read<GroupsProvider>();
    if (!groups.hasLoaded) unawaited(groups.loadGroups());
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      builder: (context) => Consumer<GroupsProvider>(
        builder: (context, provider, _) {
          if (provider.groups.isNotEmpty) {
            return InviteGroupPicker(groups: provider.groups);
          }
          return SafeArea(
            child: Padding(
              padding: Responsive.pagePadding(),
              child: provider.isLoading
                  ? const Center(
                      heightFactor: 2,
                      child: CircularProgressIndicator(),
                    )
                  : provider.errorMessage != null
                  ? AppErrorState(
                      message: context.l10n.dataLoadFailed,
                      onRetry: () => provider.loadGroups(forceRefresh: true),
                    )
                  : Text(
                      context.l10n.meetupNoGroups,
                      textAlign: TextAlign.center,
                    ),
            ),
          );
        },
      ),
    );
  }

  static Future<void> show(BuildContext context) async {
    final auth = context.read<AuthProvider?>();
    final account = auth?.user?.id;
    if (account == null) return;
    if (!await requireSmartMeetupNetwork(context) ||
        !context.mounted ||
        auth?.user?.id != account) {
      return;
    }
    FocusScope.of(context).unfocus();
    final groupId = await pickGroupId(context);
    if (groupId != null &&
        context.mounted &&
        auth?.user?.id == account &&
        await requireSmartMeetupNetwork(context) &&
        context.mounted &&
        auth?.user?.id == account) {
      await Get.to(() => GroupSmartMeetupPage(groupId: groupId));
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
