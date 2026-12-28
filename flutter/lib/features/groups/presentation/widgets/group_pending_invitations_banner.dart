import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

/// Displays pending invitation count and WhatsApp re-share CTA inside Group Details.
class GroupPendingInvitationsBanner extends StatelessWidget {
  const GroupPendingInvitationsBanner({
    super.key,
    required this.pendingCount,
    required this.hasUnregistered,
    required this.onView,
    required this.onReshare,
  });

  final int pendingCount;
  final bool hasUnregistered;
  final VoidCallback onView;
  final VoidCallback onReshare;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.mail_outline_rounded,
                color: palette.warning,
                size: 20,
              ),
              8.gapW,
              Expanded(
                child: Text(
                  '${l10n.pendingInvitationsTitle} (${l10n.n(pendingCount)})',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(onPressed: onView, child: Text(l10n.seeAll)),
            ],
          ),
          if (hasUnregistered)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onReshare,
                icon: Icon(
                  Icons.share_rounded,
                  size: 16,
                  color: palette.brandStrong,
                ),
                label: Text(l10n.reshareOnWhatsApp),
              ),
            ),
        ],
      ),
    );
  }
}
