import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/pick_device_contacts_page.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/core/widgets/selection_toggle_button.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/invite_guest_list.dart';

typedef SelectedEventGuests = ({Set<String> ids, Set<String> phones});

/// Select app members and phone contacts for a special event.
class InviteGuestsPage extends StatefulWidget {
  const InviteGuestsPage({
    super.key,
    required this.contacts,
    this.initialSelectedIds = const {},
    this.initialSelectedPhones = const {},
  });

  final List<GroupMember> contacts;
  final Set<String> initialSelectedIds;
  final Set<String> initialSelectedPhones;

  @override
  State<InviteGuestsPage> createState() => _InviteGuestsPageState();
}

class _InviteGuestsPageState extends State<InviteGuestsPage> {
  late final Set<String> _selected;
  late Set<String> _phones;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initialSelectedIds};
    _phones = {...widget.initialSelectedPhones};
  }

  bool get _allSelected =>
      widget.contacts.isNotEmpty && _selected.length == widget.contacts.length;

  void _toggle(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(widget.contacts.map((person) => person.id));
      }
    });
  }

  Future<void> _pickPhones() async {
    final phones = await Get.to<Set<String>>(
      () => PickDeviceContactsPage(initialSelectedPhones: _phones),
    );
    if (!mounted || phones == null) return;
    if (phones.length > 50) {
      AppSnackBar.show(context.l10n.whatsappGuestLimit);
      return;
    }
    setState(() => _phones = phones);
  }

  void _confirm() {
    Get.back(result: (ids: {..._selected}, phones: {..._phones}));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = context.watch<GroupsProvider>();

    return Scaffold(
      appBar: AppPageBar(
        title: l10n.invitePeople,
        trailing: widget.contacts.isEmpty
            ? null
            : SelectionToggleButton(
                allSelected: _allSelected,
                onPressed: _toggleSelectAll,
              ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: Responsive.pagePadding(bottom: 8),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.contacts_outlined),
                title: Text(l10n.inviteByWhatsApp),
                subtitle: _phones.isEmpty
                    ? null
                    : Text(l10n.whatsappGuestCount(_phones.length)),
                trailing: Icon(context.chevronForward),
                onTap: _pickPhones,
              ),
            ),
            Expanded(
              child: widget.contacts.isEmpty
                  ? AppEmptyState(
                      icon: Icons.person_add_alt_1_outlined,
                      message: l10n.invitePeopleHint,
                      compact: true,
                    )
                  : InviteGuestList(
                      contacts: widget.contacts,
                      selectedIds: _selected,
                      onToggle: _toggle,
                      groupsForMember: groups.groupsForMember,
                    ),
            ),
            Padding(
              padding: Responsive.padding(horizontal: 20, top: 8, bottom: 12),
              child: CustomButton(
                label: l10n.confirm,
                icon: Icons.check,
                onPressed: _confirm,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
