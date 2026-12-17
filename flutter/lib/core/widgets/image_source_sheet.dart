import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/app_permissions.dart';
import 'package:yalla_5roga/core/widgets/app_alert.dart';

class ImageSourceSheet {
  const ImageSourceSheet._();

  static Future<String?> pick({
    required String title,
    ImagePicker? picker,
  }) async {
    final source = await Get.bottomSheet<ImageSource>(
      SafeArea(
        child: Builder(
          builder: (context) {
            final palette = context.palette;
            final l10n = context.l10n;
            // Material (not Container) so ListTile can resolve ink/splash contrast.
            return Material(
              color: palette.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: Responsive.padding(all: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: Responsive.fontMd,
                      ),
                    ),
                    Responsive.spaceMd.gapH,
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.brand50,
                        foregroundColor: AppColors.brand600,
                        child: const Icon(Icons.photo_library_outlined),
                      ),
                      title: Text(
                        l10n.chooseFromGallery,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onTap: () => Get.back(result: ImageSource.gallery),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.brand50,
                        foregroundColor: AppColors.brand600,
                        child: const Icon(Icons.photo_camera_outlined),
                      ),
                      title: Text(
                        l10n.takePhoto,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onTap: () => Get.back(result: ImageSource.camera),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      enterBottomSheetDuration: AppMotion.sheetEnter,
      exitBottomSheetDuration: AppMotion.sheetExit,
    );

    if (source == null) return null;
    try {
      final file = await (picker ?? ImagePicker()).pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      return file?.path;
    } on PlatformException catch (error) {
      final context = Get.context;
      if (context == null || !context.mounted) return null;
      final l = context.l10n;
      final message = switch (error.code) {
        'camera_access_denied' ||
        'camera_access_restricted' => l.cameraPermissionNeeded,
        'photo_access_denied' ||
        'photo_access_restricted' => l.photoPermissionNeeded,
        _ => null,
      };
      if (message == null) rethrow;
      final open = await AppAlert.confirm(
        title: l.permissionNeededTitle,
        message: message,
        confirmText: l.openAppSettings,
        cancelText: l.notNow,
      );
      if (open) await AppPermissions.openSettings(l);
      return null;
    }
  }
}
