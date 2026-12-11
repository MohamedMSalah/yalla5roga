import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/edit_profile_avatar_section.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_value_button.dart';

class EditProfileForm extends StatelessWidget {
  const EditProfileForm({
    super.key,
    required this.image,
    required this.name,
    required this.phone,
    required this.onImage,
    required this.onEditName,
    required this.onEditPhone,
    required this.hasPassword,
    required this.onChangePassword,
    required this.onSave,
    required this.onDelete,
    required this.onSupport,
    required this.busy,
    required this.saving,
  });

  final String? image;
  final String name;
  final String phone;
  final VoidCallback onImage;
  final VoidCallback? onEditName;
  final VoidCallback? onEditPhone;
  final bool hasPassword;
  final VoidCallback? onChangePassword;
  final VoidCallback? onSave;
  final VoidCallback? onDelete;
  final VoidCallback? onSupport;
  final bool busy;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: Responsive.pagePadding(),
      children: [
        EditProfileAvatarSection(
          imagePath: image,
          onPickImage: onImage,
          pickEnabled: !busy,
        ),
        Responsive.spaceLg.gapH,
        ProfileValueButton(
          label: l10n.name,
          value: name,
          icon: Icons.edit_outlined,
          onPressed: onEditName,
        ),
        ProfileValueButton(
          label: l10n.phone,
          value: l10n.digits(phone),
          icon: Icons.edit_outlined,
          onPressed: onEditPhone,
        ),
        if (hasPassword)
          ProfileValueButton(
            label: l10n.editPassword,
            icon: context.chevronForward,
            onPressed: onChangePassword,
          ),
        Responsive.spaceXl.gapH,
        CustomButton(
          label: l10n.saveChanges,
          icon: Icons.check,
          isLoading: saving,
          onPressed: onSave,
        ),
        Responsive.spaceXl.gapH,
        CustomButton(
          label: l10n.deleteAccount,
          icon: Icons.delete_outline,
          variant: AppButtonVariant.danger,
          onPressed: onDelete,
        ),
        TextButton.icon(
          onPressed: onSupport,
          icon: const Icon(Icons.mail_outline),
          label: Text(l10n.contactSupport),
        ),
      ],
    );
  }
}
