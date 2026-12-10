import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/core/widgets/participant_avatar_stack.dart';

import '../../domain/entities/group.dart';

class GroupDetailsHero extends StatelessWidget {
  const GroupDetailsHero({super.key, required this.group});

  final Group group;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final avatarUrls = group.members
        .where(
          (member) => !member.isPending && !member.id.startsWith('preview_'),
        )
        .take(4)
        .map((member) => member.avatar)
        .toList();
    final memberCount = group.acceptedMemberCount;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.compact,
      children: [
        ClipOval(
          child: AppNetworkImage(
            url: group.image,
            width: 64,
            height: 64,
            placeholderIcon: Icons.groups_rounded,
            placeholderColor: palette.brandSoft,
            placeholderIconColor: palette.brandStrong,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              Text(group.name, style: context.texts.headlineSmall),
              if (memberCount != null)
                Text(
                  context.l10n.groupMemberCount(memberCount),
                  style: context.texts.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              if (avatarUrls.isNotEmpty)
                ParticipantAvatarStack(
                  urls: avatarUrls,
                  extra: ((memberCount ?? 0) - avatarUrls.length).clamp(
                    0,
                    memberCount ?? 0,
                  ),
                  ring: palette.background,
                  counterFill: palette.brandSoft,
                  counterText: palette.brandStrong,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
