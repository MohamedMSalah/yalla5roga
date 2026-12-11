import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/planning_cover.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/create_outing_provider.dart';

class CreationGroupPickerSheet extends StatelessWidget {
  const CreationGroupPickerSheet({
    super.key,
    required this.form,
    required this.onIndependent,
  });

  final CreateOutingProvider form;
  final VoidCallback onIndependent;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Builder(
      builder: (context) {
        final palette = context.palette;
        final l10n = context.l10n;
        final maxHeight = MediaQuery.sizeOf(context).height * 0.7;
        return Material(
          color: palette.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Padding(
              padding: Responsive.padding(all: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.chooseGroup,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: Responsive.fontMd,
                    ),
                  ),
                  Responsive.spaceMd.gapH,
                  if (form.specialEvent && !form.groupLocked)
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(l10n.independentEvent),
                      onTap: onIndependent,
                    ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: form.groups.length,
                      itemBuilder: (context, index) {
                        final group = form.groups[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: PlanningCover(
                            url: group.image,
                            art: PlanningCoverArt.group,
                            width: 40.w,
                            height: 40.w,
                            radius: 12.r,
                          ),
                          title: Text(
                            group.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            l10n.membersWillBeInvited(group.memberCount),
                          ),
                          trailing: form.group?.id == group.id
                              ? Icon(
                                  Icons.check_circle,
                                  color: AppColors.brand600,
                                  size: 22.w,
                                )
                              : null,
                          onTap: () => Get.back(result: group),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
