import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';

import '../../domain/entities/meetup_session.dart';

class MemberReadinessTile extends StatelessWidget {
  const MemberReadinessTile({
    super.key,
    required this.member,
    this.requestAction,
    this.avatar,
  });
  final MeetupParticipantReadiness member;
  final Widget? requestAction;
  final String? avatar;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final readiness = member.ready ? l10n.meetupReady : l10n.meetupNeedsSetup;
    final area =
        member.district ??
        switch (member.visibility) {
          MeetupOriginVisibility.exact when member.visibleOrigin != null =>
            l10n.locationPrivacyExact,
          MeetupOriginVisibility.approximate
              when member.visibleOrigin != null =>
            l10n.meetupApproximatePoint,
          _ => l10n.meetupAreaHidden,
        };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.palette.brandSoft.withValues(alpha: .45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.brandSoftBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (avatar?.isNotEmpty == true)
                UserAvatar(url: avatar!, size: 38)
              else
                CircleAvatar(
                  radius: 19,
                  backgroundColor: context.palette.brandSoft,
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: context.palette.brandStrong,
                  ),
                ),
              const Spacer(),
              Icon(
                member.ready
                    ? Icons.check_circle_rounded
                    : Icons.location_off_outlined,
                color: member.ready
                    ? context.palette.success
                    : context.palette.textMuted,
                size: 18,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            member.isSelf ? l10n.meetupYourName(member.name) : member.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.texts.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [readiness, area].join(' · '),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: context.texts.bodySmall?.copyWith(
              color: context.palette.textSecondary,
            ),
          ),
          ?requestAction,
        ],
      ),
    );
  }
}
