import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../pages/permissions_page.dart';

import 'package:yalla_5roga/core/widgets/animated_icon_switch.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/offline_places_page.dart';
import 'package:yalla_5roga/features/invitations/presentation/pages/invitations_page.dart';
import 'package:yalla_5roga/features/invitations/presentation/providers/invitations_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/pages/notification_settings_page.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/outing_history_page.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/saved_outings_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';

import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

class SettingsPreferencesSection extends StatelessWidget {
  const SettingsPreferencesSection({super.key});

  Widget _invitationsBadge(BuildContext context) {
    final invitations = context.watch<InvitationsProvider>();
    final count = invitations.pendingCount;
    if (count == 0) return const SettingsChevron();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Text(
        context.l10n.n(count),
        style: TextStyle(
          color: context.palette.danger,
          fontSize: 12.sp,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.watch<LocaleProvider>();
    final theme = context.watch<ThemeProvider>();
    final savedOutings = context.watch<SavedOutingsProvider>();
    String themeLabel(ThemeMode mode) => switch (mode) {
      ThemeMode.system => l10n.settingsSystem,
      ThemeMode.light => l10n.lightTheme,
      ThemeMode.dark => l10n.darkTheme,
    };
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SettingsSection(
      icon: Icons.tune_rounded,
      title: l10n.preferences,
      children: [
        SettingsTile(
          icon: Icons.bookmark_outline,
          title: l10n.mySaved,
          subtitle: savedOutings.totalCount == 0
              ? null
              : l10n.savedCount(savedOutings.totalCount),
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const SavedOutingsPage()),
        ),
        SettingsTile(
          icon: Icons.location_on_outlined,
          title: l10n.myLocations,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const MyLocationsPage()),
        ),
        SettingsTile(
          icon: Icons.download_for_offline_outlined,
          title: l10n.offlinePlaces,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const OfflinePlacesPage()),
        ),
        SettingsTile(
          icon: Icons.notifications_outlined,
          title: l10n.notifications,
          background: context.palette.dangerSoft,
          foreground: context.palette.danger,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const NotificationSettingsPage()),
        ),
        SettingsTile(
          icon: Icons.admin_panel_settings_outlined,
          title: l10n.phonePermissions,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const PermissionsPage()),
        ),
        SettingsTile(
          icon: Icons.brightness_6_outlined,
          title: l10n.appTheme,
          background: isDark
              ? context.palette.brandSoft
              : context.palette.warningSoft,
          foreground: isDark
              ? context.palette.brandStrong
              : context.palette.warning,
          subtitle: themeLabel(theme.themeMode),
          trailing: const SettingsChevron(),
          onTap: () async {
            final mode = await showModalBottomSheet<ThemeMode>(
              context: context,
              useSafeArea: true,
              showDragHandle: true,
              builder: (sheet) => SafeArea(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final choice in ThemeMode.values)
                      ListTile(
                        title: Text(themeLabel(choice)),
                        selected: theme.themeMode == choice,
                        trailing: theme.themeMode == choice
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(sheet, choice),
                      ),
                  ],
                ),
              ),
            );
            if (mode != null && context.mounted) await theme.setThemeMode(mode);
          },
        ),
        SettingsTile(
          icon: Icons.history_rounded,
          title: l10n.outingHistory,
          background: context.palette.surfaceMuted,
          foreground: context.palette.textPrimary,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const OutingHistoryPage()),
        ),
        SettingsTile(
          icon: Icons.mail_outline,
          title: l10n.invitations,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: _invitationsBadge(context),
          onTap: () => Get.to(() => const InvitationsPage()),
        ),
        SettingsTile(
          icon: Icons.language_rounded,
          title: l10n.appLanguage,
          subtitle: locale.isRtl ? l10n.arabic : l10n.english,
          background: context.palette.surfaceMuted,
          foreground: context.palette.textPrimary,
          trailing: AnimatedIconSwitch(
            value: locale.isRtl,
            semanticLabel: l10n.appLanguage,
            semanticValue: locale.isRtl ? l10n.arabic : l10n.english,
            activeLabel: 'ع',
            inactiveLabel: 'EN',
            mirrorInRtl: false,
            onChanged: locale.setArabic,
          ),
        ),
      ],
    );
  }
}
