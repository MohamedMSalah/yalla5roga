import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/validators.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/image_source_sheet.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/features/groups/domain/entities/create_group_result.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/group_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/pages/pick_device_contacts_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/create_group_form.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_whatsapp_share_sheet.dart';

class CreateGroupPage extends StatefulWidget {
  const CreateGroupPage({super.key});

  @override
  State<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  final _phoneController = TextEditingController();
  var _callingCode = '+20';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<GroupsProvider>().resetCreate();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final path = await ImageSourceSheet.pick(
      title: context.l10n.changeGroupImage,
    );
    if (path == null || !mounted) return;
    context.read<GroupsProvider>().setCreateImage(path);
  }

  Future<void> _pickContacts() async {
    final groups = context.read<GroupsProvider>();
    final selected = await Get.to<List<String>>(
      () => PickDeviceContactsPage(
        initialSelectedPhones: groups.createPhones.toSet(),
        allowInternational: true,
      ),
    );
    if (!mounted || selected == null) return;
    groups.setCreatePhones(selected);
  }

  bool _addPhone() {
    final error = context.read<GroupsProvider>().addCreatePhone(
      Validators.normalizeGroupPhone(
            _phoneController.text,
            callingCode: _callingCode,
          ) ??
          '',
      context.l10n,
    );
    if (error != null) {
      AppSnackBar.show(error);
      return false;
    }
    _phoneController.clear();
    return true;
  }

  void _create() async {
    final groups = context.read<GroupsProvider>();
    if (groups.isCreating) return;
    if (!_formKey.currentState!.validate()) return;
    if (_phoneController.text.trim().isNotEmpty && !_addPhone()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final user = context.read<AuthProvider>().user;
    final l10n = context.l10n;
    final ownerName = user?.name ?? l10n.guestFallback;
    final created = await groups.createGroupWithInvitations(
      _nameController.text.trim(),
      ownerName: ownerName,
      ownerAvatar: user?.imageUrl,
      bio: _bioController.text.trim(),
    );
    if (!mounted) return;
    if (created == null) {
      final error = groups.errorMessage;
      if (error != null) AppSnackBar.show(error);
      return;
    }
    AppSnackBar.show(l10n.groupCreated);
    if (created.unregisteredItems.isNotEmpty) {
      final namedInvitees = [
        for (final item in created.unregisteredItems)
          UnregisteredGroupInvitee(
            phone: item.phone,
            invitationId: item.invitationId,
            whatsappUrl: item.whatsappUrl,
            displayName: MemberDisplayName.resolvePhone(item.phone),
          ),
      ];
      await GroupWhatsAppShareSheet.show(
        context: context,
        groupName: created.group.name,
        inviterName: ownerName,
        invitees: namedInvitees,
        downloadUrl: created.appDownloadUrl,
      );
      if (!mounted) return;
    }
    Get.off(() => GroupDetailsPage(groupId: created.group.id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = context.watch<GroupsProvider>();
    final image = groups.createImage;
    final phones = groups.createPhones;

    return Scaffold(
      appBar: AppPageBar(title: l10n.createGroup, backIcon: Icons.close),
      body: CreateGroupForm(
        formKey: _formKey,
        nameController: _nameController,
        bioController: _bioController,
        phoneController: _phoneController,
        image: image,
        phones: phones,
        creating: groups.isCreating,
        callingCode: _callingCode,
        onPickImage: _pickImage,
        onPickContacts: _pickContacts,
        onCallingCode: (code) => setState(() {
          _callingCode = code;
        }),
        onAddPhone: _addPhone,
        onRemovePhone: (phone) {
          groups.removeCreatePhone(phone);
        },
        onCreate: _create,
        lookupResults: groups.createLookupResults,
        isLookingUp: groups.isLookingUpInvitees,
        lookupError: groups.lookupError,
      ),
    );
  }
}
