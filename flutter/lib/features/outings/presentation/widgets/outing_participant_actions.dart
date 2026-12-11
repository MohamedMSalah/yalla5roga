import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_actions.dart';

class OutingParticipantActions extends StatelessWidget {
  const OutingParticipantActions({
    super.key,
    required this.onChat,
    required this.onRoutePreview,
    required this.onDirections,
    required this.onParticipants,
    required this.participantCount,
    required this.onPlaceDetails,
  });

  final VoidCallback? onChat;
  final VoidCallback? onRoutePreview;
  final VoidCallback? onDirections;
  final VoidCallback? onParticipants;
  final int? participantCount;
  final VoidCallback? onPlaceDetails;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return OutingInfoActions(
      actions: [
        OutingDetailAction(
          icon: Icons.chat_bubble_outline,
          label: l10n.outingChat,
          primary: true,
          onTap: onChat,
        ),
        if (onRoutePreview != null)
          OutingDetailAction(
            icon: Icons.route_outlined,
            label: l10n.routePreviewTitle,
            onTap: onRoutePreview,
          ),
        if (onDirections != null)
          OutingDetailAction(
            icon: Icons.map_outlined,
            label: l10n.placeDirections,
            onTap: onDirections,
          ),
        if (onParticipants != null)
          OutingDetailAction(
            icon: Icons.groups_outlined,
            label: l10n.outingParticipants,
            detail: participantCount == null
                ? null
                : '(${l10n.n(participantCount!)})',
            onTap: onParticipants,
          ),
        if (onPlaceDetails != null)
          OutingDetailAction(
            icon: Icons.image_outlined,
            label: l10n.discoverPlaceDetails,
            onTap: onPlaceDetails,
          ),
      ],
    );
  }
}
