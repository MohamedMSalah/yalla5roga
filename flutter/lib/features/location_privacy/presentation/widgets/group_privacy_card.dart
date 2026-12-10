import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';

import '../../domain/entities/group_location_privacy.dart';
import '../providers/location_privacy_provider.dart';
import 'location_privacy_option_card.dart';

String groupPrivacyStatus(
  BuildContext context,
  LocationPrivacyProvider provider,
  GroupLocationPrivacy group,
) {
  final l10n = context.l10n;
  final label = provider.groupVisibility(group)?.label(l10n);
  if (label == null) return l10n.locationSetupUnavailable;
  return provider.displayGroupOverride(group) == null
      ? l10n.locationPrivacyInherits(label)
      : l10n.locationPrivacyCustom(label);
}

class GroupPrivacyCard extends StatelessWidget {
  const GroupPrivacyCard({
    super.key,
    required this.group,
    required this.provider,
    required this.onTap,
  });

  final GroupLocationPrivacy group;
  final LocationPrivacyProvider provider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    radius: 16,
    showBorder: true,
    child: ListTile(
      contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: GroupPrivacyAvatar(imageUrl: group.imageUrl),
      title: Text(group.name),
      subtitle: Text(groupPrivacyStatus(context, provider, group)),
      trailing: Icon(context.chevronForward),
      onTap: onTap,
    ),
  );
}

class GroupPrivacyAvatar extends StatelessWidget {
  const GroupPrivacyAvatar({super.key, required this.imageUrl, this.size = 42});

  final String imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size / 3),
    child: AppNetworkImage(
      url: imageUrl,
      width: size,
      height: size,
      fade: false,
      placeholder: ColoredBox(
        color: context.palette.brandSoft,
        child: SizedBox.square(
          dimension: size,
          child: Icon(
            Icons.groups_outlined,
            color: context.palette.brandStrong,
          ),
        ),
      ),
    ),
  );
}
