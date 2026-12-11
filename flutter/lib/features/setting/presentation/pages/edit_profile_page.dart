import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/image_source_sheet.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/change_password_page.dart';
import 'package:yalla_5roga/features/setting/presentation/pages/contact_us_page.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_edit_sheet.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_phone_sheet.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/profile_text_sheet.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/delete_account_action.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/edit_profile_form.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key, this.pickPhotoOnOpen = false});
  final bool pickPhotoOnOpen;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  @override
  void initState() {
    super.initState();
    if (widget.pickPhotoOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickImage();
      });
    }
  }

  String? _name;
  String? _imagePath;
  bool _saving = false;

  Future<void> _editName(String name) async {
    final value = await ProfileEditSheet.show<String>(
      context,
      (_) => ProfileTextSheet.name(name),
    );
    if (mounted && value != null) setState(() => _name = value);
  }

  Future<void> _pickImage() async {
    final path = await ImageSourceSheet.pick(
      title: context.l10n.changeProfileImage,
    );
    if (mounted && path != null) setState(() => _imagePath = path);
  }

  Future<void> _save() async {
    if (_saving) return;
    final auth = context.read<AuthProvider>();
    final l10n = context.l10n;
    setState(() => _saving = true);

    if (auth.hasPassword) {
      final password = await ProfileEditSheet.show<String>(
        context,
        (_) => const ProfileTextSheet.password(),
      );
      if (!mounted) return;
      if (password == null || !await auth.confirmPassword(password)) {
        if (mounted) setState(() => _saving = false);
        return;
      }
    }

    if (!mounted) return;
    final result = await auth.saveProfileEdits(
      name: _name,
      imagePath: _imagePath,
      mediaUploads: () => context.read<MediaUploadService>(),
      isActive: () => mounted,
    );
    if (!mounted) return;
    if (result == ProfileUpdateResult.imageUploadFailed) {
      AppSnackBar.show(l10n.imageUploadFailed);
    }
    if (result == ProfileUpdateResult.saved) {
      setState(() {
        _name = null;
        _imagePath = null;
      });
      await AppAlert.success(context, message: l10n.profileUpdated);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final name = _name ?? user?.name ?? '';
    final phone = user?.phone ?? '';
    final image = _imagePath ?? user?.imageUrl;
    final dirty =
        (_name != null && _name != user?.name) ||
        (_imagePath != null && _imagePath != user?.imageUrl);
    final busy = _saving || auth.isLoading;

    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppPageBar(title: l10n.editProfile),
        body: SafeArea(
          top: false,
          child: EditProfileForm(
            image: image,
            name: name,
            phone: phone,
            onImage: _pickImage,
            onEditName: busy ? null : () => _editName(name),
            onEditPhone: busy
                ? null
                : () => ProfilePhoneSheet.open(
                    context,
                    phone: phone,
                    canEdit: true,
                  ),
            hasPassword: auth.hasPassword,
            onChangePassword: busy
                ? null
                : () => Get.to(() => const ChangePasswordPage()),
            onSave: dirty && !busy ? _save : null,
            onDelete: busy ? null : () => confirmDeleteAccount(context),
            onSupport: busy
                ? null
                : () => Get.to(
                    () => const ContactUsPage(
                      initialTopic: SupportTopic.deletion,
                    ),
                  ),
            busy: busy,
            saving: _saving,
          ),
        ),
      ),
    );
  }
}
