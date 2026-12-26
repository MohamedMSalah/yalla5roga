import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitee_lookup.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/create_group_fields.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_invitee_picker.dart';

class CreateGroupForm extends StatelessWidget {
  const CreateGroupForm({
    super.key,
    required this.formKey,
    required this.nameController,
    required this.bioController,
    required this.phoneController,
    required this.image,
    required this.phones,
    required this.creating,
    required this.callingCode,
    required this.onPickImage,
    required this.onPickContacts,
    required this.onCallingCode,
    required this.onAddPhone,
    required this.onRemovePhone,
    required this.onCreate,
    this.lookupResults = const {},
    this.isLookingUp = false,
    this.lookupError,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController bioController;
  final TextEditingController phoneController;
  final String? image;
  final List<String> phones;
  final bool creating;
  final String callingCode;
  final VoidCallback onPickImage;
  final VoidCallback onPickContacts;
  final ValueChanged<String> onCallingCode;
  final VoidCallback onAddPhone;
  final ValueChanged<String> onRemovePhone;
  final VoidCallback onCreate;
  final Map<String, GroupInviteeLookupItem> lookupResults;
  final bool isLookingUp;
  final String? lookupError;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: AbsorbPointer(
                  absorbing: creating,
                  child: Form(
                    key: formKey,
                    child: ListView(
                      padding: Responsive.pagePadding(),
                      children: [
                        CreateGroupFields(
                          nameController: nameController,
                          bioController: bioController,
                          image: image,
                          isCreating: creating,
                          onPickImage: onPickImage,
                        ),
                        Responsive.spaceLg.gapH,
                        GroupInviteePicker(
                          phoneController: phoneController,
                          callingCode: callingCode,
                          onCallingCodeChanged: onCallingCode,
                          phones: phones,
                          isCreating: creating,
                          onPickContacts: onPickContacts,
                          onAddPhone: onAddPhone,
                          onRemovePhone: onRemovePhone,
                          lookupResults: lookupResults,
                          isLookingUp: isLookingUp,
                          lookupError: lookupError,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: Responsive.padding(horizontal: 20, top: 8, bottom: 12),
                child: CustomButton(
                  label: phones.isNotEmpty
                      ? l10n.createGroupAndSendInvitations
                      : l10n.createGroup,
                  icon: Icons.check,
                  isLoading: creating,
                  onPressed: onCreate,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
