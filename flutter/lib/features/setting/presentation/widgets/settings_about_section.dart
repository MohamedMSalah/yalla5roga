import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../pages/about_developer_page.dart';
import '../pages/legal_info_page.dart';
import '../pages/profile_info_page.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

import 'package:yalla_5roga/features/setting/presentation/widgets/profile_info_block.dart';

class SettingsAboutSection extends StatelessWidget {
  const SettingsAboutSection({super.key});
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SettingsSection(
      icon: Icons.info_outline,
      title: l10n.about,
      children: [
        SettingsTile(
          icon: Icons.info_outline,
          title: l10n.aboutYalla5roga,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(
            () => ProfileInfoPage(
              title: l10n.aboutYalla5roga,
              children: [
                ProfileInfoBlock(title: l10n.appName, body: l10n.aboutAppBody),
              ],
            ),
          ),
        ),
        SettingsTile(
          icon: Icons.lock_outline,
          title: l10n.privacyPolicy,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const LegalInfoPage.privacy()),
        ),
        SettingsTile(
          icon: Icons.description_outlined,
          title: l10n.termsAndConditions,
          background: context.palette.surfaceMuted,
          foreground: context.palette.textPrimary,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const LegalInfoPage.terms()),
        ),
        SettingsTile(
          icon: Icons.person_outline,
          title: l10n.aboutDeveloper,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const AboutDeveloperPage()),
        ),
      ],
    );
  }
}
