import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/invites/domain/entities/pending_group_invite.dart';
import 'package:yalla_5roga/features/invitations/presentation/pages/invitations_page.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

/// Opens a group invite deep link after membership may have been claimed on sync.
class InviteDeepLinkNavigator {
  const InviteDeepLinkNavigator._();

  static Future<void> open(
    PendingGroupInvite invite, {
    required GroupsProvider groups,
    ShellProvider? shell,
    required bool Function() canNavigate,
  }) async {
    try {
      shell?.openGroups();
      await groups.refresh();
      await groups.ensureGroupLoaded(invite.groupId);
      if (!canNavigate()) return;
      // Open the InvitationsPage so the user can Accept or Decline
      Get.to(() => const InvitationsPage());
    } catch (error, stack) {
      unawaited(CrashlyticsService.instance.recordError(error, stack));
      debugPrint('[InviteDeepLink] open failed: ${error.runtimeType}');
    }
  }
}
