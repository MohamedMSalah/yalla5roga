import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';

class GroupMeetupMembers extends StatelessWidget {
  const GroupMeetupMembers({super.key, required this.group});

  final Group? group;

  @override
  Widget build(BuildContext context) {
    final members = group?.members.where(
      (member) => !member.isPending && !member.id.startsWith('preview_'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(
          context.l10n.smartMeetupGroupMembers,
          style: context.texts.titleMedium,
        ),
        if (members == null)
          const AppShimmer(
            child: ShimmerBone(
              width: double.infinity,
              height: 52,
              radius: AppRadii.card,
            ),
          )
        else
          for (final member in members)
            ListTile(
              key: ValueKey(member.id),
              tileColor: context.palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
              leading: ClipOval(
                child: AppNetworkImage.avatar(
                  url: member.avatar,
                  width: 36,
                  height: 36,
                ),
              ),
              title: Text(member.name, style: context.texts.bodyMedium),
            ),
      ],
    );
  }
}
