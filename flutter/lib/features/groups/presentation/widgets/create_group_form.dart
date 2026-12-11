import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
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
    required this.whatsappOptIn,
    required this.onPickImage,
    required this.onPickContacts,
    required this.onCallingCode,
    required this.onConsent,
    required this.onPhoneChanged,
    required this.onAddPhone,
    required this.onRemovePhone,
    required this.onCreate,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController bioController;
  final TextEditingController phoneController;
  final String? image;
  final List<String> phones;
  final bool creating;
  final String callingCode;
  final bool whatsappOptIn;
  final VoidCallback onPickImage;
  final VoidCallback onPickContacts;
  final ValueChanged<String> onCallingCode;
  final ValueChanged<bool> onConsent;
  final ValueChanged<String> onPhoneChanged;
  final VoidCallback onAddPhone;
  final ValueChanged<String> onRemovePhone;
  final VoidCallback onCreate;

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
                          whatsappOptIn: whatsappOptIn,
                          onWhatsAppOptInChanged: onConsent,
                          onPhoneChanged: onPhoneChanged,
                          phones: phones,
                          isCreating: creating,
                          onPickContacts: onPickContacts,
                          onAddPhone: onAddPhone,
                          onRemovePhone: onRemovePhone,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: Responsive.padding(horizontal: 20, top: 8, bottom: 12),
                child: CustomButton(
                  label: l10n.createGroup,
                  icon: Icons.check,
                  isLoading: creating,
                  onPressed: whatsappOptIn ? onCreate : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
