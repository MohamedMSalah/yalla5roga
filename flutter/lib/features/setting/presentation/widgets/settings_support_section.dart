import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../pages/contact_us_page.dart';
import '../pages/profile_info_page.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

import '../pages/feedback_page.dart';

class SettingsSupportSection extends StatelessWidget {
  const SettingsSupportSection({super.key});
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SettingsSection(
      icon: Icons.headset_mic_outlined,
      title: l10n.support,
      children: [
        SettingsTile(
          icon: Icons.help_outline,
          title: l10n.helpAndFaq,
          background: context.palette.warningSoft,
          foreground: context.palette.warning,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(
            () => ProfileInfoPage(
              title: l10n.helpAndFaq,
              children: [
                for (final topic in l10n.helpTopics)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(topic.$1),
                    children: [Text(topic.$2)],
                  ),
              ],
            ),
          ),
        ),
        SettingsTile(
          icon: Icons.feedback_outlined,
          title: l10n.feedbackTitle,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const FeedbackPage()),
        ),
        SettingsTile(
          icon: Icons.mail_outline,
          title: l10n.settingsSupportEmail,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const ContactUsPage()),
        ),
      ],
    );
  }
}
