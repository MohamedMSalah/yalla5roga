import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';
import 'package:yalla_5roga/core/widgets/selectable_person_card.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

class InviteGuestList extends StatelessWidget {
  const InviteGuestList({
    super.key,
    required this.contacts,
    required this.selectedIds,
    required this.onToggle,
    required this.groupsForMember,
  });

  final List<GroupMember> contacts;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggle;
  final String Function(String) groupsForMember;

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: Responsive.pagePadding(),
    itemCount: contacts.length,
    itemBuilder: (context, index) {
      final person = contacts[index];
      final selected = selectedIds.contains(person.id);
      return Padding(
        padding: EdgeInsets.only(
          bottom: index == contacts.length - 1 ? 0 : 8.h,
        ),
        child: SelectablePersonCard(
          avatar: AppNetworkImage.avatar(
            url: person.avatar,
            width: 40.w,
            height: 40.w,
            radius: 12.r,
          ),
          name: person.name,
          subtitle: groupsForMember(person.id),
          selected: selected,
          onToggle: () => onToggle(person.id),
        ),
      );
    },
  );
}
