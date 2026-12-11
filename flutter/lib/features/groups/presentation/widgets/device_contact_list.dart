import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/selectable_person_card.dart';
import 'package:yalla_5roga/features/groups/data/services/device_contacts_reader.dart';

class DeviceContactList extends StatelessWidget {
  const DeviceContactList({
    super.key,
    required this.contacts,
    required this.selectedPhones,
    required this.onToggle,
  });

  final List<DeviceContact> contacts;
  final Set<String> selectedPhones;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView.builder(
      padding: Responsive.pagePadding(),
      itemCount: contacts.length,
      itemBuilder: (context, index) {
        final contact = contacts[index];
        final selected = selectedPhones.contains(contact.phone);
        return Padding(
          padding: EdgeInsets.only(
            bottom: index == contacts.length - 1 ? 0 : 8.h,
          ),
          child: SelectablePersonCard(
            avatar: CircleAvatar(
              backgroundColor: selected
                  ? AppColors.brand600
                  : AppColors.brand50,
              foregroundColor: selected ? Colors.white : AppColors.brand600,
              child: Text(
                contact.name.isEmpty
                    ? '?'
                    : contact.name.characters.first.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            name: contact.name,
            subtitle: l10n.digits(contact.phone),
            selected: selected,
            onToggle: () => onToggle(contact.phone),
          ),
        );
      },
    );
  }
}
