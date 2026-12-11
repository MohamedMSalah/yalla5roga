import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/invitations/domain/entities/group_invitation.dart';
import 'package:yalla_5roga/features/invitations/presentation/providers/invitations_provider.dart';
import 'package:yalla_5roga/features/invitations/presentation/widgets/invitations_list.dart';
import 'package:yalla_5roga/features/invitations/presentation/widgets/invitations_states.dart';

class InvitationsBody extends StatelessWidget {
  const InvitationsBody({
    super.key,
    required this.provider,
    required this.targetInvitationId,
    required this.onAccept,
    required this.onDecline,
  });

  final InvitationsProvider provider;
  final String? targetInvitationId;
  final ValueChanged<GroupInvitation> onAccept;
  final ValueChanged<GroupInvitation> onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (provider.isInitialLoading ||
        (provider.isLoading && provider.items.isEmpty)) {
      return const InvitationsSkeleton();
    }

    if (provider.errorMessage != null && provider.items.isEmpty) {
      return InvitationsErrorState(
        message: provider.errorMessage!,
        onRetry: () => provider.loadInvitations(forceRefresh: true),
      );
    }

    if (provider.items.isEmpty) {
      return InvitationsEmptyState(l10n: l10n);
    }

    return InvitationsList(
      provider: provider,
      targetInvitationId: targetInvitationId,
      onAccept: onAccept,
      onDecline: onDecline,
    );
  }
}
